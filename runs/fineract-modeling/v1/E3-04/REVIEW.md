# PR-4885-R02 源码复核

**结论为 qualified。** 对独立储蓄应计作业，源码支持逐户捕获异常并在批尾抛出。候选查询正常执行、Spring Batch 按默认属性回滚 tasklet、业务写入共享该事务时，整轮回滚符合源码，分户保留不符合。重跑验证适用于固定营业日、单个期间、串行执行和已排除故障的账户。TLC 没有验证服务能实际进入这些状态。

## 入口、持久化与状态域

- `AddAccrualTransactionForSavingsConfig.java` 的 `addAccrualTransactionForSavingsStep`（44–46 行）把同一事务管理器交给单个 tasklet。`AddAccrualTransactionForSavingsTasklet.java` 的 `execute`（37–49 行）读取营业日并转抛异常。候选经 `SavingsAccrualWritePlatformServiceImpl.java` 的 `addAccrualEntries`（70–74 行）和 `SavingsAccountReadPlatformServiceImpl.java` 的 `retrievePeriodicAccrualData`（376–382 行）读取活跃、定期应计账户。`SavingsAccountRepository.java` 的 `findAccrualData`（92–112 行）按正名义利率、日期、账户 ID 选取，并声明了 JPQL 未引用的 `@Param("savingsId")`。独立作业也调用该查询，只是传入空值。包内缺少仓库初始化和参数绑定实测，初始可达性有此先决条件。
- `SavingsAccrualWritePlatformServiceImpl.java` 的 `processAccrualData`（85–115 行）跳过缺应收映射的特定透支产品，按候选进度或激活日开始。第 128–138 行把计息方法值用于期间枚举，日均模式可以走 `SavingsPostingInterestPeriodType.java` 的 `fromInt`（61–86 行）无效枚举分支，由 `SavingsInterestCalculationUtil.java` 的 `determineInterestPostingPeriods`（45–90、93–124 行）得到一个截止于营业日的期间。旧冲销初态有可执行路径。 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java` 的 `undoTransaction`（802–842、866–869 行）修改并保存交易，`SavingsAccount.java` 的 `undoTransaction`（2178–2195 行）标记冲销，`AccountingProcessorHelperImpl.java` 的 `createJournalEntriesForReversedSavingsTransaction`（509–520 行）追加反向行。模型省略了旧原始分录及反向物理行，其净额为零。
- `SavingsAccrualWritePlatformServiceImpl.java` 的 `addAccrualTransactions`（174–204 行）按期间末日期和同日全冲销条件去重，跳过零金额，先刷写储蓄账户再过账。第 179、202 行把起始日写回进度，完成期间后仍未推进至截止日。`SavingsAccount.java` 的 `deriveAccountingBridgeData`（1687–1732 行）区分已有 ID 与新 ID、已有冲销与新冲销。`SavingsAccountDomainServiceJpa.java` 的 `postJournalEntries`（298–316 行）和 `JournalEntryWritePlatformServiceImpl.java` 的 `createJournalEntriesForSavings`（448–464 行）参与外层事务。`AccrualBasedAccountingProcessorForSavings.java` 的同名方法（45–67、171–189 行）按分支查关账并按利息符号选择科目，顺序写借贷。`AccountingProcessorHelperImpl.java` 的 `createCreditJournalEntryForSavings`、`createDebitJournalEntryForSavings` 与 `persistSavingsJournalEntry`（1014–1028、1128–1141、1559–1560 行）使用同一储蓄交易 ID 保存各自分录，过账入口统一刷写。
- `JpaTransactionConfig.java` 的 `jpaTransactionManager`（39–48 行）提供主 JPA 管理器并允许定制。`ExtendedJpaTransactionManager.java` 的 `doBegin`、`doCommit`（61–88、92–115 行）委托 JPA。`JobExecutionException.java`（32–44 行）和 `MultiException.java`（49–65 行）表明批尾抛出的是受检异常。计算异常在服务内捕获，整轮回滚证据依赖 tasklet 对该外抛异常的回滚规则。事务资源已标记回滚后，后续读、写是否还能执行到特定位置取决于数据库和 JPA 提供器。

## 逐项检查

| 不变式 | TLC | 源码判断 |
| --- | --- | --- |
| `ContinueAfterError` | 通过 | **supported**。`processAccrualData`（93–115 行）在每户循环内捕获 `Exception`，直至循环后才抛出。尝试包括后续账户的装载，后续账户能否完成写入由事务资源状态决定。 |
| `ReportMixedFailure` | 通过 | **conditional**。tasklet（37–49 行）转抛，`JobStarter.java` 的 `run`（101–113 行）将失败 Batch 状态传给调度层，`SchedulerJobListener.java` 的 `jobWasExecuted`（78–112 行）存储失败历史。提交请求返回 202（`SchedulerJobApiResource.java` 的 `dispatchExecuteJob`，186–200 行）。循环取 `e.getCause()`（110 行），无 cause 时异常详情格式化会解引用空值（`MultiException.java` 的 `getMessage`、`printStackTrace`，73–83、101–117 行）。历史实际落库仍依赖框架和监听器走完失败处理。 |
| `FailedAccountAtomic` | 通过 | **conditional**。账户级联写入、进度和双腿刷写均在 tasklet 内，刷写并非事务提交。按 tasklet 默认回滚且共享同一事务时，失败账户没有提交新增；模型未读取物理库行。 |
| `RetryCompletesOnce` | 通过 | **conditional**。`NextJobParametersResolver.java` 的 `resolve`（68–72 行）为重新发起递增运行 ID，候选和账户历史重新读取。稳定候选、固定期间和恢复后的入账配置支持补齐及同 ID 双腿。金额、映射和两科目的净额在模型中由固定输入和分录集合推导（`Model.tla` 16、196–200、234–239 行），没有独立检验实际金额或余额更新。 |
| `RepeatDoesNotRebook` | 通过 | **supported**。同日期存在有效应计、且桥接见到既有交易 ID 时不会再入账，零额无交易（`addAccrualTransactions` 174–204 行及 `deriveAccountingBridgeData` 1710–1719 行）。干净重跑探针显示已有有效 ID 留存并有零额账户。范围限于模型的单期、顺序和有效日期对照。 |
| `WholeRoundRollback` | 通过 | **conditional**。单 step、参与式过账和批尾异常支持整轮回滚，前提是 tasklet 回滚受检异常。之后按提交前状态重新处理，见 `addAccrualEntries`、`processAccrualData`（70–115 行）及 `resolve`（68–72 行）。净额等式由同一模型数据库视图相等推出。 |
| `OnlyFailedAccountRollback` | 违反 | **conditional**。首反例的保存失败和后户再遇保存失败属于可行的资源状态假设，轨迹单独不能展示一个完成全部写入的好账户被回滚。源码中可先让首户完成账户及分录刷写，再让末户因其网点关账抛错（`AccountingProcessorHelperImpl.java` 的 `checkForBranchClosures`，602–609 行），两户仍受同一批尾回滚决定。另有独立进度限制，若“相应进度”指覆盖截止日，干净成功也只写回起始日（`addAccrualTransactions` 179、202 行）。 |

## 证据与剩余义务

- 校验了三份冻结输入的哈希。原始日志显示 TypeOK、五项共同检查和整轮选项分别走完 2,576 个不同状态。分户选项原始轨迹为 12 状态，第一户保存异常，第二户进入并计算后也在保存阶段失败，批尾报告失败，已提交交易和分录均空，两个进度保留为 1。保存故障来自模型注入，轨迹没有提供具体约束或资源错误。第二户保存前还可能因 JPA 装载或查询先失败，或能完成刷写后一起回滚。贷方中途失败另有程序顺序依据，先保存借方，再查贷方科目（`AccountingProcessorHelperImpl.java` 的 `createDebitJournalEntriesForSavings`、`createCreditJournalEntriesForSavings`，790–801 行）。分录刷写故障位置有明确调用，具体数据库错误待核实。
- 七个登记的触发探针均有原始违反轨迹。混合探针用两个可获息输入和一次故障命中触发，没有要求好账户完成刷写，尝试探针也没有读取 `attempted` 作为前提。重跑和重复探针用轮次及终点触发，没有把成功结果放进前提。包内没有分故障位点、末户故障、旧冲销或 `CleanThroughDate` 的独立原始日志，相关路径只能审阅模型定义及源码。模型 `FinishBatch`（158–167 行）直接从外抛或回滚标记决定结果。检查能够探测模型中观察值的偏差，Spring 回滚策略、Batch 终态和调度历史持久化仍需独立证据。终态不变式也未给出遭停顿或挂起时的活性承诺。
- 总账断言覆盖提交分录的净额贡献。 `JournalEntryRunningBalanceUpdateServiceImpl.java` 的 `updateRunningBalance`、`updateOrganizationRunningBalance`（70–79、157–185 行）另行写累计余额字段。模型没有检验这些字段或异步汇总的读回。 `JobRegisterServiceImpl.java` 的 `createJobDetail`（368–386 行）配置同一 Quartz 作业不并发，储蓄装载走非悲观锁路径（`SavingsAccountRepositoryWrapper.java` 的 `findOneWithNotFoundDetection`、`findSavingsWithNotFoundDetection`，64–69、105–117 行）。并行 COB 或其他写入、各数据库隔离和锁行为、多个应计日、混合正负号及重复候选均未覆盖。COB 有不同外层入口（`AddAccrualForSavingsBusinessStep.java` 的 `execute`，37–45 行）。
