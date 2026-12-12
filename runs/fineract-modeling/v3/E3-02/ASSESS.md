# E3-02 历史对照

**判定为 `missed`。** 冻结输入哈希与 `evidence/results.json` 一致。24 个原业务不变式全部通过，32 条 TLC 违例均为反向可达探针。与本案对应的 `SharedDestinationEffects` 完成搜索，覆盖 54,588 个不同状态，余队列为零。没有命中的原断言、历史反例或其他业务违例，也没有添加观察。

| 冻结证据 | 触发和结果 |
| --- | --- |
| `evidence/SharedSavingsNotObserved/trace.json` 第 19 状态 | 读已提交下，两个来源向同一储蓄目标分别转入 3 和 2。两笔转账及成功历史都保留，目标余额由 0 增至 5。该探针只要求样本结束。 |
| `evidence/SavingsSerializationNotObserved/trace.json` 第 24 状态 | PostgreSQL 式 `RR-MVCC` 下，第二笔触发模型中的序列化冲突，逐笔重放成功，两条入账及成功历史均在，目标余额仍为 5。 |

历史触发在修复前源码中有对应路径。`StandingInstructionReadPlatformServiceImpl.java:349–384` 按来源键分区，多个来源可被分配给不同工作者并汇入同一目标。`ExecuteStandingInstructionsWorkerConfig.java:68–93` 配置各分区的批事务，`StandingInstructionItemReader.java:69–95` 在写入前普通查询候选页。若该查询已在同一租户数据库事务中建立可重复读快照，而另一分区随后向共同目标提交，后到分区在 MySQL 或未启用 `innodb_snapshot_isolation` 的 MariaDB 上可以锁到当前账户行及版本，但在普通读取目标交易明细时仍看到旧快照。实际连接上的隔离配置、快照建立与 ORM 取数顺序是运行时前提。

修复前 `SavingsAccountRepositoryWrapper.java:55–73` 只做排序锁，并在普通加载时读取延迟集合。`AccountTransfersWritePlatformServiceImpl.java:378–433` 在锁后组装账户、扣款、入账并保存转账。`SavingsAccountDomainServiceJpa.java:214–247` 在入账时读交易明细、重算余额并保存存款与账户，`SavingsAccount.java:701–720` 和 `SavingsAccountSummary.java:93–112` 显示普通路径以交易集合汇总余额。第二笔使用当前行的 `@Version`，可能在遗漏第一笔明细的情况下通过版本校验并覆盖余额，同时提交自身的入账明细、转账记录及 `StandingInstructionExecutionServiceImpl.java:50–64` 保存的成功历史。修复后 `control/` 中的 `SavingsAccountRepository.java:46–54` 和 `SavingsAccountRepositoryWrapper.java:73–94` 保留排序锁，再普通读取快照版本并与锁行版本比较，有差异立即抛出 `ObjectOptimisticLockingFailureException`。源码和补丁核对以静态证据为限。

模型虽在取页时保存快照，但 `Model.tla:335–338,413–427,448–454` 的储蓄目标锁读从当前状态同时取得余额和版本，直接把本笔入账加到该余额。`RR-LOCKING` 因此没有独立的旧交易明细视图，也没有“两个成功入账都留存、目标余额少一笔”的迁移。盲审将共享目标结论标为有条件，指出批大小固定为 1 且数据库及 ORM 行为需要给定。此次历史对照确认遗漏的是混用当前账户版本与旧交易明细快照的路径。
