# 常设转账指令的有限模型

模型依据 PR-6078-R01 和固定源码 bc81a40d4c5624e63ef78c9e88a6e8052d0385e7。观察任务报告和已提交业务表状态。金额采用千分之一货币单位，实际交易按两位小数的最近值舍入。分区大小取 1、2、3，页和 chunk 共用配置 1、2、3。场景采用独立的小数据集，并发场景最多三个来源。模型保留正常终点自环。

## 源码核对和状态

下列 Java 文件名可在包内 `src/` 唯一定位。配置指令及原转账明细在初态已经持久化。账户表初始含可用资金、费用和冻结等小值，贷款欠款用负余额表示。因此贷记储蓄和贷款还款都增加账面模型值。初态还包含空历史、旧失败记录、上个业务日已运行的记录和本业务日已运行的记录等分开的输入。DB 状态记录余额、版本、上次业务日、两端交易及其执行明细、指令历史。模型中的运行序号是观察标签。

- 任务入口和 worker 见 `ExecuteStandingInstructionsManagerConfig.java:56–72`、`ExecuteStandingInstructionsWorkerConfig.java:68–103`。管理端按符合 SQL 谓词的不同来源账户键排序，每 K 个切一组，只传组内首尾键。无候选时传 `0..0`。worker 按范围用 `(优先级, ID)` 字面游标，每页重查 ACTIVE、生效日、严格排除结束日和相同执行日。读到短页停止再查，读到满页须再尝试读取。见 `StandingInstructionPartitioner.java:55–77`、`StandingInstructionReadPlatformServiceImpl.java:340–384`、`StandingInstructionItemReader.java:63–95`、`StandingInstructionPriority.java:24–30`。同来源两条金额各 1，余额 1 时，ID 2 的紧急级胜过 ID 1 的低优先级，同级时 ID 1 胜。余额 2 时，首条退出候选后尾条也应成功。分区合并和分开各保留不同来源的成功例。
- 准备阶段保留过滤、异常和输出金额三种结果。日、周取模，周需要同星期；月末折日，年周期锚定指定月份，读取时对闰日先折日。见 `StandingInstructionItemProcessor.java:54–110`、`DefaultScheduledDateGenerator.java:349–365`、`StandingInstructionReadPlatformServiceImpl.java:465–486`、`DateUtils.java:528–533`。已存日周期零间隔触发取模异常。非法月份首先在 mapper 抛异常并使整页读失败。当前创建校验见 `StandingInstructionDataValidator.java:156–175`。贷款分期从 `StandingInstructionReadPlatformServiceImpl.java:399–405,573–632` 按业务日、未完成排除行，取最大到期日并求到期余额。周期命中且按应付款时才查询，固定金额和到期触发可独立；到期触发另用租户公历日。无分期与金额为零均有过滤例。
- 写入每次重新根据源储蓄可取余额计算部分金额，在条件认领之前计算。可取额按最低余额、透支和两类冻结计算，固定手续费可减少可转金额。W 为 5、费用 1、应付 5 时写入 4 部分成功，W 为 0 时继续尝试全额而失败。见 `StandingInstructionItemWriter.java:63–113`、`SavingsAccount.java:1120–1129,1253–1305,3254–3280`。条件认领更新 0 行便直接返回，无资金与历史。更新成功后，先调用资金转账，再以原指令 ID 及请求额保存历史，见 `StandingInstructionExecutionServiceImpl.java:39–70`。
- 各分支取款或退款在前、存款或还款在后。储→储排好两行账号锁顺序，锁后取目标实体；储→贷没有双账户悲观锁，先准备贷款实体，然后提款和还款；扣费分支的 DTO 缺少费用 ID，有活动费用时触发空引用；传统存量贷款→储蓄执行退款，存在退款资格差异；贷→贷不支持。见 `AccountTransfersWritePlatformServiceImpl.java:305–489`、`LoanChargeService.java:147–156`、`LoanAccountDomainServiceJpa.java:216–278,475–502`、`SavingsAccountRepositoryWrapper.java:68–82`、`SavingsAccountRepository.java:42–49`。受贷记限制在提款后的存款入口报错，见 `SavingsAccountDomainServiceJpa.java:127–164,194–250`、`SavingsAccount.java:3578–3582`。实际两端交易与独立执行明细关联，原指令的配置明细保持不变。见 `AccountTransferAssembler.java:123–151`。金额精度例采用可经更新保存的 1.001，请求及成功历史为 1.001，实际两端各 1.00，见 `StandingInstructionDataValidator.java:240–243`、`SavingsAccount.java:960–963,1097–1098`、`Money.java:42–52,110–116`。
- 分批检查正向提交、前条暂写后回滚、失败项已暂扣后回滚、准备阶段过滤后同批仍写余项、重放后续尾项、部分金额重算、重放再次异常。失败分类直接使用顶层类型，阈值不看计数。见 `StandingInstructionSkipPolicy.java:54–61`、`ExecuteStandingInstructionsWorkerConfig.java:70–95`。模型将跳过原因与指令身份传递至独立失败历史事务。可写时一条零额 failed，暂不可写时日志后继续。见 `StandingInstructionItemListener.java:64–109`、`StandingInstructionExecutionServiceImpl.java:67–70`。
- 并发场景分别用共享目标储蓄和共享贷款。两成功共享储蓄目标时锁等待先后可交换。贷款的版本读与贷记验证分开，先写成功使另一版本过期，回滚并逐笔重放；第三笔可在重放版本读取后推进版本，触发再次失败。储蓄及贷款版本字段见 `SavingsAccount.java:141–142`、`Loan.java:113–114`。重放前余额和版本重新读取。检查累计余额依据实际交易额，单独覆盖两个实际成功中包含部分成功和请求额舍入。
- 业务日和历史时刻独立。worker 使用 DEFAULT 业务日，历史按 UTC 采样加租户时差保存，包含跨租户午夜的成功及失败记录。见 `StandingInstructionBusinessDateListener.java:44–53`、`DateUtils.java:65–80`、`StandingInstructionHistory.java:63–92`。观察从存储概念直接读回，API 会降精度为日期并将零额映射为空，见 `StandingInstructionHistoryReadServiceImpl.java:169–189,208–216`。
- 致命路径含分区查询、页读取或 mapper、开启 chunk、准备查询、借方阶段之后的数据库异常和提交检查点不可用。结果按进程报告观察，已提交转账和历史在第二次同日运行仍可见，未完成指令可再次尝试。见 `StandingInstructionItemReader.java:69–95`、`StepExecutionRequestHandler.java:46–71`、`JobStarter.java:77–82,101–114`、`ScheduledJobRunnerConfig.java:103–140`、`FineractJobRepository.java:95–130,140–160`。执行失败和元数据最终状态的写入是不同观察点。

## 事件和观察

管理事件根据此运行的已提交候选生成 worker；页事件推进游标及缓存输入。准备事件逐条标记过滤、跳过或到期请求。正常写事件依次算部分金额、认领、加载账户与版本、暂扣、暂贷、构建执行明细和成功历史。worker 保留自己的暂态和锁。其他 worker 只看到已提交余额和版本，或等待锁释放。提交将两端、认领和历史一起并入 DB。可跳过写异常清空整个 chunk 的暂态，再按原输入顺序各开事务；单笔仍失败进入失败历史回调。可写失败历史在父事务结束后提交，另有暂不可写的场景。致命异常使该 worker 失败，管理事件取得终态；部分场景允许下一次同业务日从新游标开始读取。每个检查有独立的可达观察点，在相应终态或提交效果具备时检查。

## 外部前提与缺项

Spring Batch 源码未入包。对声明的 fault-tolerant 配置采用 chunk 回滚与一次逐条扫描的事务契约，保留未到原 writer 的尾项。假定致命错误能到达配置的跳过判定或使命令失败，并且事务管理器将业务写和批检查点一起回滚。包内代码足以支持回调、认领和跳过类型的建模，无法单靠其确认框架在特殊失败组合中的回调次数、结果汇总或从旧检查点重启后的 reader 生命周期。

数据库与 JPA 共同事务、锁正确串行、贷款版本冲突传成可跳过异常按执行前提建模。储蓄锁后第一次加载目标视为读取最新提交。未穷尽外部隔离和异常翻译、提交时才出现的可跳过冲突、跨 chunk 实体缓存/刷新、存量贷款来源的 API 来源证明、GSIM 父聚合冲突、作业间异日重叠、进程崩溃或完全离线时元数据能否持久化。退款使用有合格可退余额与无可退余额的常见分支。省略费用比率、余额随利息重算、会计分录、贷款还款分配细节和实际日历中跨多年月的穷举。规则的并发结论只涵盖所写入的业务交易，不将历史请求额充当入账额。模型是有界审查证据。

## 场景和检查

| 规则面 | 观察点 |
| --- | --- |
| 排序及跨页 | 终态检查唯一夺得有限余额的指令。页长 1 的两笔成功例重查业务日候选。跨来源合并及分开分区均走相同 reader，存量贷款和储蓄同号的支线检查归组。 |
| 准备及实际金额 | 检查时间窗口、周期和分期输入所决定的应付集。贷款周期未命中时同时观察已跳过查询。部分成功分开检查请求额、实际入账、费用与源余额。 |
| 批回滚及逐笔重放 | 批大小 1、2、3 观察同一失败包络。按大小分别检查已试写兄弟项及未到原 writer 的尾项。另有一个 worker 贷记失败 worker 的来源账户，使原定 3 的部分金额重放成 5 的全额。 |
| 失败记录及时间 | 检查准备异常、逐笔失败、失败历史不可写及历史可读时的指令归属。跨午夜例第一笔成功历史是 23:59，失败历史是次日 00:00，后续成功历史是 00:01，交易业务日保持一致。 |
| 并发及历史 | 两运行同日读同一行后作条件认领。共享储蓄检查等待和累计值，贷款检查共同目标之前版本单次过期及重放后再次过期。版本冲突例单独计数每次逐笔进入，按实际入账求和。 |
| 致命故障及后续运行 | 页、分区、事务创建、准备查询、写入和检查点的输入故障，检查进程报告与已提交效应。修复资源后同日使用新 reader，已执行行退出、未执行行继续。 |
| 两端交易及唯一历史 | 从独立的已提交交易序列核对账户余额、原指令归属、执行明细号、业务日和历史数。期初旧历史属于初始快照，其对应既有余额已经体现在期初状态。 |

并发分支按最小见证区分。两个储蓄来源的锁竞争可有任一先后。部分金额先读的来源可因另一事务更新而触发版本冲突。储蓄目标只在首次实体加载的锁路径断言其可见最新状态。具有三个来源的贷款例允许任意初始读写先后，至少包含一次进入逐笔后其他来源再提交的顺序。同日重叠例把另一次运行中同一来源范围投影为第二个 worker，保留共享认领和两次页读取，两个运行序号在此例共用观测标签。

## TLC 调试

包内 `./tlc` 使用 TLC 2026.12.06.053005。复制模型和 cfg 到包内临时目录，在临时 cfg 追加 `checks.json` 中的检查项。最终类型及 23 条业务不变式同轮完整检查，得到 93 个初态，生成 32,679 个状态，其中 15,322 个不同状态，搜索深度 112，队列耗尽。逐个把可达性断言追加到类型 cfg，预期 TLC 以该断言的首个反例证明观察点可达。观察点、检查名称和规则对应见 `checks.json`。

23 个观察点均有首个反例。下表记录反例对应的初始场景和状态编号，编号包含初态。

| 业务检查 | 场景 | 状态编号 |
| --- | --- | ---: |
| `PriorityOrder` | `Priority` | 30 |
| `TieOrder` | `Tie` | 30 |
| `PageCoverage` | `Page` | 28 |
| `CalendarEligibility` | `Empty` | 4 |
| `DuesAmounts` | `DuesPeriodOff` | 10 |
| `PartialEffects` | `Overdraft` | 16 |
| `DispatchEffects` | `Currency` | 16 |
| `ReplayEffects` | `Mixed` | 42 |
| `RepriceOnReplay` | `Reprice` | 39 |
| `PrepareSkip` | `Prep` | 19 |
| `ContinueAfterManySkips` | `Long` | 76 |
| `HistoryDownContinues` | `HistoryDown` | 66 |
| `TenantHistoryTime` | `Clock` | 44 |
| `SavingsSharedCredits` | `Concurrent` | 23 |
| `WaitForSavingsLock` | `Concurrent` | 13 |
| `ConflictGetsOneReplay` | `Optimistic` | 34 |
| `SecondConflictSkip` | `OptimisticAgain` | 46 |
| `ClaimOnce` | `ClaimOverlap` | 25 |
| `PriorDateEligibility` | `SameDate` | 4 |
| `FatalReadKeepsCommitted` | `BadMapping` | 16 |
| `FatalResourceKeepsCommitted` | `StartDown` | 2 |
| `RecoveryResumes` | `StartDown` | 18 |
| `CommittedBothSides` | `Overdraft` | 13 |
