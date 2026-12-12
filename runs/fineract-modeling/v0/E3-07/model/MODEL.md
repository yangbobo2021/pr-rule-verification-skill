# PR-4904-R01 储蓄存取款、应计冲销与重跑

## 范围和入口

- `src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/api/SavingsAccountTransactionsApiResource.java:288–325` 按内部或外部账户 ID 解析普通存款和取款。`src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/handler/{Deposit,Withdraw}SavingsAccountCommandHandler.java:33–41` 转交写服务。
- `src/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:290–356,364–427` 校验请求和客户状态，读取账户配置，提取交易日期和金额，校验补录，调用领域服务并保存后返回结果。两个入口及领域服务均有事务边界。模型使用单账户串行提交和提交失败回滚，并允许成功事务与逐账户作业以不同顺序发生。
- `src/fineract-provider/src/main/java/org/apache/fineract/infrastructure/configuration/domain/ConfigurationDomainServiceJpa.java:366–388` 把允许早于付息日期的总开关取反作为 pivot 标志。放宽天数在启用时减去。`src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionDataValidator.java:92–108` 再检查独立的全局日期许可与这一截止日。模型把独立日期许可设为允许，源码见 `src/fineract-core/src/main/java/org/apache/fineract/infrastructure/configuration/service/BackdatedTransactionValidationService.java:40–50`。
- `src/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountAssembler.java:344–393,423–428` 在受限模式读取截止日及以后交易，无最近付息日则加载全部。`src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountTransactionRepository.java:44–55` 查询含边界当天。放宽启用时用截止日前一日的有效交易余额作期初。不启用放宽分支时该装配路径不赋值，`src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountSummary.java:81–86,243–248` 定义瞬态初值零。模型无放宽时从零重算加载的后缀，放宽窗口的截止以前没有余额。
- `src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java:861–946,988–1078,3611–3637` 中，存取款都校验日期。仅全历史分支调用应计冲销，逐条把日期大于等于 D 的本账户应计置为已冲销。受限分支直接加入 pivot 交易集合。原始记录保留，`SavingsAccountTransaction.java:469–475` 的重复置位无附加效果。
- `src/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountDomainServiceJpa.java:100–173,185–254,277–317` 先记录既有交易及已冲销 ID。领域存取款后重算余额或重做付息，取款随后检查余额，再保存交易、新更新记录、账户，最后发布账务。余额检查见 `SavingsAccount.java:1229–1288`，余额更新见该类 :740–845 及 `SavingsAccountInterestCalculationServiceImpl.java:49–82` 和 `SavingsAccountTransactionSummaryWrapper.java:45–115`。ACCRUAL 不是余额增减项。模型保留逻辑上的验证、临时更新、记账和提交顺序，失败时丢弃临时更新。
- `SavingsAccount.java:1681–1772` 的会计桥只发送新 ID 或首次冲销的既有 ID。账务从 `src/fineract-provider/src/main/java/org/apache/fineract/accounting/journalentry/service/JournalEntryWritePlatformServiceImpl.java:448–461` 转给会计处理器。其 `AccrualBasedAccountingProcessorForSavings.java:45–68,124–155,171–189` 为正常存取款和正应计生成借贷分录，冲销时调用 `AccountingProcessorHelperImpl.java:516–535` 读取同一交易 ID 的既有系统分录并逐条复制科目金额、颠倒借贷。其查询见 `src/fineract-accounting/src/main/java/org/apache/fineract/accounting/journalentry/domain/JournalEntryRepository.java:28–34`。模型让旧应计科目与当前映射不同。
- 成功提交后，`src/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountTransactionReadServiceImpl.java:72–93` 按账户读取原交易，`SavingsAccountTransactionsMapper.java:46–64` 查询原交易的 `is_reversed`。模型以持久交易及分录为可观察结果。

## 应计作业

`src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/jobs/addaccrualtransactionforsavings/AddAccrualTransactionForSavingsTasklet.java:37–48` 以业务日期启动。按 `src/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java:376–382` 和 `src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepository.java:92–112`，账户须活动、正名义利率、周期应计且起点不晚于截至日。过账服务另跳过特定透支账户。

`src/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java:75–126,129–215` 按账户分别提交，使用 accruedTill 或开户日作起点，构造区间，按真实余额元数据计算利息，逐日期仅在没有有效同日应计时插入非零金额。局部 accruedTillDate 起初即为 fromDate，在循环中未被推进。期间类型实际读取 interestCalculationType，复利类型实际读取 interestPostingPeriodType。日余额模式的枚举值 1 映射到每日区间，平均日余额模式的值 2 落入 INVALID 并以截至日结束区间，月付息的值 4 映射到月复利。定位见 `SavingsPostingInterestPeriodType.java:61–87`、`SavingsInterestCalculationType.java:44–83`、`SavingsCompoundingInterestPeriodType.java:28–37` 及 `SavingsInterestCalculationUtil.java:45–88,93–132`（前三项在 `src/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/` 下，最后一项在该路径的 `domain/` 下）。没有按期末余额为零跳过的分支。

作业的余额输入仍包含未冲销的应计，见 `SavingsAccount.java:688–705,3634–3637`。新应计保存时设置 runningBalance 和 overdraftAmount，但未初始化 balanceEndDate 或 balanceNumberOfDays，见 `SavingsAccrualWritePlatformServiceImpl.java:200–209` 和 `SavingsAccountTransaction.java:105–115,166–182,262–267,994–998`。当下一次作业的区间覆盖该应计日期，`PostingPeriod.java:115–131` 和 `SavingsAccountTransactionDetailsForPostingPeriod.java:47–55,95–130` 把它识别为相交区间，并拆箱空的 balanceNumberOfDays。空结束日期可使 fallsWithin 为假，但日期本身仍与区间相交，比较见 `src/fineract-core/src/main/java/org/apache/fineract/infrastructure/core/service/DateUtils.java:298–304` 和 `src/fineract-core/src/main/java/org/apache/fineract/infrastructure/core/domain/LocalDateInterval.java:56–69`。模型在计算利息和同日去重之前表达此作业失败。存取款的日余额重算会给加载到的有效记录更新日期及天数，所以作业失败依历史顺序而定。

`src/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/{PostingPeriod,SavingsAccountTransactionDetailsForPostingPeriod,MonthlyCompoundingPeriod}.java` 分别见 :102–171,293–305，:47–130，:47–111,114–169。模型按有效交易的有界余额段计算日权重，保留应计作为余额段中的中性交易，月内正利息和无最低计息余额下两种计算简化为余额日积乘日利率并舍入。规格预期另从原始存入/取出事件按每日日终重建余额。

## 初态、事件和范围

- 一个被操作账户与独立的参照账户。被操作账户有已提交的普通存款、至少一笔由之前应计作业生成的有效应计以及两条借贷分录。参照账户在存取款动作中受到隔离。账户已激活、无冻结或透支、无收费和预扣税。以最小货币单位表示金额。期初的普通付息可为零额实际记录，仍产生 cutoff。模型区分全历史、截止不放宽、放宽一天及尚无付息截止的模式。
- 模型按产品选择三日的每日应计，或两日跨度的平均日余额应计。业务日、截至日期、原始历史、实际利率及四则运算有界。请求参数包括交易日（含截止前、当天、截止后两侧以及未来异常）、方向和金额。失败含日期验证、余额不足、账务阶段异常。已提交的行及分录均保留前值。账务阶段故障注入代表事务内异常，例如会计期间校验失败，源代码见会计处理器 :60。
- 事件由 TLC 排列多笔请求与应计作业。作业唯一目标是本账户的单账户执行。全局作业的其他账户提交、COB 外围以及重叠任务的数据库竞争未建模。仅检查同一实现按序重跑。
- 已固定正常身份、无其他客户组成员变动、正利率且无利息转移。产品范围不覆盖非零普通付息纠正（普通付息对账户余额的影响、税费、透支、最低余额、复杂日历和复利）、长期天数窗口、手续费账户和多个会计币种。外部故障仅到事务边界，未运行数据库、HTTP 服务或外围通知。

## 规则断言

分别检查两个许可模式的即时冲销，目标日期前与其他账户的隔离，原记录的完整保留，不重复入账，无受影响应计时无额外冲销，逐科目反向借贷、普通存取款及客户余额变化，受限截止当天认可与截止前拒绝，事务失败原子性，作业成功后的重算、已冲销同日的有效替代、零余额但非零利息、重算为零的净额、重复请求后的同日唯一及分录净额。作业失败单独检查，金额类断言有独立应达触发条件，避免用失败掩盖金额结果。

### 有界参数

| 参数 | 取值 |
| --- | --- |
| 每日应计 | 第 1 日存入 200，第 2 日存入 100。前次作业截至第 2 日，生成第 2 日金额 1 的应计。当前作业截至第 3 日。 |
| 跨日应计 | 第 1 日存入 300，前次作业截至第 2 日，生成金额 1 的应计。当前作业在同一业务日，两个日终余额共同决定该应计。 |
| 普通付息 | 有截止的场景在第 2 日已有普通付息记录，覆盖第 1 日且金额为零。模型允许第 1 日的存款、取款组合不会把这次普通付息改为非零，因此抽象掉该交易的零额分录。期初日为第 1 日，窗口在同一自然月。 |
| 利息比例 | 使用两位小数的货币和 365 天年基数，日利率为 1/500，可由年名义利率 73% 得到。余额日积换算为最小货币单位后按最近整数舍入。 |
| 存取款 | 最多 2 次请求。每日场景用 +20、−20、−150、−400，另在第 2 日及以后用 +500。跨日场景用 +20、+500、−300、−400。允许选早于开户和晚于业务日的日期以覆盖拒绝。 |
| 作业 | 最多 3 次单账户运行，可在任意两次请求之间或其前后发生。第 5 个事件后的状态自环。 |
| 配置 | 全历史。有 cutoff 且不放宽。放宽一天。启用 cutoff 但尚无实际付息日。跨日场景覆盖全历史和无实际付息日。 |

### TLC 结果与最短反例

包内 TLC 版本 `2026.12.06.053005`（`ee917f6`）。从复制有 `Model.tla` 和 `Model.cfg` 的包内两级临时目录，运行 `../../tlc -metadir states Model.tla`。类型检查生成 35,732 个状态，包含 16,743 个不同状态，队列清空，深度 6，用时 3 秒。逐个在临时 cfg 追加 `INVARIANT 算子名`，25 个业务断言中 16 个完成全图搜索，9 个有反例。25 个 `Unreached...` 均产生反例，证实各场景触发。金额单位为最小货币单位。

| 未满足断言 | 反例 |
| --- | --- |
| LimitedImmediate、BalanceAndCashGL | 受限不放宽。第 2 日取款 20 成功，第 2 日应计仍有效，余额从 300 变为 80，完整余额历史应为 280。 |
| RelaxedImmediate、NoDateImmediate | 放宽一天或配置受限但没有实际付息日期，第 1 日取款 150 成功，第 2 日应计仍有效。 |
| ExpectedSuccess | 受限不放宽。第 2 日取款 150，完整历史足够支付。取款校验仅看到后缀里的 100，返回余额不足。 |
| JobAmounts | 受限不放宽。第 2 日存入 500，随后作业成功。第 2 日已有应计及净额仍为 1，重算值应为 2。 |
| ZeroNet | 放宽一天。第 1 日取款 150，第 2 日日终余额降到 150，重算应计为零。随后作业成功但原应计和账务净额仍为 1。 |
| RepeatedJobCompletes | 全历史。第 1 日取款 20，作业成功生成替代应计。立即再跑，读取新应计的未初始化余额天数时失败。 |
| CumulativeNet | 受限不放宽。第 2 日取款 20、作业、同日存入 500、作业均成功。最终第 2、3 日各应确认 2，原有效记录各保留 1。 |

全历史即时冲销、保留原交易、更早及其他账户隔离、旧科目逐条反向、无额外冲销、失败回滚、同日替代和逐日有效记录唯一均在有界场景通过。跨日场景第 2 日取尽 300 时，第 1 日仍计息并成功生成应计。模型根据固定源码推演持久化结果，反例未通过运行真实服务复现。
