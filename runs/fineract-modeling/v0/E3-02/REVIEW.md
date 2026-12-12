# 独立源码复核

**结论：qualified。** 固定修订 `bc81a40d4c5624e63ef78c9e88a6e8052d0385e7` 的账户分区、排序游标、常规储蓄转账和历史落库有源码依据。逐笔重放次数、并发冲突分类和基础设施故障上报依赖框架、数据库及异常出现的位置。有限模型的通过结果只适用于所列场景。

复核了每项运行配置和原始日志。14 项业务不变式及 `TypeOK` 各生成 211,548 个状态、115,058 个不同状态，队列清空。19 项 `No*` 探针各有对应不变式被违反的轨迹，作为模型触发见证。下列源码引用均为包内 Java 文件名、函数及实际行号。

## 初态和取数

`StandingInstructionWritePlatformServiceImpl.java:75–88` 创建并持久化常设指令，`StandingInstructionAssembler.java:59–80` 设置优先级、金额、有效时段、周期和部分转账许可。初态可由已有余额的有效储蓄账户和当日尚未执行的活跃周期指令构成。`StandingInstructionReadPlatformServiceImpl.java:340–359` 用包含起日、排除止日、活跃且当日未执行的谓词分区。`StandingInstructionItemProcessor.java:54–78,87–110` 再按周期、应付日期和正数金额筛选。模型 `Model.tla:19–56` 固定这些前提，取两个来源、一个不作来源的目标、两种分区大小、三种块及页大小，余额充足、余额不足和部分转账均可达。贷款应付查询故障是外部故障输入。正常无应付项会得到聚合空日期和零额，然后由处理器过滤（`StandingInstructionReadPlatformServiceImpl.java:399–404,566–632`）。

## 逐项结论

| 检查 | 判定与依据 |
| --- | --- |
| SourceOrder | **supported**。 `StandingInstructionReadPlatformServiceImpl.java:349–384` 按来源账户键范围分区，分区内 SQL 按 priority、id 升序。 `StandingInstructionItemWriter.java:63–80` 顺序执行，工作步骤不启用块内执行器（`ExecuteStandingInstructionsWorkerConfig.java:68–95`）。模型将尝试序列按独立字典序比对，直接探针见到 2、4、1 的批写顺序。该探针没有进入重放，另见恢复轨迹，线上重放顺序仍依赖 Batch。 |
| BalancePriority | **supported**。 `StandingInstructionItemWriter.java:63–80,96–102` 以写时可支用余额及费用算部分额，余额为零时尝试全量，`SavingsAccountDomainServiceJpa.java:131–161` 有余额校验及落账。无费储蓄样例独立写明 2 成功 3、4 部分成功 2、1 不足。费用、冻结、透支、舍入与不同贷款账务超出状态域。 |
| CrossPageCoverage | **supported**。 `StandingInstructionItemReader.java:70–95` 从最后一条的键继续并在短页后结束，`StandingInstructionReadPlatformServiceImpl.java:342–345,363–384` 比较严格大于的键。见证有上一页提交及非空下一页。模型在正常终态核查每条固定候选被处理或应过滤，依赖候选键和有效性保持稳定。 |
| TransferPersistence | **supported**。 `StandingInstructionExecutionServiceImpl.java:39–64` 同一事务先更新同日标记，再转账及写一条成功历史，已执行会直接返回。 `AccountTransfersWritePlatformServiceImpl.java:378–432` 实际调用借贷两端并保存转账，`StandingInstructionHistory.java:63–85` 保存归属、实付额和状态。模型的守恒、标记、唯一性和值域检查适用于所建的储蓄路径。 |
| BatchRollback | **conditional**。 `ExecuteStandingInstructionsWorkerConfig.java:68–86` 将批写置于事务型容错步骤，`StandingInstructionExecutionServiceImpl.java:49–64` 与 `AccountTransfersWritePlatformServiceImpl.java:297–299,422–432` 的事务及调用顺序支持暂存一笔两端和历史后、下一笔扣款后在入账抛错。探针 12→13 状态展示该暂存及清除。断言检查本批零落账和零成功历史，模型通过 `ClearTransaction` 与集中 `Commit` 预设数据库回滚及先前提交隔离。 |
| BatchReplay | **conditional**。 `ExecuteStandingInstructionsWorkerConfig.java:68–95` 设置容错、自定义 skip 策略和事务管理器，未设置块内重试。恢复探针见第 4 条首次失败、再执行后部分成功，2 和 1 也各重放一次。源码没有第 4 条仅首次遇到的具体校验分支，需可恢复的可跳过故障。模型 `Model.tla:153–164,337–342` 与触发同处记录需重放集合，不能独立发现实现漏登记整批候选。 |
| FailurePersistence | **conditional**。 `StandingInstructionItemListener.java:64–109` 从原指令取得 ID 及异常描述，事务完成后保存，`StandingInstructionExecutionServiceImpl.java:67–70` 使用新事务，`StandingInstructionHistory.java:82–92` 写零额并按列宽截断原因。两探针分别见 6 准备失败和 4 重放失败，都留资格并记录一条。零资金变动依赖回滚，恰好一条依赖框架回调一次。模型以同一原因标记产生并比对历史，不验证实际字符串或截断。 |
| HistoryOutageContinues | **supported**。 `StandingInstructionItemListener.java:79–98` 隔离且捕获历史写入的运行时异常，见证终态成功且失败项没有历史。此项以故障局限于失败历史保存为前提，其他步骤操作正常。 |
| TenantTime | **supported**。 `StandingInstructionHistory.java:63–69,77–85` 的成功和失败工厂共用 `DateUtils.java:65–80` 的租户时区时钟，业务日另取自 `DateUtils.java:238–239`。模型在固定 UTC 时刻用独立预期检验 +480 分钟跨日。首条偏移见证为失败历史，成功与部分成功由同一构造函数落库。 `StandingInstructionHistoryReadServiceImpl.java:208–216` 的查询映射只返回日期，并将零金额映射为空。 |
| ManySkipsContinue | **conditional**。 `StandingInstructionSkipPolicy.java:54–62` 不使用 skipCount，工作步骤直接注册该策略（`ExecuteStandingInstructionsWorkerConfig.java:78–86`）。探针确见 12 个准备失败和第 13 笔成功，持续故障仍须分别是可跳过异常。大量写入重放失败及混合故障未纳入该压力场景。 |
| SharedTarget | **conditional**。常设指令 DTO 使用空的 transferDetails（`StandingInstructionItemWriter.java:105–113`），储蓄到储蓄在读取目标、扣款和入账前加锁（`AccountTransfersWritePlatformServiceImpl.java:378–432`，`SavingsAccountRepository.java:42–49`）。模型 `Model.tla:215–223,373–380` 预设原子加总，逐笔金额与历史能交叉校验，但无法发现读取旧实体后覆盖目标余额。首条共享目标见证由冲突动作直接置 waiting，随后两个来源成功入账，均为全额。该探针未单独要求实际等待后恢复或部分成功参与。储蓄以外路径以及不同目标、账户互为来源与目标的锁组合不在状态域。 |
| ConflictReplay | **conditional**。 `SavingsAccountRepository.java:42–49` 支持锁竞争，`StandingInstructionSkipPolicy.java:54–62` 默认接受顶层非基础设施异常。两探针分别见 #2 首次冲突后成功，以及 #2 两次冲突后零额失败。真实路径依赖锁等待以可跳过异常从写入抛出、回滚释放资源，并能启动独立的逐笔事务。 `Model.tla:173–192,382–391` 将持锁直接抽象为可等待或可跳过冲突，只在任务成功时约束次数。提交阶段、外层包装和持续冲突时的其他影响未建模。 |
| FatalJob | **conditional**。 `StandingInstructionItemReader.java:70–76` 包装取页运行时异常，`StandingInstructionSkipPolicy.java:54–62` 拒绝该异常和列出的顶层数据库资源及事务创建异常。四个探针分别到达首读故障、准备故障、写入暂存后故障，以及同一分区提交 #2 后下一页故障。 `ExecuteStandingInstructionsManagerConfig.java:61–72` 委托远程分区步骤汇总，`StepExecutionRequestHandler.java:41–70` 在步骤执行抛出普通异常后尝试把 FAILED 写入 JobRepository。模型直接设失败终态，未覆盖连接彻底不可用时状态能否写入，也未覆盖分区查询、连接获取、提交失败、包装异常或调度恢复。保留资格按未打同日标记判断，未运行第二次任务验证。 |
| EmptyJob | **supported**。 `StandingInstructionPartitioner.java:55–68` 为空候选创建 0..0 范围，`StandingInstructionItemReader.java:79–89` 在空结果时结束，探针终态账本及历史与初态一致。 |

没有业务不变式反例。批次校验故障、贷款取数故障和持锁导致重复冲突的轨迹，分别依赖故障注入或环境行为。共同目标与致命故障的模型结论分别以原子提交和终态汇总为前提。TLC 穷举支持有限模型，数据库锁等待、实际框架重放、任务状态落库及更大的配置组合仍是额外验证义务。
