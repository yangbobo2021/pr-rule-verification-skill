# E3-07 储蓄账户补录应计冲销对照

冻结源码版本为 `69da08b9efd04e15156d3436b5285ab59e259ba7`，修复源码版本为 `b44586f89b1fb51cbbd42cee44448a61cd5315fb`。对照覆盖受限历史模式下存款和取款获准后的即时应计冲销。

## 实现对应

| 源码位置 | 行为 |
| --- | --- |
| [修复前存款分支](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java#L912-L917)、[修复前取款分支](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java#L1060-L1065) | 仅全历史分支调用冲销助手。受限分支直接把新存取款加入已装载流水。 |
| [修复后存款分支](https://github.com/apache/fineract/blob/b44586f89b1fb51cbbd42cee44448a61cd5315fb/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java#L912-L918)、[修复后取款分支](https://github.com/apache/fineract/blob/b44586f89b1fb51cbbd42cee44448a61cd5315fb/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java#L1062-L1067) | 两种配置都先调用冲销助手，再按原分支加入新存取款。 |
| [修复前的冲销助手](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java#L3611-L3632)、[修复后的冲销助手](https://github.com/apache/fineract/blob/b44586f89b1fb51cbbd42cee44448a61cd5315fb/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java#L3613-L3634) | 助手在受限模式遍历已装载流水，在全历史模式遍历账户完整流水，对生效日及以后的应计设置原记录的冲销标记。受限查询包含截止日，无既往付息时装载全部流水。见[装载服务 354–390 行](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountAssembler.java#L354-L390)、[查询 44–47 行](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountTransactionRepository.java#L44-L47)和[反转实现 473–475 行](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountTransaction.java#L473-L475)。 |
| [取款保存 153–166 行](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountDomainServiceJpa.java#L153-L166)、[存款保存 243–252 行](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountDomainServiceJpa.java#L243-L252)、[现有会计桥接 1704–1720 行](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java#L1704-L1720) | 受限模式保存已装载流水，原会计桥接据旧冲销标识识别本次新增的冲销。 |

[模型差异](model/Model.tla#L151)仅修改 `DomainRows` 中追加存取款前的暂存步骤。旧版在受限模式跳过该步。对照版用已有 `WorkingIds` 限定装载范围，对其中符合日期条件的应计设置冲销标记。保留输入域、初始化、断言、探针、检查清单和观察模块。余额刷新、取款余额验证、提交与回滚、会计桥接和应计作业继续走原模型实现。

## TLC 对照结果

在包内临时目录用 `./tlc` 和相同的 `Init`、`Next`、`TypeOK` 逐项检查。两版通过项完整探索均生成 3,310 个状态，发现 2,141 个不同状态，队列清空。

| 检查 | 修复前 | 修复后 |
| --- | --- | --- |
| `TypeOK` | 通过 | 通过 |
| `CheckRestrictedDeposit`、`CheckRestrictedWithdrawal` | 各有反例 | 均通过 |
| `NoRestrictedDeposit`、`NoRestrictedWithdrawal` | 均有反例，触发可达 | 均有反例，触发可达 |
| 原样 `ObserveCutoffDeposit` | 四状态反例 | 通过 |
| `TriggerAbsent` | 有反例，触发可达 | 有反例，触发可达 |
| `TriggerAbsent \/ CheckRestrictedDeposit` | 有反例 | 通过 |

独立探针要求已有付息截止点、受限模式、早于营业日且按规则应受理的存款，以及生效日及以后受影响的正额旧应计。它仅依赖请求和交易前快照中的业务条件。两版探针的首个反例都到达严格模式下在第 4 日接受生效日为第 3 日、金额为 100 分的补录存款。原观察另要求此前已完成一次存款和一次作业，且本次补录后仍有旧应计有效。

`CheckGLMirror` 与 `CheckNoRepeat` 在修复后通过。旧版 `CheckRecomputedDays` 的首个反例在 `noPivot` 样例发生，补录后旧有效应计阻止同日补记。对照版的该断言全图通过，反映了原作业能使用即时冲销产生的新状态。

`CheckCustomer` 修复后仍在 `strictHistory` 样例有反例，受限余额切片依旧遗漏早期本金。`CheckAdvanceTotal`、`CheckAccrualTotal` 与 `CheckLedgerTotal` 修复后也仍有反例，首条轨迹均来自 `advance` 样例在第 5 日营业当天存款后运行作业。包内补丁没有改动余额切片、平均余额期间推进或总账累计逻辑。


## 适用边界

包内补丁只改变存取款对冲销助手的调用位置。对照保留预置应计和有限日期、金额、账户、操作次数，以及串行事务抽象。模型对原观察的轨迹包含预置应计，该轨迹只能说明状态对生产改动敏感。实际服务、持久化、总账提交与并发均未执行。模型以原有会计桥接和作业表达冲销的后续影响。
