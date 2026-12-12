# PR-4885-R02 储蓄应计作业

固定版本 `13133527347fbdc27cb0852f7370ecd4d0b3f6ae`。模型读回独立定时作业在事务结束后留下的储蓄应计、借贷分录、账户计提进度和共用总账的净变动。规则的两个选项分别检查失败轮结束时和修复后重跑时的结果。共同要求单独检查。

## 源码与抽象

下列源码路径相对于包内 `src/`。`provider`、`savings`、`core` 分别指对应 `fineract-*/src/main/java/org/apache/fineract/`。

| 路径 | 模型保留的决定 |
| --- | --- |
| `provider/infrastructure/jobs/service/JobRegisterServiceImpl.java:368–386`，`savings/portfolio/savings/jobs/addaccrualtransactionforsavings/AddAccrualTransactionForSavingsConfig.java:43–57`、`AddAccrualTransactionForSavingsTasklet.java:37–49` | 独立作业由 `fineract-savings/src/main/resources/db/changelog/tenant/module/savings/parts/parts/2001_add_savings_accrual_job.xml:25–44` 注册，初始不自动启用。同一 JobDetail 按轮执行。每轮以线程业务日期进入一个绑定事务管理器的 tasklet，再进入服务。 |
| `provider/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java:376–382`，`savings/portfolio/savings/domain/SavingsAccountRepository.java:92–112`，`provider/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java:70–115` | 以状态、正名义年利率、周期应计会计、关闭日、进度日查询候选，按账户 ID 排序。账户类型为普通储蓄、产品允许透支且缺应收映射时在加载前跳过，即便余额为正。空查询仍经过配置读取，配置读错误在逐户 catch 之外。 |
| `provider/portfolio/savings/domain/SavingsAccountAssembler.java:343–356,383–394`，`savings/portfolio/savings/domain/SavingsAccountRepositoryWrapper.java:64–70,105–117,205–207`，前述应计服务 118–168 | 通过 ID 加载全量交易，保存旧 ID 和已冲销 ID。旧进度为空时从激活日开始。计算类型 1、2 分别进入每日和 INVALID posting 窗口，posting 配置 1、8 分别进入每日和 INVALID compounding。手工过账日可以缩短窗口。透支率为 null 时，只在存在待计算窗口且到达 divide 时抛出。 |
| `savings/portfolio/savings/domain/SavingsAccount.java:631–638,671–672,688–705,3722–3725`，`core/portfolio/savings/domain/SavingsInterestCalculationUtil.java:45–88,93–128`、`interest/SavingsAccountTransactionDetailsForPostingPeriod.java:47–75,95–130`、`interest/PostingPeriod.java:110–170,293–305,342–387`、`interest/DailyCompoundingPeriod.java:44–94`、`interest/EndOfDayBalance.java:97–129,139–166` | 保留有效本金交易和有效手工过账日的独立筛选，覆盖完全落入和部分覆盖。应计本身无余额结束日和天数，在所选窗口不贡献余额。期初余额从零开始，跨期传递期末余额与复利值。限于给定金额，模型定点计算后的币种两位结果与逐行计算相同。 |
| 前述应计服务 170–204，`savings/portfolio/savings/domain/SavingsAccount.java:306–308,336–337,2692–2698,3680–3682`、`SavingsAccountTransaction.java:111–121,159–195,262–267` | 同一结束日没有有效应计才可创建。已冲销旧行全部保留。金额取绝对值并保留签名方向与期末余额，零额跳过。进度原样写回起始日，批量存储账户及其应计再走会计。 |
| `savings/portfolio/savings/domain/SavingsAccount.java:1687–1732,1749–1760`，`provider/portfolio/savings/domain/SavingsAccountDomainServiceJpa.java:298–317`，`provider/accounting/journalentry/service/JournalEntryWritePlatformServiceImpl.java:448–464`、`AccountingProcessorForSavingsFactory.java:36–48`、`AccrualBasedAccountingProcessorForSavings.java:45–67,171–188`、`AccountingProcessorHelperImpl.java:509–519,602–608,790–801,1014–1028,1128–1141,1380–1408,1553–1561` | 桥交付新 ID 或刚冲销的旧 ID。本作业只产生新 ID。会计对每笔新交易先判断办公室关账，然后按方向查询并保存借方和贷方，最后统一 flush。正数借 E 贷 P，负数借 R 贷 I。应计外键、分录号 S+ID、日期和实体 ID 关联同一笔。即使无新交易仍调用会计并 flush。 |
| `provider/infrastructure/core/config/jpa/JpaTransactionConfig.java:39–61`，`provider/infrastructure/jobs/ScheduledJobRunnerConfig.java:102–112`，前述 tasklet 和应计服务 85–115，`core/infrastructure/jobs/exception/JobExecutionException.java:32–44`、`core/infrastructure/core/exception/MultiException.java:49–84` | 独立 job 的账户和分录加入同一事务。逐户捕获后继续，聚合 checked 异常出 tasklet。依赖 Spring Batch 默认 tasklet 异常回滚规则。外部依赖实现未在包内验证。计算异常和参与事务的持久化异常可有不同 rollback-only 路径，最终均由 step 回滚。 |
| `provider/infrastructure/jobs/service/JobStarter.java:77–78,101–114`、`SchedulerJobListener.java:75–92,104–112,120–129`，`provider/infrastructure/springbatch/NextJobParametersResolver.java:68–72` | 对外失败以 Batch FAILED 及 JobStarter 抛出为观察面。下一轮增加 run.id、重新选候选。服务收集 `e.getCause()` 可能存 null，异常格式化和 Quartz 历史最终写入未作承诺。 |
| `fineract-provider/src/main/resources/db/changelog/tenant/parts/0001_initial_schema.xml:3673–3675,3838–3862,7658–7663`，`provider/accounting/journalentry/service/JournalEntryReadPlatformServiceImpl.java:97–113,259–264,375–391` | 已提交行及外键用于回读。各 GL 的净变动由实际借贷分录合计，模型约定借增为正、贷增为负。派生运行余额由独立的 `provider/accounting/jobs/accountrunningbalanceupdate/AccountRunningBalanceUpdateTasklet.java:35–38` 和 `provider/accounting/journalentry/service/JournalEntryRunningBalanceUpdateServiceImpl.java:70–79,158–184` 更新。 |

## 有界状态和事件

- 账户 A、B 可有两种 ID 顺序。业务日取 D−1、D、D+1，初轮业务日为 D。通常 A、B 均在 D 激活、已存当天有效入金 1000、2000，365 天、36.5% 年利率、最低额零、两位币种。可选既存有效应计、纯冲销、有效与冲销并存、旧行缺分录或前一日已有有效应计。历史 ID 及对应分录引用与新行不同。
- 每轮保留开始的已提交数据，暂存工作数据独立表示进度、储蓄应计及已 flush 分录。分录 save 后先在本户待刷新集合，借方成功而贷方失败时该集合已有借方。新应计 ID 用轮次、账户、结束日和序号代表数据库生成的行身份。不变的本金旧 ID 从会计快照中约去，保留全部可影响本轮增量的应计 ID。账户候选、尝试、错误、局部成功、会计游标和共享事务 rollback-only 各自可观察。
- 主要事件依次为启动并重新读取候选、按投影过滤、加载并拍快照、计算、储蓄 flush、派生 ID 增量、关闭检查与逐笔借贷 save、分录 flush、捕获与继续或结束事务、发布结果。最后从已提交数据回读，进入下一轮或正常自环。
- 混合样本覆盖 B 的 null 透支率、应计金额超出 DECIMAL(19,6)、在 `@Version` 装载后并行事务改变版本、同日关账、缺借方映射、借方保存后缺贷方映射。两种 ID 顺序均进入模型。溢出和版本冲突区分连接能否继续处理后续 flush，但仍尝试后续合格账户。保存失败使用拒绝溢出和报告 stale update 的数据库行为。
- 失败轮后，选定外部条件在第二轮开始前已修复，例如删除最新关账、恢复产品映射、规范化旧透支率、降低超额利率，或不再发生竞争更新。溢出样本使用 20,000,000,000 本金，初轮 36,500,000% 年率，约 20,000,000,000,000 金额，重跑保持本金并改为 0.365% 年率，期望 200,000。其余样本正常 A 计提 1.00、B 计提 2.00。带过去有效行的 A 样本余额延续使 D 新增 3.00。负息样本 B 账面额仍为 2.00，方向为 R 借、I 贷。
- 混合样本执行一轮失败、一次同日修复重跑和一次同日成功重跑。其余样本执行两轮。备用样本覆盖空候选、候选跳过、无余额产零、部分跨度、INVALID compounding、连续两个计提日、手工拆期、已提交旧行的 ID 和孤立旧应计。业务日期推进仅用于说明去重依据和计算窗口的区别。

## 检查

共同要求在失败轮提交后的观察点验证失败状态、后续候选仍被尝试、失败账户读回与开始前一致。在相同业务日修复重跑后，分别验证成功状态、每个预期应计的金额和唯一区标、必要进度、各行的两个关联分录、共享总账净额，并在再次同日运行后验证快照稳定。失败轮观察由输入场景和轮次触发，尝试检查另要求 B 排在 A 前。重跑观察由运行阶段触发，独立于成功标志或实际写入。

选项一在失败轮观察全体已提交数据和共享 GL 净变动为零，在修复轮确认该轮给 A、B 都创建应计。选项二在失败轮期望 A 单独提交与其对应的明细和 GL 净额，在修复轮期望 A 原 ID 不变、只补 B。两个选项使用同一实现模型。正常成功的单独观察用于验证基线。已存在的孤立有效应计仍阻挡本日期新增，旧 ID 也不会由会计桥再次发送。推进业务日的 INVALID posting 路径可重新计算跨过旧日的窗口，其期末日不同，不能据同日检查外推业务日推进后的时间覆盖唯一性。

## 边界

- 包内 JPQL 有未使用的命名参数 `savingsId`。假定部署接受该查询声明并成功读配置，否则路径在循环外阻断。COB 入口 `provider/cob/savings/AddAccrualForSavingsBusinessStep.java:37–47` 和独立作业不同，worker 有独立 chunk 和 skip 机制（`provider/cob/savings/SavingsCOBWorkerConfiguration.java:84–101`、`fineract-cob/src/main/java/org/apache/fineract/cob/writer/AbstractCOBItemWriter.java:90–115,132–135`），本模型不推断 COB 的提交、并发与重跑。
- 模型限定为给定本金、方向、日期和配置。月、季、半年、年复利、任意节假日与币种舍入、其它账务操作引发的冲销或替换、新的全租户查询错误、数据库实际 SQL 执行及 Quartz 异常格式化均未穷尽。非普通储蓄允许透支且缺应收映射的夹具检验服务分支，其配套旧产品状态未通过产品 API 构造。保存后的工作集表示暂写，提交观察从独立的已提交数据读取。未运行应用或数据库。
