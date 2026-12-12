# PR-6078-R01 独立源码复核

**结论：qualified。** 固定修订 `bc81a40d4c5624e63ef78c9e88a6e8052d0385e7` 支持排序、键集翻页以及单项失败的应用层路径。批回滚和逐项重放依赖 Spring Batch 的事务、缓存和异常分类。两条 TLC 并发反例对应具体储蓄摘要重算路径，但需要验证生产环境中的隔离级别、JDBC/JPA 快照和锁查询的实体版本，现有证据只能支持条件性结论。

核对了模型文件的 SHA-256 与原始结果清单。TLC 2026.12.06.053005 的 `TypeOK` 从 37 个初态完成搜索，共生成 7,113 个状态，其中 4,304 个不同，深度 44，队列为零。19 个探针各有原始触发轨迹。17 项完成有界搜索，两条并发检查找到违反不变式的轨迹并提前停止。证据来自包内模型运行。下文 Java 文件名在 `src/` 内唯一，行号均指该包快照。

| 检查 | 结论与源码依据 |
|---|---|
| PriorityOrder | **supported**。 `StandingInstructionReadPlatformServiceImpl.java:340–359,363–384` 按去重来源键确定分区及范围，以优先级和 ID 升序读出。 `StandingInstructionPriority.java:24–30` 定义紧急为 1、低为 4。 `StandingInstructionItemWriter.java:63–80,96–102` 在同一线程依序计算可付金额并执行。探针有紧急项与低优先项争用，并验证同级余额分配。模型的顺序断言只检查初次写入；重放顺序取决于缓存和框架。 |
| PageCoverage | **supported**。 `StandingInstructionItemReader.java:70–95` 以页尾键前移。 `StandingInstructionReadPlatformServiceImpl.java:342–345,363–384` 用严格大于游标的键集条件及当天未执行过滤。探针首批成功后还有页，失败与筛出的行位于随后仍向前推进的扫描中。模型以集合比较读取和尝试覆盖，无法判断重复读。 |
| ChunkReplay | **conditional**。 `ExecuteStandingInstructionsWorkerConfig.java:68–103` 绑定同一事务管理器、容错、skip policy 和监听器，无 item 执行器。 `StandingInstructionExecutionServiceImpl.java:39–64` 同事务认领、转账和刷新成功历史。 `AccountTransfersWritePlatformServiceImpl.java:298–304,422–433` 先提款后存款，`SavingsAccountDomainServiceJpa.java:194–209` 提供实际贷方拒绝点。36 状态见证有先暂存成功再回滚，重放提交两项，其中一项部分成功。批回滚和逐项扫描的精确时序仍是框架合同。 |
| PrepareFailure | **conditional**。 `StandingInstructionItemProcessor.java:54–78` 在写入前查贷款到期额和判断是否应扣款。 `StandingInstructionReadPlatformServiceImpl.java:400–404,570–591` 的查询对空集合仍做聚合，因此探针的四条准备异常需由实际可跳过故障触发。 `StandingInstructionItemListener.java:65–109` 使用原输入 ID 并描述异常。 `StandingInstructionExecutionServiceImpl.java:67–70` 独立事务写失败历史。源规则成立还取决于该异常经框架实际回调并允许步骤继续。 |
| ReplayFailure | **conditional**。 `StandingInstructionExecutionServiceImpl.java:50–70` 的认领和转账与失败历史分属相应事务； `StandingInstructionItemListener.java:70–98` 从重放项取 ID，并在事务结束后保存。 `StandingInstructionHistory.java:63–92` 保存零额、失败原因。探针的贷方拒绝路径可行，但原始重放失败见证使用大小 1，其单项批回滚可达并未单独确认多项批回滚后失败监听器的调用次数。 |
| HistoryUnavailable | **supported**。 `StandingInstructionItemListener.java:74–98` 捕获记录失败历史的运行时异常并继续。 `StandingInstructionExecutionServiceImpl.java:67–70` 的独立事务使单条历史故障与先前回滚分离。探针注入单条历史不可写且后续仍可工作，只覆盖从该次错误恢复。 |
| TenantTimestamp | **supported**，支持来自源码。 `StandingInstructionHistory.java:63–85` 的三个状态共享构造函数，调用 `DateUtils.java:65–80` 的租户 `ZoneId`。 `Model.tla:63–64,387–391` 直接赋同一租户钟常量并比较它；未建模取错时钟，也未独立触发部分成功、午夜切换或数据库往返。 |
| HistoryReadback | **supported**，支持来自源码映射。 `StandingInstructionHistoryReadServiceImpl.java:167–190,208–216,275–276` 按历史外键联接，投影指令 ID、日期、状态、原因。 `JdbcSupport.java:50–56,115–125` 取日期并将持久化零改映射成空值。 `Model.tla:392–401` 直接返回部分被比较的同一行字段，探针与时钟检查共用成功加失败见证。 |
| ContinueAfterSkips | **supported**。 `StandingInstructionSkipPolicy.java:52–62` 对可跳过异常没有数量上限，`StandingInstructionItemListener.java:92–98` 对单条历史失败继续。见证四个准备错误后仍成功，源码支持无上限的应用层策略；模型没有累计大量写入重放或重复观察批框架内部计数。 |
| SharedCreditRC | **conditional**。 `AccountTransfersWritePlatformServiceImpl.java:378–399,422–433` 先锁两账户再转账。 `SavingsAccountRepository.java:42–49` 使用悲观写锁。 `SavingsAccountDomainServiceJpa.java:214–247` 从实体持有的交易计算并刷新。模型覆盖完整和部分金额，前提是获取锁后集合读能看到先提交的记录，且目标实体未缓存旧集合。 |
| SharedCreditRR | **conditional**，原始反例第 10 态在首笔提交前读取第二个 worker 的候选页，第二个 worker 第 16 态获新版 1、交易基数仍为 5；实际入账 3 和部分 2，最终摘要 7，应为 10。 `SavingsAccountRepositoryWrapper.java:54–88` 执行悲观锁及惰性集合装载； `SavingsAccount.java:141–142,308–310,715–719,962–970,3356–3363` 将行版本与交易集合分开，`SavingsAccountSummary.java:93–112` 从集合全量重算。生产 SQL 必须同时满足锁读返回新版、集合按较旧快照读取和两笔均提交，才复现该轨迹。 |
| SharedCreditOptimistic | **conditional**。 `AccountTransfersWritePlatformServiceImpl.java:305–329,362–376` 加载贷款并还款，`LoanAccountDomainServiceJpa.java:216–278` 写还款和刷新贷款，`Loan.java:113–114,307–313` 有版本和交易/计划集合。模型把贷款增额抽象为同一总额，未独立观测贷款还款的本金、费用、结清或过付，也未展开应还金额随提交变化。 |
| SharedCreditMixed | **conditional**，原始反例的贷款来源先入账 4，储蓄来源随后锁到新版 1，使用旧基数 5 入账 3，最终摘要 8，应为 12。 `StandingInstructionDataValidator.java:129–130,180–210` 与 `StandingInstructionWritePlatformServiceImpl.java:75–88` 支持贷款来源登记分支。 `AccountTransfersWritePlatformServiceImpl.java:435–477` 为该分支装载目标、退款及存款； `LoanAccountDomainServiceJpa.java:475–505` 需要可退款贷款及相应交易条件。具体轨迹可选择两个不同来源键和符合条件的退款账户，但储蓄来源仍需与上一条相同的快照和版本前提。 |
| ConflictReplay | **conditional**。 `LoanAccountDomainServiceJpa.java:270–278` 的实体刷新与 `Loan.java:113–114` 提供实际版本冲突点。原始见证显示第 3 条初次冲突后重放提交。 `StandingInstructionSkipPolicy.java:55–61` 允许具体类型通过时走框架重放； `Model.tla:156–186,424–425` 仅检查是否曾进入重放，集合丢失次数，未独立检查只给一次机会。 |
| ConflictLockReplay | **conditional**。 `SavingsAccountRepositoryWrapper.java:68–73` 与 `SavingsAccountRepository.java:46–49` 有锁等待路径。 `Model.tla:224–227` 仅凭目标正被占用就能选择锁失败；真实运行需锁超时、死锁或对应异常，并需由 skip policy 归类为可跳过。探针证明该抽象分支可达。 |
| ConflictSkip | **conditional**。 `StandingInstructionItemListener.java:70–98` 支持记录重放仍失败的项，`StandingInstructionExecutionServiceImpl.java:39–70` 支持回滚认领并独立记历史。原始探针和锁重放探针使用同一场景：同一持锁事务尚未提交时初次锁失败、重放再锁失败。现实需要该持锁足够久且两次异常可跳过；当前见证未单独验证两次连续乐观版本冲突。 |
| FatalRead | **supported**。 `StandingInstructionItemReader.java:70–95` 包装运行时页读失败并保持未推进的游标。 `StandingInstructionSkipPolicy.java:55–62` 明确排除该类； `ExecuteStandingInstructionsManagerConfig.java:61–72` 将该分区步骤置于作业入口。原始见证首批提交后第二页失败，数据库前批提交与后批认领是不同事务。 |
| FatalInfrastructure | **conditional**。 `StandingInstructionSkipPolicy.java:55–62` 仅按顶层异常识别列举的连接/资源错误，写入时的驱动、持久化和事务包装需核对。 `ExtendedJpaTransactionManager.java:92–115` 另有真实提交阶段异常包装，未被此探针对照。见证为第 3 条暂存后第 4 条写入报错。 |
| FatalConnection | **conditional**。 `ExecuteStandingInstructionsWorkerConfig.java:74–86` 将批交给事务管理器， `ExtendedJpaTransactionManager.java:60–88` 调用实际开启事务， `StandingInstructionSkipPolicy.java:59–61` 明确排除直接的 `CannotCreateTransactionException`。模型将首批后开启失败写成终止事件，与页读故障使用同一状态转换；懒获取连接时的故障可能实际发生在其他阶段。 |

## 影响适用范围的缺项

- 初态可由先前存款、有效常设指令和当日已执行记录构成。 `Model.tla:31–54,96–112` 只保留既有认领和归一化余额，不生成先前历史。第三笔回滚、部分金额和排除已执行指令有可执行样例。 `StandingInstructionItemProcessor.java:59–78,87–110` 还依据账单和日历动态选额， `StandingInstructionItemWriter.java:69–76,96–102` 依据可提余额、费用和币种精度。不同贷款期款、冻结和转账费用，以及一个分区的贷方同时是另一分区的借方，均会改变后续决策，当前模型未处理。
- 生产 JPA 管理器保留数据源基准隔离，租户池源码未设置固定隔离。 `ExtendedJpaTransactionManager.java:60–79,145–176` 允许以 EntityManager 暴露连接，但仅凭包内代码不能确认测试序列的实际 SQL、集合缓存、读取快照和获取锁后的版本。 `DataSourcePerTenantServiceFactory.java:84–114`。混合路径两笔提交的反例属于上述条件下可行的失账风险，两条轨迹没有发现独立于这些条件的算术或可达性矛盾。
- 模型范围为分区大小 1、2，批大小 1、2、3，按场景组合。 `FineractProperties.java:190–206` 的任务配置允许更广的输入。 `Model.tla:125–138` 将一页与事务绑定；所有故障场景均为单分区， `Model.tla:290–298,432–443` 的提交保留大部分由故障转换定义，检查没有覆盖其他分区继续提交、部分提交或失败材料先前已提交的组合。另缺分区器候选查询失败、提交/成功历史写失败、失败历史去重和再次运行的持久化观察。
- `Model.tla:48–64,244–268,336–386` 的金额和状态从模型自身变量构造。排序和金额争用的固定期望、正确归属校验和共享余额与已提交贷项的比较有独立价值。以成功结果、记录存在或终态作为探针触发条件时，还需单独证明这些结果可在实际部署观测到。
