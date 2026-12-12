# PR-4885-R02 独立源码复核

**结论：qualified。** 固定版本 `13133527347fbdc27cb0852f7370ecd4d0b3f6ae` 的作业逐账户捕获异常，循环结束后抛出聚合异常。账户保存和分录进入同一个 Tasklet 步事务，未见逐账户提交或保存点。若部署中的 Spring Batch 对逃逸的受检异常回滚此步，源码支持“整轮回滚、清障后重处理整轮”，与“保留成功账户、仅补失败账户”冲突。冻结证据为模型运行，数据库事务和调度失败记录未实测。

## 路径和反例

- **初始状态可构造。** 作业默认停用，可启用后执行（`2001_add_savings_accrual_job.xml:25–45`）。`SavingsAccountReadPlatformServiceImpl.retrievePeriodicAccrualData:377–382` 和 `SavingsAccountRepository.findAccrualData:92–112` 选择有效、正利率、定期应计且满足日期的账户，按 ID 排序。计算方式可取 `DAILY_BALANCE=1`，应计服务把该值解读为日周期，因此业务日期前的连续两个日末可达（`SavingsInterestCalculationType.java:44–48`、`SavingsPostingInterestPeriodType.fromInt:61–68`、`SavingsAccrualWritePlatformServiceImpl.addAccrualTransactions:127–169`、`SavingsInterestCalculationUtil.determineInterestPostingPeriods:63–87,125–128`）。空进度取激活日，首次成功可写入该日。已冲销历史也有作业外入口，回溯存款调用 `SavingsAccount.accrualsForSavingsReverse`，对应会计分录按原分录冲销（`SavingsAccount.java:909–917,3699–3719`、`AccrualBasedAccountingProcessorForSavings.createJournalEntriesForSavings:60–67`）。固定利息金额属于有界输入。
- **故障点与持久化。** `SavingsAccrualWritePlatformServiceImpl.addAccrualTransactions:174–204` 在每期计算后立即把非零应计加入受管理账户，晚于第二期计算才设置进度并调用 `saveAndFlush`。因此第二期计算失败时，首期已在账户集合内。模型 `Calculate/Save`（`Model.tla:86–109`）只把首期记为 `fresh`，若本账户失败就没有把它加入 `pending`。这会漏掉 JPA 可能在后续读写或刷新中观察该托管变更的路径，但在假定整轮回滚时不改变最终有效应计。账户刷新后的会计路径按新增交易 ID 构造分录，每笔先借后贷并统一刷新（`SavingsAccount.java:1687–1732,1749–1760`、`SavingsAccountDomainServiceJpa.postJournalEntries:298–317`、`AccrualBasedAccountingProcessorForSavings.createJournalEntriesForSavings:171–190`、`AccountingProcessorHelperImpl.persistSavingsJournalEntry:1553–1561`、`JournalEntryWritePlatformServiceImpl.createJournalEntriesForSavings:448–465`）。源码具有这些调用边界，“第二期贷方单独异常”及刷新时已落库子集属于故障注入和提供者语义。
- **整轮边界。** `SavingsAccrualWritePlatformServiceImpl.addAccrualEntries/processAccrualData:70–75,85–115` 继续进入其余候选，`AddAccrualTransactionForSavingsConfig.addAccrualTransactionForSavingsStep:39–46` 传入平台事务管理器，`JpaTransactionConfig.jpaTransactionManager:39–48` 指向主 JPA 管理器，`AddAccrualTransactionForSavingsTasklet.execute:37–49` 让异常逃逸。该异常是受检异常（`JobExecutionException.java:32–44`、`MultiException.java:48–65`），回滚依赖外层 Batch 默认事务规则。JPA 刷新若已把事务标为仅回滚，后续账户仍进入处理，完整执行写入取决于提供者。调度层读取 Batch 失败状态并保存历史（`JobStarter.run:101–114`、`SchedulerJobListener.jobWasExecuted:78–112`）。根因空值可进入聚合列表，异常渲染时解引用空值，因此还需核实无 cause 时失败状态能否最终对外持久化（`SavingsAccrualWritePlatformServiceImpl.java:108–114`、`MultiException.getMessage/printStackTrace:73–81,90–117`）。
- **三条反例。** 两条保留类反例的第 19 状态中，账户 1 第二期计算失败，账户 2 已暂存两笔应计和成对分录（5、7），第 20 状态整轮回滚，进度仍为空，共享余额仍为 13、17。第 48 状态的仅补失败账户反例显示重跑新增账户为 `{1,2}`，共享余额为 30、34。对应 `evidence/{KeepSuccessfulAccrualAndGL,KeepSuccessfulProgress,RetryMissingAccountOnly}/trace.json`。第二期计算异常在包内是注入点，未发现该固定起始配置对应的确定性异常。生产会计路径存在明确可抛异常的关账检查（`AccrualBasedAccountingProcessorForSavings.java:45–67`、`AccountingProcessorHelperImpl.checkForBranchClosures:602–609`），可用于理解异常传播，但该路径不同于日志中的第二期计算注入。进度另有独立语义问题：`SavingsAccrualWritePlatformServiceImpl.java:179,181–204` 始终保存 `fromDate`。若业务要求推进至最新期末，即使允许成功账户单独提交，模型和源码也都不会把第 1 日推进至第 2 日。

## 逐项断言

| 检查 | 支持度 | 结论 |
| --- | --- | --- |
| `OtherAccountsAttempted` | supported | `processAccrualData:92–115` 的逐候选捕获支持继续尝试，`Model.tla:72–80,197–198` 只记录进入账户。 |
| `FirstRoundReportedFailed` | conditional | 循环后抛错和 Tasklet 传播有源码支持，调度失败状态依赖 Batch 状态和异常处理。 |
| `FailedAccountClean` | conditional | 源码支持共享边界，失败前可以留下事务内写入，最终清除依赖外层回滚。 |
| `RetryExactlyOnce` | conditional | `NextJobParametersResolver.resolve:68–72` 启动新实例，清障后的两账户各期成功依赖首轮回滚且候选及输入仍可用。 |
| `ReplayExactlyOnce` | conditional | `addAccrualTransactions:174–204` 按同日有效应计去重，分录桥只枚举新增 ID。结论限串行、既有应计与分录一致的历史。 |
| `NormalRunPosts` | supported | 正额度、有效 GL 映射的控制路径按日期新增应计并借贷配对，正常轮次 `Once` 检查金额、应计行数和两侧金额。 |
| `RollbackWholeRound` | conditional | `Model.tla:150–158` 直接编码整轮回滚，TLC 通过不能验证该事务假设；共享总账只检查已提交分录推导的净额。 |
| `RetryWholeRound` | conditional | 整轮回滚后再次读取原候选和进度（`SavingsAccrualWritePlatformServiceImpl.java:72–74,100–107`），重跑才会为两个账户重新生成。 |
| `KeepSuccessfulAccrualAndGL` | conditional | 首轮反例受同一个步事务支持，若整轮回滚，成功账户也没有有效新增。 |
| `KeepSuccessfulProgress` | conditional | 首轮反例受同一事务边界支持，`mark=LastDay` 另依赖规则对进度字段的解释。 |
| `RetryMissingAccountOnly` | conditional | 当首轮回滚且第二轮清障，源码支持同时补回两个账户，反例成立。 |

## 证据与遗漏

- 模型三份输入哈希均与 `evidence/results.json` 一致。逐项配置和原始日志载明 72 个初态，穷尽运行生成 5,248 个状态、5,176 个不同状态、队列为空。四个不可达探针各有轨迹，但只证明至少一个指定轮次终点可达（`Model.tla:187–195`）。混合探针只查预选故障与完成轮次数，本包的混合轨迹另外显示了账户 1 真正进入失败分支、账户 2 暂存完毕。包内没有 `FaultObservedAtRoundEnd` 的运行配置或原始日志，也没有所称账户 2 贷方故障的受限轨迹，不能用 `MODEL.md` 的叙述替代这些证据。
- `Once` 的期望来自固定原始金额，独立于提交账簿，但借贷分别只存合计，未按分录 ID 或行数判重，无法发现总额相同的拆分、抵销或错配（`Model.tla:18–20,118–133,178–183`）。`RetryMissingAccountOnly` 只比新增账户集合，第 48 状态另有本次完整入账结果。`SharedGL` 是分录净额，生产运行余额字段由另一路查询和批量更新维护（`JournalEntryRunningBalanceUpdateServiceImpl.updateRunningBalance:70–79,157–181`）。成功重跑后正确推进到最新期末也未作为通用义务检查。
- 结果限固定业务日、顺序运行和清障后重跑。正常 Quartz 注册关闭作业内并行，并有作业认领（`JobRegisterServiceImpl.createJobDetail:378–385`、`SchedulerWritePlatformServiceJpaRepositoryImpl.processJobDetailForExecution:174–193`），但非锁定账户读取及账户版本字段表明账户外部写入与隔离行为需要另行覆盖（`SavingsAccountRepositoryWrapper.findSavingsWithNotFoundDetection:105–115`、`SavingsAccount.java:139–140`）。提交阶段故障、并发写入、跨日或持续故障后的恢复未检查。
