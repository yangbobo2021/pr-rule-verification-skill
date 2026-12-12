# PR-6078-R01 常设转账指令有界实现模型

模型从 `EXECUTE_STANDING_INSTRUCTIONS` 计划任务执行开始，到分区的提交、回滚、历史读回和任务状态结束。固定资料为本包 `rule.json`、`revision.txt` 和 `src/`。下文均为包内路径，路径中的 `A` 表示 `src/fineract-account-transfer/src/main/java/org/apache/fineract/portfolio/account`，`P` 表示 `src/fineract-provider/src/main/java/org/apache/fineract/portfolio`，`S` 表示 `src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings`，`C` 表示 `src/fineract-core/src/main/java/org/apache/fineract`。

## 实现链路

| 环节 | 源码与模型对应 |
|---|---|
| 入口及分区 | `A/jobs/executestandinginstructions/ExecuteStandingInstructionsManagerConfig.java:61–72` 启动作业并委派分区。 `StandingInstructionPartitioner.java:55–76` 从配置取分区大小并传递源账户键范围。 `P/account/service/StandingInstructionReadPlatformServiceImpl.java:334–384` 按去重来源键切分范围，对活动且日期有效、当天未执行的指令按优先级、ID 升序做键集分页。 `C/portfolio/account/domain/StandingInstructionPriority.java:24–30` 给出紧急到低的枚举值。 |
| 读取与准备 | `A/jobs/executestandinginstructions/StandingInstructionItemReader.java:55–95` 缓存页、以页尾移动游标、包装读取异常。 `P/account/jobs/executestandinginstructions/ExecuteStandingInstructionsWorkerConfig.java:68–103` 使用相同配置值作页与批大小，写步骤在线程内顺序运行。 `A/jobs/executestandinginstructions/StandingInstructionBusinessDateListener.java:44–53` 让 worker 用业务日期。 `StandingInstructionItemProcessor.java:54–78,87–110` 求循环或到期款金额并过滤无款项项，到期款来自 `P/account/service/StandingInstructionReadPlatformServiceImpl.java:399–404,599–632`。 |
| 写入及余额 | `P/account/jobs/executestandinginstructions/StandingInstructionItemWriter.java:62–113` 在执行前按含费用的可提金额决定部分转账；零可提情形走原金额校验。 `A/service/StandingInstructionExecutionServiceImpl.java:39–70` 在批事务中条件更新最后执行日，随后转账及成功历史落盘。 `P/account/service/AccountTransfersWritePlatformServiceImpl.java:298–433,435–489` 给出储蓄到贷款、储蓄到储蓄、贷款到储蓄三条过账路径。 `P/account/service/StandingInstructionWritePlatformServiceImpl.java:63–87` 有三种组装分支，创建约束在 `A/data/StandingInstructionDataValidator.java:177–210`。 `P/savings/service/SavingsAccountDomainServiceJpa.java:102–171,194–251,280–282` 写提款和存款交易，按持有的交易集合重算储蓄余额并持久化储蓄账户。 |
| 串行与冲突 | 储蓄到储蓄的账户行锁来自 `P/account/service/AccountTransfersWritePlatformServiceImpl.java:378–399`、`P/savings/domain/SavingsAccountAssembler.java:342–356,389–396`、`S/domain/SavingsAccountRepositoryWrapper.java:55–59,68–88` 和 `S/domain/SavingsAccountRepository.java:42–49`。 `S/domain/SavingsAccount.java:141–142,306–310,715–719,785–791,962–970,3277–3279,3356–3363` 分别定义版本、延迟加载交易集合、全量余额重算、存款追加与可提金额。 `S/domain/SavingsAccountSummary.java:93–112` 从读取的交易计算汇总。贷款还款从账户实体计算并写贷款交易及贷款实体，见 `P/loanaccount/service/LoanAccountDomainServiceJpa.java:216–278` 和 `src/fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/domain/Loan.java:113,309–313`。这些版本校验与储蓄账户行锁是独立机制。 |
| 失败与历史 | `P/account/jobs/executestandinginstructions/ExecuteStandingInstructionsWorkerConfig.java:74–95` 由 Spring Batch 实施批回滚及逐项重放。 `A/jobs/executestandinginstructions/StandingInstructionSkipPolicy.java:52–62` 接受逐指令异常，无累计数额上限，拒绝页读取、列举的资源/连接异常和非 Exception。 `StandingInstructionItemListener.java:64–109` 从实际被跳过的输入取得 ID 和原因，事务完成后记录，历史写入异常仅日志。 `A/service/StandingInstructionExecutionServiceImpl.java:67–70` 使用独立事务。 `A/domain/StandingInstructionHistory.java:44–92` 写实际金额、状态、错误和租户时间。 `C/infrastructure/core/service/DateUtils.java:65–80` 从当前租户取时区。 |
| 历史读回 | `A/api/StandingInstructionHistoryApiResource.java:46–97` 调用查询。 `A/service/StandingInstructionHistoryReadServiceImpl.java:159–160,167–190,208–216` 连接归属 ID，映射状态和原因，公开查询读取日期并把零转为空值。 `C/infrastructure/core/service/JdbcSupport.java:50–56,115–125` 确认转换。规则的零额和当地时间检查针对持久化记录；公开返回另外检查日期和值的映射。 |

## 初态、事件与边界

初态由已存在且账户类型和金额有效的已登记指令构成。储蓄余额有既有存款，独立于本次输出。当前业务日、租户本地时间与服务器时间用不同符号表示，目标账户有既有入账。按场景固定少量指令，排列不同优先级和同优先级 ID，至少一个处理器筛掉的候选项，也包含已于当天执行和已到有效期上限而排除的指令。历史序列只计本次运行的新行，认领集合保留同日先前执行的标记。准备失败来自非资源型到期金额查询异常。写入失败采用提款后贷方验证失败，另有实际余额不足。故障参数把页错误、事务开始失败、写入时资源不可用及单条历史写入不可用分开。分区大小取 1、2，页/批大小覆盖 1、2、3，每个实例最多两个并行分区和六条指令。

计划启动时确定来源账户桶；分区开始用当前有效且未执行的行按优先级和 ID 取一页，建立普通读快照并缓存页尾。准备环节筛掉无有效款额的指令，对单项异常保留待写失败历史。写环节按缓存顺序执行，先取允许部分付款的储蓄源余额，再条件认领。通过校验的每项先写借方，接着写贷方和转账历史；批事务发布认领、借贷和历史。失败清除暂存结果，重放缓存的可写指令，按单项事务重新认领。针对可跳过的准备和重放异常，独立历史事务按指令 ID 持久化失败详情，或在历史库不可写时放弃，之后继续。页故障或资源故障结束该分区，已提交事务继续可见，管理步骤在有失败分区时报告失败。正常及失败终点均自环。

| 场景 | 初态和触发条件 |
|---|---|
| 余额争用 | 单一来源有 7。紧急指令 2、3 各请求 4，指令 3 允许部分。低优先指令 1 请求 1，另有不在周期的 4、当天已执行的 5、有效期上端等于当天的 6。 |
| 批回滚 | 单一来源有 5，指令 1 成功借贷 2，指令 2 的贷方校验失败，指令 3 请求 4 且允许部分。页/批为 2 或 3 时，故障前的第 1 项已有借、贷、认领和历史暂存。 |
| 准备失败 | 同一来源的 1 至 4 查询到期款时发生可跳过异常，5 被筛掉，6 正常。可另令指令 4 的独立历史写入失败。 |
| 步骤故障 | 批大小为 2，第 1、2 项完成并提交。之后读取候选页失败、无法开始下一事务，或第 3 项已暂存而第 4 项写入期间资源故障。 |
| 并发来源 | 两个来源的分区可并发运行，也可用大小 2 合在一个分区。针对储蓄共享目标，覆盖普通成功与部分成功。针对贷款共享目标，三个请求允许在前两次已提交更新之间再次冲突。 |
| 空作业 | 无候选指令，经过空分区正常结束。 |

并发模型把账户行版本、已提交交易总额、账户摘要、批内临时变动和读取时点分开。储蓄到储蓄获取来源和目标账户行锁后读取当前目标行版本，随后账户交易集合仍通过普通读加载；前面的候选页 JDBC 查询可先建立可重复读快照。普通读在读已提交分支中可见最新已提交的交易，在 MySQL 型可重复读分支中可沿用快照；锁定当前行版本可以通过验证，账户汇总仍可能遗漏另一事务在快照之后已提交的交易。贷款目标无同一对储蓄账户锁，加载贷款快照及版本后，flush 时版本落后可发生乐观冲突；重放重新加载。对于逐笔重放，新的读快照从部分付款预读或实际转账加载开始，锁可用时仍可能在重放期间遭遇另一次版本冲突。贷款来源到储蓄目标的执行路径不预锁储蓄目标，使用保存时的版本比较。创建校验允许转账类型 3 进入此组装分支，其执行使用可退款贷款的退款路径，见 `P/account/domain/AccountTransferDetailAssembler.java:90–98,149–168` 和 `P/loanaccount/service/LoanAccountDomainServiceJpa.java:474–505`。连接隔离由部署决定，见 `C/infrastructure/core/service/database/DataSourcePerTenantServiceFactory.java:81–114`、`C/infrastructure/core/persistence/ExtendedJpaTransactionManager.java:58–76`。事务中 lazy 集合确为普通读、JDBC 和 JPA 使用同一快照、锁定查询可返回当前行版本，均是需要环境验证的建模前提。

## 规则与检查

| 检查 | 独立期望及触发 |
|---|---|
| PriorityOrder | 从原始优先级及 ID 计算各来源的前缀，检查实际写入尝试顺序和余额争用结果；用紧急 ID 大于低优先和同级余额竞争触发。 |
| PageCoverage | 从初始候选集合计算无异常终点的全部读取集合，跨页且提交删除候选后触发。 |
| ChunkReplay | 批写出现可跳过错误且已有临时成功，触发后检查没有双扣、没有遗留临时认领或重复成功历史，重放仍有可独立成功的项。 |
| PrepareFailure / ReplayFailure / HistoryUnavailable | 分别从准备异常、重放异常和历史写失败事件触发，检查不移动资金、保留资格和实际归属、零额及原因。 |
| TenantTimestamp / HistoryReadback | 由写入成功与失败记录触发，检查持久化租户钟与其公开读出的本地日，验证零额在数据库与 API 两端的表达。 |
| ContinueAfterSkips | 第一条有效准备故障触发，检查其余三条失败和随后可成功的候选仍被处理，且管理状态成功。 |
| SharedCreditRC / SharedCreditRR / SharedCreditOptimistic / SharedCreditMixed | 各路径由两个分区的事务重叠且各自有转账提交触发，目标摘要相对初态须等于实际成功及部分成功交易之和。 |
| ConflictReplay / ConflictLockReplay / ConflictSkip | 版本冲突和账户锁争用分别触发逐笔重放，重放冲突触发单笔失败历史与资格检查。锁被占用时既能等待，也能以跳过策略接受的锁异常结束。 |
| FatalRead / FatalInfrastructure / FatalConnection | 分页、写入资源或事务开始故障触发，检查失败状态、先前提交的历史余额和未完成资格。 |

## 缺项与外部前提

Spring Batch 和 JPA 的依赖实现不在包内，批回滚、缓存及重放按调用和配置合同表述；独立历史在事务完成后运行。没有模拟具体日历、利息、费用、最低余额、冻结、转账外部事件、会计凭证、贷款摊销分配与 GSIM 父账户；账户样例无相应附加效应。余额取整数，转账一元组代表关联的账务行；不同来源不会同时作为另一分区的目标，样例的两个来源具有不同数值键。仅模拟单次作业，从认领与候选条件检查后续资格，不展开第二次重启、计划运行竞争、任务队列异常或分区器数据库异常。锁和版本冲突以及连接异常按跳过策略收到的异常类型分类；异常包装、部署隔离与持久化框架的锁加载需要运行环境核实。

## 有界搜索结果

包内 TLC 版本为 `2026.12.06.053005`（`ee917f6`）。在包内临时目录复制模型及配置，使用包装器运行 `../tlc -metadir states Model.tla`。逐次在临时配置中追加一个 `INVARIANT` 检查触发与规则，交付配置保留三行。类型搜索从 37 个初态出发，生成 7,113 个状态，去重后 4,304 个，队列清空，深度 44。19 个业务触发均有见证，17 个业务不变式跑完全图，两个共享储蓄目标的可重复读检查找到反例。

储蓄来源的反例从目标余额 5 开始，第一笔成功入账 3，第二笔部分成功入账 2，最终摘要为 7。混合来源反例也是从余额 5 开始，两笔实际入账 4 和 3，最终摘要为 8。两条轨迹都保留各自的入账行和成功历史，缺失的是并发汇总中的较早存款。此结果取决于上述行锁和交易集合读取前提，属于模型证据。
