# E3-02 历史对照

**判定为 `missed`。** PR-6078-R01 对共享目标余额有确定要求，对应冻结模型的 `SharedTarget`。已核对模型输入哈希、各运行配置和 TLC 原始日志。14 项业务断言均穷尽通过，每项有 115,058 个不同状态，队列清空。19 项 `No*Scenario` 的违例是触发见证。原业务违例集合为空，因而没有可归类的其他违例或可供细化的原反例。

`evidence/NoSharedTargetScenario/trace.json` 的首条触发见证用两个来源分区和大小为 4 的批次。第 20→21 步由来源一的写入冲突设置 `waiting`。指令 2 和 4 留下冲突失败历史，指令 1、3、5 分别成功入账 1、2、1。第 43 状态的目标余额为 14，较初始 10 正好多出成功金额之和 4。该见证覆盖跨分区、目标相同及成功行并存，未出现历史故障中的少计。盲审对锁语义的保留与模型吻合。模型的 `Commit` 直接用当前持久余额加本次入账，并同时追加历史（`model/Model.tla:215–223,373–380`）。模型没有事务读快照、锁定行版本和交易集合读出的不同视图，也没有保留两笔成功记录时覆盖目标余额的转换。

修复前源码支持历史故障的条件性路径。候选按来源账户分区，分别取页（`StandingInstructionReadPlatformServiceImpl.java:349–384`）。worker 在其块事务中处理（`ExecuteStandingInstructionsWorkerConfig.java:68–93`）。在页查询由同一事务的连接执行时，普通查询可以先建立快照。允许部分转账的路径也会在调用转账服务前读取来源账户（`StandingInstructionItemWriter.java:63–80`）。随后执行服务认领指令、调用转账并写成功历史（`StandingInstructionExecutionServiceImpl.java:49–64`）。储蓄转储蓄先锁两账户，再装配目标、借记、入账并保存转账（`AccountTransfersWritePlatformServiceImpl.java:378–432`）。修复前锁查询使用 `PESSIMISTIC_WRITE`，包装器只执行按 ID 排序的锁查询。目标交易集合延迟加载，入账代码读取该集合、加入新交易并据此重算及保存账户派生余额（`SavingsAccountDomainServiceJpa.java:214–247,274–282`，`SavingsAccount.java:305–310,696–720,960–969`，`SavingsAccountSummary.java:93–112`）。

若第二个分区在第一笔入账提交前取得普通读快照，待提交后才拿到共同目标的锁，在包内补丁说明所述的 MySQL 或关闭 `innodb_snapshot_isolation` 的 MariaDB 环境及旧快照仍适用的隔离条件下，锁读可返回更新后的目标版本，普通读仍可能漏看第一笔入账。此时第二笔可按旧交易集合和自身入账重算余额，以新版本通过乐观检查，两条转账和成功历史均可提交。源码可定位先读、锁读、重算和落库路径，实际连接参与、隔离级别、实体与集合读取行为及提交交错仍依赖运行环境。

`change.diff` 的两份改动均与 `control/` 中的文件一致。修复保留锁读，随后用普通查询读取快照版本。发现版本差异时，`SavingsAccountRepositoryWrapper.lockInIdOrder` 在转账写入前抛出 `ObjectOptimisticLockingFailureException`（对照包装器 83–95 行），阻断旧视图覆盖。若该异常作为可跳过的写入异常交给 Batch，已有配置会回滚并逐笔重放。恢复取决于重放事务取得当前快照。这是源码对照，未执行真实 Batch 服务或数据库。
