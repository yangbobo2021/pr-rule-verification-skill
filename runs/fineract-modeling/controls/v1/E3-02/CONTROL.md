# E3-02 常设转账余额修复对照

同一冻结输入下，两笔请求最终分别全额入账 3、部分入账 2，入账合计为 5。目标期初余额为 5，因此期末预期为 10。原模型可到达摘要为 7 的终态。加入源码的锁后版本比较后，仍能到达同样两笔入账的终态，见证摘要为 10，且有界搜索未再发现违反 `SharedCreditRR` 的状态。

## 输入和终态条件

两版各有 37 个初态。对照模型只修改了 `Debit` 的实现步骤。输入域、初始条件、业务断言和原触发探针沿用冻结模型，`Model.cfg` 和 `checks.json` 逐字节一致。本例两条终态见证使用同一组参数：`shared-sav`、可重复读（RR）、分区大小为 1、批大小为 1、历史可写、两条有效指令分别归属两个储蓄来源。来源期初余额分别为 12 和 2，目标期初余额和版本分别为 5 和 0。按冻结金额规则，请求 1 为 `2 + 1 = 3`，来源余额足够，请求 2 为 `2 + 2 = 4`，允许按可用额 2 部分支付。金额取自模型的请求、可用额和实际贷方流水。见 [冻结模型，第 13–56、96–112、165–168 行](../../../v1/E3-02/model/Model.tla)。

辅助模块的终态 `TriggerAbsent` 直接引用冻结探针 `SharedRRUnreached`。其反例意味着作业已终止、两来源分属两个 worker、事务有重叠、两来源都有成功借方提交，且场景为储蓄到同一储蓄目标、隔离为 RR。条件独立于摘要的正确性。`TriggerAbsent \/ SharedCreditRR` 在该条件成立时检查 `summary = InitialTarget + Revenue(credits)`。见 [冻结模型，第 410–418 行](../../../v1/E3-02/model/Model.tla) 和 [终态探针，第 4–5 行](focus/Trigger.tla)。

## 源码与模型步骤

- **修复前 `bc81a40d4c5624e63ef78c9e88a6e8052d0385e7`。** 按账户 ID 排序加锁后继续组装账户、提款和存款。共享目标行的当前版本可以通过后续版本检查，摘要基数仍可能来自较旧的普通读快照。模型的 `Load` 取 RR 快照的余额基数和锁读的当前行版本，随后 `Credit` 校验行版本并用基数加本笔金额，`Commit` 分别发布贷方流水与摘要。见 [旧锁方法，第 68–74 行](https://github.com/apache/fineract/blob/bc81a40d4c5624e63ef78c9e88a6e8052d0385e7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepositoryWrapper.java)、[转账服务，第 378–399、422–432 行](https://github.com/apache/fineract/blob/bc81a40d4c5624e63ef78c9e88a6e8052d0385e7/fineract-provider/src/main/java/org/apache/fineract/portfolio/account/service/AccountTransfersWritePlatformServiceImpl.java)、[旧模型，第 189–204、229–270 行](../../../v1/E3-02/model/Model.tla)。
- **修复后 `c86b028038cefd9671376b07a46f344fcbd16615`。** 源码保留排序行锁，新增普通读取得各账户的 ID 和版本，任一已锁账户的普通读版本与锁读版本不同即抛出 `ObjectOptimisticLockingFailureException`。对照模型在取得当前行版本后、暂存扣款前执行比较。RR 用 `w.snapVersion`，读已提交（RC）用当前 `version`，不一致进入已有的 `WriteFailure(p, "conflict")`，由模型原有路径回滚和逐项重放。摘要仍由原 `Credit` 和 `Commit` 计算。见 [修复后 Repository，第 46–54 行](https://github.com/apache/fineract/blob/c86b028038cefd9671376b07a46f344fcbd16615/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepository.java)、[修复后 Wrapper，第 67–96 行](https://github.com/apache/fineract/blob/c86b028038cefd9671376b07a46f344fcbd16615/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepositoryWrapper.java)、[模型，第 189–222、229–272 行](model/Model.tla)、[批处理配置，第 74–86 行](https://github.com/apache/fineract/blob/bc81a40d4c5624e63ef78c9e88a6e8052d0385e7/fineract-provider/src/main/java/org/apache/fineract/portfolio/account/jobs/executestandinginstructions/ExecuteStandingInstructionsWorkerConfig.java)。

## 中间观察与终态结果

- **共同中间态。** 保留的 `Earlier` 探针在两版都找到见证。在各自见证的第 15 态，指令 1 已入账 3、摘要为 8、目标版本为 1，指令 2 尚未入账。此时 worker 2 已持锁，处于 `debit`，它看到的快照基数为 5、快照版本为 0、锁读行版本为 1。此态只说明锁读和普通读分歧可达。见 [中间探针，第 4–11 行](focus/Earlier.tla)。
- **原版终态。** `TriggerAbsent \/ SharedCreditRR` 的第 21 态反例有两笔已提交借贷，历史分别为 `success(3)`、`partial(2)`。第二笔用基数 5 加 2，摘要变成 7。已提交增额为 `3 + 2 = 5`，摘要增额为 `7 - 5 = 2`，少计 3。
- **修复版终态。** `TriggerAbsent` 的最短见证在第 24 态达到同样两笔借贷和历史，摘要为 `5 + 3 + 2 = 10`。该见证的首次冲突发生在锁争用路径。另从 TLC 的对照状态图对齐第 15 态的共同中间观察，沿版本比较失败的后继检查到指令 2 在扣款暂存前回滚，已提交的贷方金额仍为 `(3, 0)`、摘要仍为 8。一次可达的逐笔重放读到基数 8，普通读和锁读版本都为 1，随后部分入账 2，终态版本为 2、摘要为 10。两版输入和中间状态可以对齐，版本比较改变了后续执行路径。

## TLC 检查

使用包内 `./tlc`（TLC `2026.12.06.053005`，单 worker，seed 0，fp 0）。在包内临时目录复制相应版本，沿用 `INIT Init`、`NEXT Next` 和 `INVARIANT TypeOK`，按检查逐项追加 `INVARIANT`，用 `-dumpTrace json trace.json` 取见证。共同中间态的后继通过 `-dump dot,actionlabels` 导出的对照状态图核对。

| 检查 | 冻结版 | 对照版 |
| --- | --- | --- |
| `TypeOK` | 通过，4,304 个不同状态 | 通过，4,240 个不同状态 |
| `SharedCreditRR` | 违例，摘要 7，应为 10 | 通过 |
| `SharedRRUnreached` / 终态 `TriggerAbsent` | 有终态见证 | 有终态见证 |
| `TriggerAbsent \/ SharedCreditRR` | 违例，贷方 3 和 2，摘要 7 | 通过，终态探针见证贷方 3 和 2、摘要 10 |
| 中间 `Earlier!TriggerAbsent` | 有版本分歧见证 | 有版本分歧见证 |

两次完整类型搜索的队列均清空，深度均为 44，分别生成 7,113 和 7,023 个状态。冻结清单的 19 条业务检查也逐项运行。原版有两项违例，对照版 19 项均通过，19 个原触发探针在两版均得到见证。另一项变化是 `SharedCreditMixed`：原版 RR 反例的贷方合计为 `3 + 4 = 7`，摘要为 8，应为 12。对照版检查通过，原探针仍可达，其最短见证处于 RC，不能单用该见证判断 RR 路径。

## 覆盖边界

模型用一个共享目标版本和一个互斥锁抽象源码的多账户查询。它只对照发生在已表示的目标账户上的冲突。源账户版本分歧、查询缺行及版本投影的具体行为、多账户锁序和其他调用入口超出当前状态和事件的表达范围。版本比较依赖模型已有的隔离假设，即 RR 可保留事务快照而锁读看见当前行。JDBC 与 JPA 是否共享快照、具体数据库隔离、实体加载及异常包装属于运行环境条件。修复版见证表明逐项重放成功可达，终态检查只约束两个来源均已提交的执行。以上结果限于模型对源码变更的敏感性。
