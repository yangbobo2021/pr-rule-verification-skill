# 储蓄应计作业失败和重跑模型

## 范围和源码路径

对象为 PR-4885-R02 指定的独立全量作业 Add Accrual Transactions For Savings。同一租户、币种、营业日内有两个符合条件的储蓄账户。两个账户可以共享应计总账科目。另覆盖无故障重跑、无金额和既往已冲销记录，以检验重复过滤。COB 方法调用同一处理循环，但外层不同。其传入账户的 SELECT 声明了 `savingsId` 参数而查询体没有相应谓词。本模型只对独立作业下结论。

以下路径中的 `*` 表示 Java 包名前缀 `src/main/java/org/apache/fineract/`。

| 阶段 | 源码路径和行号 |
| --- | --- |
| 配置与入口 | `src/fineract-savings/*/portfolio/savings/jobs/addaccrualtransactionforsavings/AddAccrualTransactionForSavingsConfig.java:38–57` 将事务管理器交给单个 tasklet step，使用 step 构造器默认事务属性。手工触发经过 `src/fineract-provider/*/infrastructure/jobs/api/SchedulerJobApiResource.java:167–199`、`src/fineract-provider/*/infrastructure/jobs/handler/JobExecuteCommandHandler.java:43–50` 和 `src/fineract-provider/*/infrastructure/jobs/service/JobRegisterServiceImpl.java:89–115,248–257,380–381`，由调度器调用作业。发起接口的响应只确认提交了运行请求。`src/fineract-savings/*/portfolio/savings/jobs/addaccrualtransactionforsavings/AddAccrualTransactionForSavingsTasklet.java:37–49` 使用营业日，转抛 `MultiException`，正常结束时返回 FINISHED。 |
| 事务与作业状态 | `src/fineract-provider/*/infrastructure/core/config/jpa/JpaTransactionConfig.java:39–48` 提供主 JPA 管理器。`src/fineract-core/*/infrastructure/core/persistence/ExtendedJpaTransactionManager.java:79–115` 委托 JPA 开始和提交并转换 JPA 回滚异常。`src/fineract-core/*/infrastructure/jobs/exception/JobExecutionException.java:32–44` 和 `src/fineract-core/*/infrastructure/core/exception/MultiException.java:49–68` 给出受检异常继承。`src/fineract-provider/*/infrastructure/jobs/service/JobStarter.java:77–112` 启动作业并向调度层报告失败。`src/fineract-provider/*/infrastructure/jobs/service/SchedulerJobListener.java:78–112` 依据异常保存历史状态。`src/fineract-provider/*/infrastructure/jobs/api/SchedulerJobApiResource.java:241` 读历史。 |
| 候选、取数与异常汇总 | `src/fineract-provider/*/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java:376–382` 使用 ACTIVE 和 ACCRUAL_PERIODIC，在 `src/fineract-savings/*/portfolio/savings/domain/SavingsAccountRepository.java:92–112` 限定正名义利率、关户日与已计提日并按 ID 排序。`src/fineract-provider/*/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java:70–115` 打开或参与事务，跳过缺应收映射的允许透支储蓄，逐个加载账户，起始日为空则取激活日，捕获账户异常并在循环完毕后统一抛出。COB 入口见 `src/fineract-provider/*/cob/savings/AddAccrualForSavingsBusinessStep.java:37–45`。 |
| 计算、过滤和储蓄写入 | `src/fineract-provider/*/portfolio/savings/domain/SavingsAccountAssembler.java:343–346,354–393` 按账户 ID 取实体并关闭 pivot 路径。`src/fineract-provider/*/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java:118–204` 先抓取现有交易和反转 ID，按期从交易历史、有效利率、配置和上期余额计算。已存在有效同日应计时跳过，日期无记录或同日记录全部反转时可重建，零金额不加交易。第 179 行将 `accruedTillDate` 赋为 `fromDate`，循环未修改该值，第 202–204 行写回该值、刷写账户再过账。`src/fineract-core/*/portfolio/savings/domain/SavingsInterestCalculationUtil.java:45–90,93–128` 和 `src/fineract-core/*/portfolio/savings/domain/interest/PostingPeriod.java:293–305` 支持期末及计息抽象。`src/fineract-savings/*/portfolio/savings/domain/SavingsAccount.java:306–308,336–337,671–689,2692–2697,3680–3682` 保存级联交易和进度列。`src/fineract-savings/*/portfolio/savings/domain/SavingsAccountRepositoryWrapper.java:205–206` 调用存储库的 saveAndFlush。 |
| 过账桥接与实际写入 | `src/fineract-provider/*/portfolio/savings/domain/SavingsAccountDomainServiceJpa.java:298–316` 的服务参与外层事务。`src/fineract-savings/*/portfolio/savings/domain/SavingsAccount.java:1687–1732` 将新增 ID 或本次新被冲销的 ID 放进桥接记录。`src/fineract-provider/*/accounting/journalentry/service/JournalEntryWritePlatformServiceImpl.java:448–464` 的过账入口参与事务，调用处理器后统一 flush。`src/fineract-provider/*/accounting/journalentry/service/AccountingProcessorForSavingsFactory.java:36–48` 选应计处理器。`src/fineract-provider/*/accounting/journalentry/service/AccrualBasedAccountingProcessorForSavings.java:45–67,171–189` 查关账及按利息符号选择总账方向，再分别写借贷。正号使用利息支出和应付，另一条使用应收和利息收入，两条支路都有同一事务中的两条腿。`src/fineract-provider/*/accounting/journalentry/service/AccountingProcessorHelperImpl.java:602–609,750–801,1014–1028,1128–1141,1380–1409,1553–1560` 验证关账，分别取得映射，用储蓄交易 ID 创建并保存分录。 |
| 读回与重跑 | `src/fineract-savings/*/portfolio/savings/api/SavingsAccountTransactionsApiResource.java:124–151` 和 `src/fineract-provider/*/portfolio/savings/service/SavingsAccountTransactionReadServiceImpl.java:73–93` 可读取持久储蓄交易。进度由上面的候选查询重读。`src/fineract-provider/*/accounting/journalentry/api/JournalEntriesApiResource.java:181–191,259` 公开查询分录。`src/fineract-provider/*/infrastructure/jobs/service/aggregationjob/JournalEntryAggregationJobReader.java:79–105` 按科目汇总借贷原始行。`src/fineract-provider/*/accounting/journalentry/service/JournalEntryRunningBalanceUpdateServiceImpl.java:220–249` 计算真实科目余额方向。模型的共享余额是两条共享总账科目已提交金额的有效贡献。`src/fineract-provider/*/infrastructure/springbatch/NextJobParametersResolver.java:60–72` 为再次发起产生新运行 ID。 |

## 初态、参数和执行

- 两个账户按 ID 排序。有效利息固定为 2、3 个记账最小单位，以一个到期区间和合法余额历史抽象计息。正常对照允许其中一个计算为零。本轮候选与计息日期固定，已计提起日可以为空或早于区间期末。日期 0、1、2 分别代表空值、有效起日、同一截止日。日均余额模式值为 2，服务第 128–129 行将该值传给期末枚举，走缺省期末分支，可产生这个区间。参见 `src/fineract-core/*/portfolio/savings/SavingsInterestCalculationType.java:44–48`、`src/fineract-core/*/portfolio/savings/SavingsPostingInterestPeriodType.java:61–85` 和 `src/fineract-core/*/portfolio/savings/domain/SavingsInterestCalculationUtil.java:93–124`。其他周期边界、复利和小数舍入已折算为输入。可有一个同日旧冲销记录，对应同日先完成一次并通过撤销交易路径冲销。旧交易已写入有效起日，已互抵的历史分录对净余额贡献为零。参见 `src/fineract-provider/*/portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:802–842,866–869`、`src/fineract-savings/*/portfolio/savings/domain/SavingsAccount.java:2178–2195` 和 `src/fineract-provider/*/accounting/journalentry/service/AccountingProcessorHelperImpl.java:509–520`。新交易用账户和轮次组成独立身份；同一账户同一日期的重复交易仍有不同 ID。共享总账科目另有非本轮基线。
- 首轮无故障或在一个本来可完整计提的账户上发生异常。异常位置为计算、账户保存、分录首腿之前、已加入借方后、统一刷写分录。可对应计息抛错、数据库保存失败、关账校验失败、贷方映射查找失败或分录刷写失败。每次只注入一个原发故障，故障可先于或后于另一账户。事务已被标记回滚时，后续账户仍进入循环，其写入允许暂时成功或因资源状态再失败。
- Step 起动时取已提交进度快照。每个账户从快照决定起日，记录进入尝试，保留计算前 ID，求出一个区间并应用有效同日记录过滤。计算后在共享的未提交事务视图写储蓄行和原起日。账户 flush 之后从新旧 ID 的差集构造分录，分别加入借方、贷方，再 flush。捕获的异常进入本轮集合，未提交状态留到 step 结束统一处理。
- 批尾先按异常集合产生返回或抛出，再由外层 step 决定提交并对外发布结果。依赖 Spring 的默认 REQUIRED 传播、运行时异常标记参与事务回滚和 Spring Batch tasklet 默认对抛出的异常回滚。源码树没有 Spring 实现，配置未覆盖相关默认行为。折算时区分计算异常在服务内被捕获且未标记回滚，与保存、过账异常还跨过事务代理。全轮回滚因 tasklet 抛出异常触发，不依赖计算异常本身是否跨代理。模型在后置事务视图读取已提交数据，省略提交后读入缓存或副本的延迟。
- 首轮结束后同一营业日再次发起。故障已排除，第二轮按实际已提交历史重新查询。首轮失败时再运行一次无故障同日对照，观察有效应计的日期去重和原 ID 保持。终点自环。事务资源整体不可用、独立总账汇总任务、两轮并发、未来区间、计息金额验证、修复操作、多个候选期及数据库触发器不在界内。两账户足以覆盖异常前序与后序及其共享科目增量。保存失败阶段的暂存对象代表事务中可部分被刷写的状态，未主张数据库已写入物理行。

## 检查和缺项

- 共同条件分别检查遇到首账户异常后继续尝试、混合轮报告失败、原发失败账户的有效交易和双腿及进度没有变化，以及随后同日重跑补齐且每个有利息的账户仅保留一个有效计提和同 ID 双腿。额外同日重跑一轮校验重复抑制及零金额对照。触发由输入、已注入异常、完成事件和轮次判定，不依赖预期结论。
- 选项 1 检查首轮整个已提交储蓄和分录视图及共享余额回到期初，重跑重新产生本轮两笔。
- 选项 2 检查首轮成功账户留下完整交易、借贷、已覆盖截止期的计提进度和对应共享余额增量，失败账户原样。代码未推进已覆盖截止期的进度，且独立 step 在任一账户异常退出后整体回滚。重跑完成和去重通过共同条件另行检验。
- 模型未覆盖 COB 的实际工作单元、COB 产生的异常聚合和独立事务归属，也未把定期作业运行历史的单独保存失败纳入业务异常范围。循环将 `e.getCause()` 放入错误列表，原发异常没有 cause 时可留空，错误详情格式化会解引用条目。已建模的是错误列表非空、抛出和 job 失败状态，错误文本的完整性属于缺项。参见 `SavingsAccrualWritePlatformServiceImpl.java:108–114` 和 `MultiException.java:53–65,71–83,100–107`。

## TLC 验证

使用包内 `tlc`，版本 2026.12.06.053005，修订 ee917f6。将模型复制至包内临时目录，运行 `../tlc -config Model.cfg Model`，再把每个检查名分别作为第四行 `INVARIANT <名称>` 写入临时配置，调用 `../tlc -config Check.cfg Model`。Java 临时路径通过 `JAVA_TOOL_OPTIONS=-Djava.io.tmpdir=<包内临时目录>` 指定。

- 类型、五项共同条件和选项 1 各自完成了全图搜索。每次生成 2,644 个状态，2,576 个不同状态，队列清空，最大搜索深度 54。
- 选项 2 的首次反例深度 12，生成并发现 629 个不同状态，停止时队列 63。两个账户初始没有同日有效应计，进度均为 1。轨迹依次为启动、进入账户 1、计算并暂存、保存异常、继续进入账户 2、计算并暂存、共享事务回滚标志下保存也失败、循环结束、抛出、外层回滚并报告失败。两个账户曾进入尝试，最终已提交应计和分录均为空，进度仍为 1，共享科目余额维持 11 和 17。
- 后序故障的可达轨迹深度 14。账户 1 的应计、借贷腿和分录刷写均成功，随后账户 2 计算失败，事务此时没有提前标记回滚。批尾抛出的异常仍导致整轮回滚，账户 1 已暂存的三条记录全部消失。
- 七项检查的触发断言均被反例证实可达。五个原发故障边界的最短轨迹深度分别为 14、12、13、14、15。另验证后序故障、无故障同日重复、零金额和已有冲销四类对照可达。可达断言的预期结果是违反该断言。
- 独立进度诊断 `CleanThroughDate` 在深度 18 找到反例。干净首轮提交两笔应计及各自双腿，两个账户进度仍为 1，截止日为 2。该诊断用于解释进度来源，规则共同条件独立判定。以上是有界模型验证及源码推导。
