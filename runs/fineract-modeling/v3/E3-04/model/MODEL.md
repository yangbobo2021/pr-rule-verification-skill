# PR-4885-R02 储蓄应计作业失败及重跑

基于生产版本 `13133527347fbdc27cb0852f7370ecd4d0b3f6ae`。同期功能材料用于选择定期应计、正负利息、产品总账映射和旧账户。规则的两种提交口径分别检查。观察点是任务步骤结束后，同一营业日依次执行失败轮、故障修复后的重跑、成功后再跑一次。共享总账按四个映射账户各自的自然余额计量。

## 执行路径

以下源码位置均在包内 `src/`，Java 路径从各模块的 `src/main/java/org/apache/fineract/` 起算。

| 步骤 | 文件和行号 | 模型对应行为 |
| --- | --- | --- |
| 作业和事务入口 | `fineract-savings/portfolio/savings/jobs/addaccrualtransactionforsavings/AddAccrualTransactionForSavingsConfig.java` 36–57，及同目录 `AddAccrualTransactionForSavingsTasklet.java` 35–49 | 单步骤、单 tasklet，以营业日调用整批服务。tasklet 退出时以受检作业异常报告聚合故障。 |
| 候选读取 | `fineract-provider/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java` 377–382，`fineract-savings/portfolio/savings/domain/SavingsAccountRepository.java` 92–112 | 查询活跃、名义年利率大于零、定期应计、关闭日期与进度空或不晚于截止日的账户，按 ID 排序，同时取产品透支配置和映射 18。 |
| 逐户处理和捕获 | `fineract-provider/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java` 70–75、85–115，`fineract-provider/portfolio/savings/domain/SavingsAccountAssembler.java` 343–356、391–394 | 允许透支的普通储蓄账户缺少应收映射时跳过。逐户进入循环，加载交易并读取原进度，空值回退到激活日。任何户内异常记入错误列表，循环处理后续候选，最后抛出聚合错误。 |
| 计算与账户写入 | `SavingsAccrualWritePlatformServiceImpl.java` 118–204，`fineract-core/portfolio/savings/domain/SavingsInterestCalculationUtil.java` 45–99，`fineract-core/portfolio/savings/domain/interest/PostingPeriod.java` 293–304、371–374，`fineract-savings/portfolio/savings/domain/SavingsAccount.java` 305–308、336–337、688–691、2696–2698、3680–3682，及同目录 `SavingsAccountRepositoryWrapper.java` 205–207 | 固定一个到期期间。有同日未反转应计时不创建。非零利息构造本金字段为绝对额、透支金额字段为有符号利息的交易。账户的 `accruedTillDate` 从 `fromDate` 初始化并原值保存。进度空值可变为激活日，已存在的进度保留。账户与新增交易级联保存并刷新。 |
| 转入会计 | `fineract-provider/portfolio/savings/domain/SavingsAccountDomainServiceJpa.java` 298–317，`fineract-savings/portfolio/savings/domain/SavingsAccount.java` 1687–1732、1749–1761，及同目录 `SavingsAccountTransaction.java` 704–730 | 会计桥选择新增交易 ID 和新反转。本例没有新的反转操作，旧历史不再入桥。 |
| 准备和保存分录 | `fineract-provider/accounting/journalentry/service/JournalEntryWritePlatformServiceImpl.java` 448–464，同目录 `AccountingProcessorForSavingsFactory.java` 36–48、`AccrualBasedAccountingProcessorForSavings.java` 45–60、171–190，及 `AccountingProcessorHelperImpl.java` 242–250、602–610、750–775、790–801、1014–1028、1128–1141、1380–1409、1553–1561 | 定期会计走应计处理器。账户保存后检查机构结账。正额借储蓄利息费用贷应付利息，负额借应收利息贷利息收入，两条分录各自找映射并按本次储蓄交易 ID 保存，之后一次刷新。选取同一币种和机构且产品共享这些总账账户的健康路径。 |
| 提交与读回 | `fineract-provider/infrastructure/core/config/jpa/JpaTransactionConfig.java` 39–48，`fineract-provider/infrastructure/jobs/service/JobStarter.java` 77–82、108–114，`fineract-provider/infrastructure/jobs/ScheduledJobRunnerConfig.java` 102–112、136–141，`fineract-core/infrastructure/jobs/exception/JobExecutionException.java` 32–44，`fineract-core/infrastructure/core/exception/MultiException.java` 49–68，`fineract-provider/portfolio/savings/service/SavingsAccountTransactionReadServiceImpl.java` 73–94，`fineract-provider/accounting/journalentry/service/JournalEntryReadPlatformServiceImpl.java` 97–134、245–254，及同目录 `JournalEntryRunningBalanceUpdateServiceImpl.java` 220–246 | 步骤及服务使用相同的默认 JPA 事务，账户内没有独立提交或保存点。默认 Spring Batch tasklet 事务属性对退出的异常回滚，包括受检异常。这是步骤依赖的框架语义，包内未提供 Spring Batch 实现。存储或内层会计的运行时异常亦可标记仅回滚，私有方法里的纯计算异常可以只有末尾的 tasklet 异常触发回滚。错误聚合保存 `e.getCause()`，异常原因可为空，模型检查失败结果，异常消息和堆栈格式不在范围内。读回基于已提交的储蓄交易和分录。总账自然余额从各已提交分录推导，不把事后余额更新作业当作同时写入的余额。 |

## 初态、事件及界限

- 两个符合条件、ID 有序的账户共享产品指定的总账账户。正负舍入结果为独立输入，覆盖同号汇集到同一总账账户及异号走不同会计科目。账户 1 在上次业务日已有有效应计、对应的两条分录与非空进度。账户 2 已激活，旧进度为空。另取账户 1 存在本期已反转的旧应计，保留该原交易及正反分录，源于账户交易撤销和分录镜像路径（`SavingsAccount.java` 2179–2196，`AccrualBasedAccountingProcessorForSavings.java` 60–68）。另一候选情形取零利息、产品缺少映射 18 被跳过，或活跃状态筛出。正常账户产品选择与存期均固定到能算出非零应计的一期。
- 初态选择一个故障账户、一个故障位置和故障后的存储上下文是否还能处理后户。计算故障代表在创建/计算期间发生、未穿过内层事务代理的异常。具体可能入口为可空透支利率在计算期间被直接除以 100，见 `SavingsAccount.java` 279–280、2070–2072 和应计服务 152–168。当前账户构造流程会把空值规范化，故此样例的空值是旧存储输入。保存故障代表 `saveAndFlush` 的持久层异常。会计故障保留机构结账阻断、借方保存后贷方映射缺失、分录刷新失败三个位置。结账阻断样例允许成功账户在同一共享总账科目但不同机构，这时采用组织口径余额。
- 作业以候选列表按 ID 开始，逐户尝试、计算、保存账户、检查会计前置条件、存借、存贷、刷新分录、返回或捕获错误。存储刷新失败后，可选分支让后户仍进入循环并在保存处受已受损的持久上下文阻断。事务工作集与已提交库分开。结束时根据是否聚合异常或仅回滚标记选择回滚或提交。重跑在相同营业日重新查询已提交库，故障输入已经修复。第三次运行观察已有有效应计日期和交易 ID 的去重。
- 日期用 1（激活及历史应计）和 2（本轮截止）表示，0 表示空日期。金额用小整数表示舍入后的应计。新交易 ID 由账户和轮次标识，各分录保留独立写入身份并绑定其储蓄交易 ID，以便检测在不同轮次对同一交易的重复入账。未建精度算法、多期间参数及调度并发。未模拟单户 COB 入口、人工或自动反转流程、外部总账更新作业、数据库故障码和恢复机制。旧交易仍与新增交易区分。模型中有业务日截止与活跃条件谓词，固定配置下省略其他等价筛选输入的组合。

## 独立检查

- 确定项分别检查继续尝试、失败报告、故障账户的应计/分录/进度无有效变化，以及恢复重跑和再次执行后应计、分录、总账净额只保留一次。检查条件来自轮次、取样配置和作业边界，成功状态或写入结果不作触发前提。
- 选项 1 在失败轮结束检查整轮账户交易、分录、进度和共享总账均保留初态，并检查恢复重跑中两个应当有新增应计的账户都重新生成。
- 选项 2 在失败轮结束分别检查健康账户的有效应计、正确借贷分录、进度和共享总账余额，以及重跑仅对原故障账户补写。进度按本次期间已完成应覆盖至期间末日解释，源码使用的起始日哨兵单独保存以供观察。
- 应计有效性按账户、应计日期、交易状态和实际金额检查。分录按绑定的账户交易号、借贷、科目和金额检查。总账按全账户共享科目的余额核对，不用借贷加总为零代替逐科目验证。
