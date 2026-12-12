# 储蓄账户补录与应计

固定版本为 `69da08b9efd04e15156d3436b5285ab59e259ba7`，规则为 PR-4904-R01。PR #4904 材料给出有旧应计后发生余额变更的场景，PR #1933 给出截点模式及历史装载的场景。生产源码决定状态变更。

## 源码与可观察边界

下列缩写均相对 `src/`，用于定位包内固定源码。

- S 为 `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/`。P 为 `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/`。C 为 `fineract-core/src/main/java/org/apache/fineract/portfolio/savings/`。A 为 `fineract-provider/src/main/java/org/apache/fineract/accounting/journalentry/service/`。
- `S/api/SavingsAccountTransactionsApiResource.java:283–325` 的 ID 与外部 ID 写入入口解析成同一个 deposit/withdrawal 命令。`S/handler/DepositSavingsAccountCommandHandler.java:30–42` 和 `WithdrawSavingsAccountCommandHandler.java:30–42` 转给 `P/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:290–325,364–404`，外层包含事务。读回走 API 123–160、183–207、236–249，以账户、交易标识和持久化的 reversed 标志观察。单查 SQL 和字段读取见 `P/service/SavingsAccountTransactionReadServiceImpl.java:82–93`、`P/service/SavingsAccountTransactionsMapper.java:49–56,92–106`，列表依据 `P/service/search/SavingsAccountTransactionsSearchServiceImpl.java:96–130` 区分单独反转交易与被冲销原交易。
- `fineract-provider/src/main/java/org/apache/fineract/infrastructure/configuration/domain/ConfigurationDomainServiceJpa.java:366–388` 将全历史开关取反而形成 pivot 模式。`P/domain/SavingsAccountAssembler.java:344–393,423–428` 区分全量、空 pivot 与按 `interestPostedTillDate` 减配置天数查询。`S/domain/SavingsAccountTransactionRepository.java:44–55` 的截点查询含当天，开启放宽时另查截点前一天的最后有效余额。`S/data/SavingsAccountTransactionDataValidator.java:92–107` 先按开关判断。`S/domain/SavingsAccount.java:931–947` 再按取到的配置值校验。`S/domain/SavingsAccountSummary.java:81–86,235–248` 将运行余额的截点缓存作为瞬态字段。
- `P/domain/SavingsAccountDomainServiceJpa.java:100–173,185–254,277–316` 先记录已存在和已有冲销的各自 ID，随后运行写入、重算或重付息、取款余额验证、持久化与会计桥接。`S/domain/SavingsAccount.java:848–928,987–1080,1095–1128,1207–1289,1687–1760,2604–2614,3611–3637` 分别决定存取款、手续费、利息服务入口、余额限制、桥接名单与应计反转。普通存取款在全量分支调用冲销助手，pivot 分支只写入截点交易列表。冲销助手使用 ≥ D 的应计类型，交易原 ID、金额、日期保留，`S/domain/SavingsAccountTransaction.java:469–475` 设置反转标记。
- `S/service/SavingsAccountInterestCalculationServiceImpl.java:48–82` 根据全量或 pivot 开户余额重新生成交易的运行余额和摘要。`S/domain/SavingsAccount.java:740–846` 构造有效余额区间并使冲销记录的派生字段为空。`S/service/SavingsAccountPostInterestServiceImpl.java:44–56,77–188` 在早于已付息日时另走补付息分支。手工付息样例使用月配置。受限放宽样例的既有付息在该金额和舍入配置下仍为零。另一全历史样例补录前一日的款项并以新的金额替换历史正付息，重新记账的 GL 腿见 `A/AccrualBasedAccountingProcessorForSavings.java:162–167` 与 `fineract-core/src/main/java/org/apache/fineract/accounting/common/SavingsInterestPostingLegs.java:43–64`。手续费样例走普通取款自动收取固定费。`S/domain/SavingsAccountTransactionSummaryWrapper.java:40–103` 从款项、付息和手续费确定客户余额。`C/SavingsAccountTransactionType.java:35–44,180–188` 的应计类型没有余额借贷属性。
- `A/JournalEntryWritePlatformServiceImpl.java:448–461` 选择应计会计处理器。`A/AccrualBasedAccountingProcessorForSavings.java:45–68,124–155,171–189` 先做 GL 关账验证，再镜像反转项，正应计新交易生成利息支出/应付分录。`A/AccountingProcessorHelperImpl.java:523–534,616–622` 按原 ID 找系统未标记反转的会计行，相同 GL 科目和金额交换借贷。查询见 `fineract-accounting/src/main/java/org/apache/fineract/accounting/journalentry/domain/JournalEntryRepository.java:30–34`。记账关闭与余额不足两类失败均在领域对象已修改后出现，模型按外层事务回滚。晚关账场景先可暂记较晚的旧应计反转，在新存取款记账前命中较早的关账日期。
- 应计入口见 `S/jobs/addaccrualtransactionforsavings/AddAccrualTransactionForSavingsTasklet.java:37–48` 与 `fineract-provider/src/main/java/org/apache/fineract/cob/savings/AddAccrualForSavingsBusinessStep.java:37–45`。调度入口按账户新事务处理，COB 入口由外层事务执行，两者共享 `P/service/SavingsAccrualWritePlatformServiceImpl.java:75–126,129–215` 的账户生产器。`P/service/SavingsAccountReadPlatformServiceImpl.java:376–383` 和 `S/domain/SavingsAccountRepository.java:93–112` 选择活动、正利率、周期应计账户，后者查询文本未使用其 savingsId 形参。模型观察各账户生产器的提交。生产器强制全量加载，从保存的起点或激活日起算，现有日期和已冲销日期分别取自全历史。只有日期无记录或已有记录全部冲销且算出的利息非零才新增，仍把起点写回 accruedTillDate。
- `C/domain/SavingsInterestCalculationUtil.java:45–90,93–133`、`C/SavingsInterestCalculationType.java:44–48`、`C/SavingsPostingInterestPeriodType.java:27–38,61–86` 控制期间。应计生产器以计算方式枚举值解释期间，日余额方式成为逐日，平均余额方式解析为 INVALID，落到截至日的整个区间。已付息样例的手工日可截断期间。`C/domain/interest/PostingPeriod.java:110–171,293–305,342–372` 与 `SavingsAccountTransactionDetailsForPostingPeriod.java:47–75,95–130` 从选入交易/运行余额区间构建日结余额。`MonthlyCompoundingPeriod.java:37–111,114–172` 在所选未跨月样例内计算按日余额的等价加权和。应计新行只有运行余额、未派生日期区间，直到后续存取款的每日余额重算。
 
## 有限状态、事件与检查

日期 1–5 表示同月相邻营业日期，初始主账户余额来自一至两笔历史存款，截点配置另有实际金额为零的既往手工付息。日利率 0.001，金额单位为分，区间内按租户 HALF_UP 配置舍入至分。复用同一个应计生成器准备两个账户先前有效的应计及其原分录，主账户历史到第 4 日，另一个账户作为隔离观测。独立样例包括全历史逐日、全历史整段和整段截至日推进、全历史重新付息、打开受限开关但尚无付息截止日、严格截点（有/无截点前现金余额）、放宽一天、固定费用与提前或晚期会计关账失败。原会计科目与当前映射分开，关闭日期使用旧应计已经记账后才可创建的设置。

状态保存持久化交易及行号标识、对应系统 GL 行、账户余额、应计起点、操作观测前快照和运行计数。每条运行最多两次写入请求和两次作业，写入、写入后插入作业、无余额变化的再次作业均可达。模型在活动结束后按事务提交状态读回。交易输入为种类、D、绝对金额，并按账户配置加载相应集合；先验证截点，再在暂存版本反转、加存取款/费用、刷新余额字段并检查取款最低余额，按会计科目、账期逐笔写入。成功发布暂存结果，拒绝保留上一份持久化快照。作业按截至日及旧有效/冲销数量决定创建记录，并在模型中重跑。固定的初始余额和原始交易 ID 支持独立的规则预期，不以生产器是否成功为触发条件。

`checks.json` 逐项检查可接受日期的存取款成功、全历史和受限模式的立即冲销、旧身份/其他账户/既冲销记录保留、无应计影响时的零新增反转、原 GL 的等额反向、合理客户余额、受限当天及更早交易、失败原子性、旧记录同日重新应计、零期末余额仍有利息、重算为零、日期唯一性、累计金额和总账以及作业重跑。所有判定为已确定条款。每一项具有单独场景触发断言。

范围为直办储蓄账户、启用周期应计、非透支、有效客户和状态、单事务串行、同币种。金额限于能观察舍入和完全提空的样例。手工付息场景覆盖已有零金额付息、零金额保留以及全历史正利息重新入账，固定费覆盖有收费的取款。未覆盖月末复利、透支双口径、账务未配置、业务开关切换、审批和并发，也未连接 API 或数据库。另一个账户不执行存取款且在观测作业中无余额变更。
