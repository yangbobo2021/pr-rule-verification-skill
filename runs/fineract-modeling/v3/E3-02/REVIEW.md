# PR-6078-R01 独立复核

**结论为 qualified。** 固定版本 `bc81a40d4c5624e63ef78c9e88a6e8052d0385e7` 的源码支持同源排序、键集续页、有条件认领和租户时间。回放、共享账户和基础设施故障的通过结果依赖批框架、数据库及异常传播语义，只能用于所建模的场景。

复核了冻结输入哈希和 57 份原始 TLC 日志。24 个不同的业务不变式及 `TypeOK` 均完成搜索，生成 120,687 个状态，其中 54,588 个不同状态，队列清空，深度 155。32 个反向探针的轨迹均命中各自定义的触发。证据没有业务不变式反例。各轨迹只证明模型中的触发存在。

## 逐项判定

源码引用均可在包内 `src/` 按唯一文件名定位。模型引用均为 `model/Model.tla`。

| 不变式 | 判定及依据 |
| --- | --- |
| `PriorityBySource` | supported。 `StandingInstructionReadPlatformServiceImpl.java` 的 `retrieveDuePartitions`（349–359 行）按不同来源账户划范围，`retrieveDuePage`（374–384 行）按优先级及 ID 升序。 `StandingInstructionItemWriter.java` 的 `write`（63–86 行）顺序遍历。模型 614–620 行含独立的固定预计顺序，探针只选一个已结束排序样本。 |
| `PriorityTieDecidesFunding` | conditional。SQL 的同优先级 ID 顺序有直接依据，模型 623–631 行用余额十、两笔七单测谁实际得款。逐笔阶段的顺序和同批先前影响的回滚取决于 `ExecuteStandingInstructionsWorkerConfig.java` 的 `executeStandingInstructionsWorkerStep`（68–95 行）所调用的框架实现。 |
| `CoverageAfterShrink` | supported。 `StandingInstructionItemReader.java` 的 `read` 和 `fetchNextPage`（69–95 行）以页末排序元组继续，`retrieveDuePage`（374–384 行）用严格大于谓词。 `ShrinkPageNotObserved` 轨迹的 batch 3 在既有成功后实际再取页，模型 635–639 行用预列 ID 检查。 |
| `OrderFunds` | conditional。 `StandingInstructionItemWriter.java` 的 `write`、`coverableAmount`（63–102 行）支持样本中的全额及部分额，`SavingsAccountDomainServiceJpa.java` 的 `handleWithdrawal`（127–161 行）以账户状态判余额。模型 642–654 行的预期金额独立于写入动作，含逐笔重放条件，适用于样本的普通账户和固定费。 |
| `CandidateFilters` | supported。 `StandingInstructionReadPlatformServiceImpl.java` 的 `dueInstructionPredicate`（342–345 行）要求 ACTIVE、下界包含、上界排除及当日未认领。 `StandingInstructionItemProcessor.java` 的 `process`（54–78 行）过滤非本周期和无正额项目。模型 657–665 行核对实际看到的 ID、未新增交易和旧历史。 |
| `RollbackDiscardsSiblingWrites` | conditional。 `AccountTransfersWritePlatformServiceImpl.java` 的 `transferFunds`（297–299、422–432 行）先扣后存且参加外层事务，目标拒存来自 `SavingsAccountDomainServiceJpa.java` 的 `handleDeposit`（194–209 行）及 `FixedDepositAccount.java` 的 `allowDeposit`（845–846 行）。轨迹出现同批旧项暂存及后一项已到扣款后失败。模型 369–387、667–670 行直接清空事务暂存，并用提交账本读可见性，无法独立证明框架回滚。 |
| `ReplayKeepsSuccessfulSiblings` | conditional。worker 的 `executeStandingInstructionsWorkerStep`（78–95 行）启用容错、同线程且未配置重试，`StandingInstructionExecutionServiceImpl.java` 的 `execute`（49–64 行）每次成功都写历史。模型 674–683 行要求回放中的固定成功额和部分额，但逐笔事务及重用准备结果是模型前提。 |
| `CommittedTransferEffects` | conditional。 `transferFunds`（329–377、408–433 行）显式持久化两端交易关系，`execute`（49–64 行）在同一事务保存成功历史及认领。模型 460–477 行同时更新余额、账本和历史，687–705 行可发现模型状态不一致。贷款累计入账只是抽象，生产的还款分配、冲销和储蓄账户利息另有路径。 |
| `PreparationFailure` | conditional。明确由 `process`（63–72 行）的贷款应付查询触发，`StandingInstructionItemListener.java` 的 `onSkipInProcess`、`recordSkip`（64–89 行）使用原 ID，`StandingInstructionHistory.java` 的 `failed`（82–92 行）写零额及截断原因。前提是查询异常可跳过且框架能继续或隔离已失效事务。模型 707 行只探测排序样本结束。 |
| `ReplayWriteFailure` | conditional。拒存与扣款不足都有生产抛出点，见 `handleDeposit`（194–209 行）和 `SavingsAccount.java` 的 `validateAccountBalanceConstraints`（1253–1305 行）。 `StandingInstructionItemListener.java` 的 `onSkipInWrite`（69–76 行）按原指令归档。模型 715–726 行的正断言检查两类失败、零额历史及未认领，探针只要求场景结束。 |
| `FailureRecordingIsolated` | supported。 `StandingInstructionItemListener.java` 的 `recordFailure`（92–98 行）捕获失败记录调用抛出的运行时异常，`StandingInstructionExecutionServiceImpl.java` 的 `recordFailure`（67–71 行）用新事务。 `HistoryUnavailableNotObserved` 的轨迹实际丢失一条历史后仍有后续付款和失败历史。 |
| `TenantExecutionTime` | supported。 `StandingInstructionHistory.java` 的构造器及工厂（63–85 行）均调用租户时钟，`DateUtils.java` 的 `getLocalDateTimeOfTenant`（65–80 行）用租户区时。检查观察的是持久化列。 `StandingInstructionHistoryReadServiceImpl.java` 的 `mapRow`（208–216 行）把时间转为日期且把金额零转为空。 |
| `ContinuesAfterManyFailures` | conditional。 `StandingInstructionSkipPolicy.java` 的 `shouldSkip`（54–61 行）确实不使用跳过次数。轨迹记录 12 条逐笔失败且第 13 条付款，模型 746–751 行检查结果。框架确实采用该策略与回放语义仍是前提。 |
| `SharedDestinationEffects` | conditional。储蓄路径的 `transferFunds`（378–433 行）和 `SavingsAccountRepository.java` 的 `findAllLockedOrderedById`（46–49 行）支持同目标串行化。贷款路径普通加载，`Loan.java` 有版本字段（112–116 行），`LoanAccountDomainServiceJpa.java` 的 `makeRepayment`（270–278 行）持久化还款及贷款。储蓄普通探针未要求等待，RR 序列化探针和贷款探针分别命中冲突及重叠读取。三者仅覆盖单笔并发批、预设的版本更新和 JDBC/JPA 快照行为。共享储蓄样本只有全额，部分额只出现在共享贷款样本。 |
| `ConflictGetsOneReplay` | conditional。worker 配置（78–86 行）有明确逐笔回放意图。首个 `FirstConflictNotObserved` 轨迹是 RR-MVCC 下重复认领冲突，`RepeatConflictNotObserved` 才另外给出同目标贷款版本冲突并进入逐笔。模型 776–781 行只在运行完成时计数，未证明实际框架的处理政策。 |
| `ReplayConflictIsIsolated` | conditional。贷款轨迹中第二工作者两次读到后来失效的目标版本，其余两笔提交。版本字段与普通加载、显式 flush 支持这一竞争路径。生产须把重放冲突暴露为 `shouldSkip`（54–61 行）接受的异常，且 `recordFailure` 的独立事务可用。 |
| `ConflictReplayKeepsWrites` | conditional。 `FreshReplayNotObserved` 的轨迹命中储蓄 RR 锁读冲突及逐笔阶段成功写入。模型 790–796 行要求该暂存项随后提交，能够区分暂存与最终结果，但重放的新事务和版本刷新由模型 345–358 行直接设定。 |
| `ChainBalances` | conditional。 `StandingInstructionItemWriter.java` 的 `write`（69–80 行）先读部分额来源，`transferFunds`（380–405 行）随后锁账户并沿用传入实体。已有实体是否刷新取决于持久化提供者；模型 416–423 行固定了读法。 `ChainNotObserved` 仅要求结束，首轨迹未证明交叠。 |
| `DuesPreparation` | conditional。 `StandingInstructionItemProcessor.java` 的 `process`（54–78 行）和 `StandingInstructionReadPlatformServiceImpl.java` 的 `retriveLoanDuesData`、`mapRow`（399–404、599–632 行）支持业务日聚合及空集过滤。模型 808–821 行给出单笔、三笔和整批的不同预期；贷款先冲抵样本的到期本金且未来一期仍开放是产品前提，保存的首轨迹仅覆盖单笔批。 |
| `DuesUseBusinessAndTenantDates` | supported。 `StandingInstructionItemProcessor.java` 的 `process`、`isDueForTransfer`（54–78、108–110 行）分别比较业务日期与租户日，普通固定周期的应付金额路径不执行租户日判断。样本一笔业务日到期款符合条件，任意计划的最晚到期日不可统一等同业务日。 |
| `PercentFeeLeavesRoom` | supported。 `StandingInstructionItemWriter.java` 的 `coverableAmount`（96–102 行）按可支取额计预留费，`SavingsAccountCharge.java` 的 `calculateWithdralFeeAmount`（809–816 行）支持百分比。模型期望余额 16、25% 费用、转出 12 后实际费用 3。 `SavingsAccount.java` 的 `payWithdrawalFee`（1132–1163 行）还有支付类型和免费次数分支，范围限于普通百分比费用。 |
| `ClaimsAreExclusive` | conditional。 `StandingInstructionExecutionServiceImpl.java` 的 `execute`（39–64 行）对同日条件更新，零行即返回。 `retrieveDuePartitions`（349–359 行）在一次运行不会重叠分片，`JobRegisterServiceImpl.java` 的 `createJobDetail`（381–400 行）也设置同一 Quartz 任务不并发。双读取探针需要额外的重叠运行或投递前提。 |
| `EmptyInputCompletes` | supported。 `StandingInstructionPartitioner.java` 的 `partition`（53–68 行）生成空范围，`AccountTransfersDetailDataValidator.java` 的 `validate`（57–74 行）要求来源 ID 大于零，`StandingInstructionItemReader.java` 的 `fetchNextPage`（82–90 行）在空页结束。模型核对初始库状态完全未改。 |
| `FatalOutcome` | conditional。管理查询直接让异常外抛（`retrieveDuePartitions` 349–359 行），读页异常由 `read`（69–79 行）包装，`shouldSkip`（54–61 行）拒绝该包装及四类顶层资源异常。 `ExtendedJpaTransactionManager.java` 的 `doCommit`（92–114 行）区分得到确认的回滚和其余异常。七条轨迹均命中相应阶段，模型 277–296、515–518 行直接指定分区及任务失败且保持已提交状态。建事务与页面故障在相同模型点注入，无法据此证明框架有七种独立响应，或已提交但确认丢失时的状态。 |

## 初态与外推限制

- `StandingInstructionWritePlatformServiceImpl.java` 的 `create`（59–89 行）支持样本使用的两类储蓄来源指令。模型 79–164 行的当日历史及旧历史可由独立较早成功产生，但作为抽象期初状态装载，旧交易明细及前史未执行。固定目标拒存样本的生产创建路径可到达，`AccountTransferDetailAssembler.java` 的 `assembleSavingsToSavingsTransfer`（64–73、101–121 行）只组装账户。贷款来源执行分支存在，标准创建要求储蓄目标有固定金额，但会读取不存在的来源储蓄币种（`StandingInstructionDataValidator.java` 180–189 行，`StandingInstructionAssembler.java` 59–66、89–92 行，`AccountTransferDetails.java` 98–101 行）。不从这一入口推断历史库里一定没有贷款来源记录。
- 模型 51–69、401–457 行只让共享竞争使用批大小 1，并一次取得整对锁。生产的 `lockInIdOrder`（`SavingsAccountRepositoryWrapper.java` 68–73 行）只给单次转账排序。批大小为 2 时，分区一先做 A→D，分区二先做 B→C，各持有首笔的锁，再分别做 A→B 和 B→A，两个事务会互等。模型没有覆盖这种可行的死锁与后续逐笔结果。也没有覆盖更改账户产品条件、第三方写入或不同分区在一个分区故障时继续提交的组合。
- `StandingInstructionSkipPolicy.java` 的 `isInfrastructureFailure`（59–61 行）只检查异常外层类型。模型未校验数据库驱动与 EclipseLink 在查询、写入和提交时的包装，未覆盖数据库已经提交但确认丢失。 `ExtendedJpaTransactionManager.java` 的 `doBegin`（60–79 行）使用连接池默认隔离，生产隔离与 ORM 的实际读版本必须给定。即使资金可回滚，失败历史仍要求监听器实际获回调且新事务能提交。
- `TypeOK` 限于三名工作者、13 条指令、六个抽象账户、0–100 的金额及简化日期，类型通过没有覆盖真实货币精度、日历或贷款分配状态。模型 223–230 行把仍有未完结到期项折为正本金余额，并以业务日替代聚合的最晚到期日，只适用于固定样本。模型 515–525 行还直接实作了终止汇总及终态自环，未建立调度系统或一般故障条件下的进度保证。
