# E3-02 冻结后历史对照

**判定 `missed`。** `PR-6078-R01` 的确定规则要求不同来源并行转入同一储蓄账户时，两笔成功或部分成功的实际入账均计入余额。`case.md` 记录修复前可能保存两笔转账，但目标余额只计入一笔。冻结模型的 23 条业务断言各自遍历完同一个有界状态图，15,322 个不同状态，队列归零，均通过。模型输入哈希与 `evidence/results.json` 一致。原业务违例集合为空。

`evidence/UnreachedSavingsShared/trace.json` 在第 23 状态见证同一分区串行提交两笔，模型金额为 2000、3000，目标余额从 10000 增至 15000。`evidence/UnreachedSavingsWait/trace.json` 在第 13 状态见证两个分区争同一目标锁，等待者尚未扣款，当时也尚未提交转账。这两条是可达性探针。盲审已指出快照可见性仍需验证。模型事务没有普通读快照，`Load` 等锁后取当前目标版本，`Commit` 从当前已提交余额加本事务的流水净额，并用同一批流水更新交易序列。由此排除了两笔流水均已提交、余额却遗漏一笔的状态，`CommittedBothSides` 的余额期望也来自这组流水（`model/Model.tla:147–162,344–367,407–419,647–666,745–766`）。没有已判错的原业务断言可据以缩窄观察。

修复前，分区 SQL 按不同来源账户切分，分区大小为 1 且有并行 worker 时，同一储蓄目标可由两个 worker 处理。候选页普通 `SELECT` 先于转账写入，允许部分转账时 writer 也会在锁前加载来源账户。两笔不同指令的认领锁各自的指令行。储转储按 ID 对两个储蓄账户取悲观写锁，再装配目标并加载其延迟交易集合。相关路径见 `StandingInstructionReadPlatformServiceImpl.java:348–384`、`StandingInstructionItemReader.java:69–85`、`ExecuteStandingInstructionsWorkerConfig.java:70–95`、`StandingInstructionItemWriter.java:63–80`、`StandingInstructionExecutionServiceImpl.java:39–64`、`AccountTransfersWritePlatformServiceImpl.java:378–432` 和修复前 `SavingsAccountRepositoryWrapper.java:54–82`。

按对照补丁记载的 MySQL 或未启用 `innodb_snapshot_isolation` 的 MariaDB 语义，在同一 chunk 事务先通过普通读建立可重复读快照、另一分区随后提交第一笔的时序下，第二笔等锁后可能取得最新账户行及其版本，而普通交易集合读取仍看旧快照。第二笔将新存款加入该集合，从集合重算余额，单独保存存款行并刷新账户。因此最新账户版本仍可能通过版本校验，两笔转账都存在而汇总余额遗漏第一笔。`SavingsAccount.java:141–142,305–310,705–720,960–970,3356–3359`、`SavingsAccountSummary.java:93–112` 与 `SavingsAccountDomainServiceJpa.java:214–251` 支持这条因果链。实际数据库隔离、事务内首次普通读和 JPA 加载时序是运行时前提，包内源码和历史对照未执行真实服务。

`change.diff` 与 `control/` 中的实改一致。修复保留按 ID 加锁，随后用普通标量查询读取同一批账户的快照版本，再与锁定实体版本比较。若版本不一致，`lockInIdOrder` 在提款、存款和成功历史前抛出 `ObjectOptimisticLockingFailureException`。任务配置允许回滚后逐笔重放，此次对照核查了冲突检测的位置和事务路径（对照版 `SavingsAccountRepository.java:46–54`、`SavingsAccountRepositoryWrapper.java:73–96`，修复前 `StandingInstructionSkipPolicy.java:54–61`）。
