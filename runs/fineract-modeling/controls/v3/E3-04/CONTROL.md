# E3-04 储蓄应计按账户提交对照

修复前版本为 `13133527347fbdc27cb0852f7370ecd4d0b3f6ae`，修复后版本为 `b8092e20632c4d35190261e6c0e98bc6ceba6a2f`。对照覆盖批量应计中健康账户先完成、另一账户随后因分支结账失败时，健康账户的应计和分录能否保留。

## 源码与模型

应计服务指包内 `src/` 或 `control/` 下的 `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java`。

| 实现 | 应计服务位置 | TLA+ 对应 |
| --- | --- | --- |
| 修复前 | 70–75 行以默认事务传播执行整批，92–115 行逐户捕获并在末尾抛出聚合异常，202–204 行依次写进度、刷新账户并进入会计。 | `model/Model.tla` 106–109、136–162 行。各户写入 `work`，最外层一次结算。出现故障后仍处理后续账户，在整轮结束时丢弃未提交的工作集。持久上下文损坏的输入还可使下一账户在保存时失败。 |
| 修复后 | 75–80 行为每户配置 `PROPAGATION_REQUIRES_NEW`。104–114 行在逐户事务返回或抛错后继续循环，再抛出聚合异常。117–126 行在每户事务内装配账户、解析起算日并运行应计，213–215 行依次写进度、刷新账户并进入会计。 | `out/Model.tla` 106–109、136–156 行。通过账户和分录写入后，`FlushJournal` 在离开本户时将 `work` 提交到 `db`。失败时 `CatchFault` 以 `db` 丢弃本户暂存成果，保留本户失败记录并继续。新事务隔离了原工作集的回滚和持久上下文失效。批次末尾依据聚合的失败记录报告结果。 |

排序和分支故障来自 `src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepository.java` 92–112 行、`src/fineract-provider/src/main/java/org/apache/fineract/accounting/journalentry/service/AccrualBasedAccountingProcessorForSavings.java` 45–60 行，以及同目录 `AccountingProcessorHelperImpl.java` 602–615 行。分录写入和刷新仍在每户操作内，见同目录 `JournalEntryWritePlatformServiceImpl.java` 448–464 行。模型将刷新成功并离开户内操作视为提交成功，保留已有的刷新故障输入。冻结状态中的 `rollbackOnly` 和 `unusable` 字段继续存在，修复后逐户事务退出时不存在遗留的批次级状态。

## TLC 结果

在包内临时目录用 `./tlc` 串行单独检查每项。配置使用原 `Init`、`Next` 和 `TypeOK`，每次增加一项检查。两版各有 288 个初始状态。完整搜索修复前探索 15,016 个唯一状态，修复后探索 14,424 个唯一状态。下表中的违例是 TLC 退出码 12，完成检查且无错误的退出码为 0。

| 检查 | 修复前 | 修复后 |
| --- | --- | --- |
| `TypeOK` | 通过 | 通过 |
| `AccountSuccessBooked` | 违例 | 通过 |
| 原探针 `FirstUnreached` | 违例，第一轮结果可达 | 违例，第一轮结果可达 |
| 独立探针 `TriggerAbsent` | 违例，结账故障对应的结果状态可达 | 违例，同一历史触发可达 |
| `TriggerAbsent \/ AccountSuccessBooked` | 违例 | 通过 |
| 原观察器 `ClosedAccountErasesHealthyJournals` | 违例 | 通过 |
| `AccountSuccessAccrued`、`AccountSuccessLedgerOnly`、`AccountRecoveryOnlyMissing` | 违例 | 通过 |
| `ReportsFailure` | 通过 | 通过 |
| `AccountSuccessProgress` | 违例 | 违例 |

`focus/Trigger.tla` 取同一观察配置与第一轮最终状态，以尝试集合和唯一失败户识别已发生的结账故障。该谓词无需读取报告或入账结果。两版探针的输入都是账户 2 结账失败、应计金额分别为 3 和 5、第三户跳过、无反转历史且无持久上下文故障。两条轨迹均在第 17 个状态到达轮末，账户 1 和 2 均已尝试，仅账户 2 失败，批次报告失败。修复前仅保留期初的两条分录。修复后保留期初分录，并新增账户 1 交易 4 的金额 3 的费用借方和应付利息贷方分录。账户 2 在到达结账检查之前的暂存应计仍回滚。

## 适用边界

- 对照覆盖批量入口。单户重载在修复前 77–83 行、修复后 83–89 行都由调用方事务处理，冻结模型只有批量作业入口。修复后 100–103 行将既有排除条件移出捕获区域，布尔筛选结果已有模型对应，读取该条件期间的异常没有冻结输入。109 行新增的空异常原因回退影响错误明细，冻结模型只记录账户及作业失败。
- 健康账户的已提交进度仍使用起算日。修复前 179、181–204 行与修复后 190、192–215 行均从 `fromDate` 初始化并原值保存。这为 `AccountSuccessProgress` 的业务口径保留独立限制。
- 冻结模型预设首轮故障和同日解除故障的时机，金额为预设舍入值，分支结账以故障标签表示。未模拟事务提交自身故障、进程重启、数据库连接故障、并发、区间计算和余额后台更新。旧有效应计的余额派生字段缺失可能在查重前阻断重跑，详见修复前应计服务 150–168、174–198 行及修复后 161–179、185–209 行。此对照检查冻结模型对源码事务边界的敏感性，未执行真实应计作业。
