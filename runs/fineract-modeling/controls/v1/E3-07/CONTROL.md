# E3-07 补录存取款的模型对照

对照输入为冻结源码版本 `69da08b9efd04e15156d3436b5285ab59e259ba7` 和修复版本 `b44586f89b1fb51cbbd42cee44448a61cd5315fb`。原评估以 `LimitedDepositOK` 对应 FINERACT-3206 的历史观察。两版直接使用同一冻结模型的输入域、初态、类型、业务断言、原触发探针和检查清单。`Model.cfg` 与 `checks.json` 字节一致，模型差异为 `Marked` 第 77 行。[原评估](../../../v1/E3-07/ASSESS.md) · [源码差异](https://github.com/apache/fineract/commit/b44586f89b1fb51cbbd42cee44448a61cd5315fb) · [模型改动](model/Model.tla#L76)

## 实现映射

| 操作 | 修复前 | 修复后 |
| --- | --- | --- |
| `deposit` | 第 902–903 行验证截点，第 912–917 行根据配置选择加载集合的入账方法。应计冲销调用位于全量分支第 915 行。 | 第 912 行在分支前调用应计冲销，第 914–918 行继续根据配置选择入账方法。 |
| `withdraw` | 第 1040–1041 行验证截点，第 1060–1065 行根据配置选择入账方法。应计冲销调用位于全量分支第 1063 行。 | 第 1062 行在分支前调用应计冲销，第 1063–1067 行继续根据配置选择入账方法。 |
| `reverseAccrualsFrom` | 第 3618–3631 行依配置选择已有的交易集合，扫描日期大于或等于 D 的应计并标记冲销。 | 对应第 3620–3633 行，两个写入分支均可进入该函数。 |

[修复前实体](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java#L902) · [修复后实体](https://github.com/apache/fineract/blob/b44586f89b1fb51cbbd42cee44448a61cd5315fb/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java#L912)

原模型在受限模式令 `Marked` 返回已有冲销集合，修复模型在所有模式把 `Loaded(s)` 中日期大于或等于 D 的原应计键并入该集合。`Loaded` 继续选择本账户的应计，受限且有截点时只取截点及以后的记录。原有 `NewReversed` 用入账前快照排除已冲销键，`CashState` 用新增冲销键生成镜像，`CashResult` 和 `Cash` 继续计算交易结果并原子提交。源码中加载范围来自 `SavingsAccountAssembler` 第 354–389 行和交易仓储第 44–55 行，会计桥接识别新冲销见修复前 `SavingsAccount` 第 1700–1722 行。[加载范围](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountAssembler.java#L354) · [交易仓储](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountTransactionRepository.java#L44) · [会计桥接](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java#L1700)

## 检查范围

历史对照取截点内成功的受限存款。独立的 `TriggerAbsent` 检查相同成功后继状态中，入账前是否存在该账户日期大于或等于生效日的有效应计，且补存确实改变了该日现金余额。它读取事件、旧应计和前后现金历史，与冲销结果无关。两版使用同一谓词。原探针和独立探针的 invariant 违例都表示触发可达。受限取款为同一实现改动的第二条业务路径。包内没有单独的只读观察模块。[历史判据](../../../../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md) · [独立探针](focus/Trigger.tla)

用包内 `./tlc` 在临时目录单项运行。基线配置检查 `TypeOK`，各断言和探针在基线配置上单独附加。

| 检查 | 冻结版 | 修复版 |
| --- | --- | --- |
| `TypeOK` | 通过 | 通过 |
| `LimitedDepositOK` | 违例 | 通过 |
| `LimitedDepositUnreached` | 违例，触发可达 | 违例，触发可达 |
| `LimitedWithdrawalOK` | 违例 | 通过 |
| `LimitedWithdrawalUnreached` | 违例，触发可达 | 违例，触发可达 |
| `TriggerAbsent` | 违例，历史触发可达 | 违例，历史触发可达 |

两版的类型检查和修复版的两条业务断言遍历均生成 375,267 个状态，计 124,784 个不同状态，队列清空。独立探针在两版首笔命中的都是第 3 日截点补存 100 分，余额由 200 分增至 300 分。原版成功后冲销集合为空，修复版成功后冲销集合含第 3 日和第 4 日的原记账代次 0。两条原探针在两版均于第一个入账步骤命中。

## 边界

补丁只有两个冲销调用的移动，模型覆盖两处的即时影响。凭证镜像、重计提、零金额和重跑属于既有后继逻辑，`LimitedDailyOK`、`ZeroOK`、`RepeatOK` 与原历史计数分开。模型直接用现金前缀和重算日余额，遗漏全量补存后跨日余额裁剪的生产路径，涉及 `PostingPeriod.createFrom` 第 115–131 行和 `SavingsAccountTransactionDetailsForPostingPeriod.toEndOfDayBalanceBoundedBy` 第 95–130 行。模型仍以五个离散日、最多五步和两笔现金交易描述串行场景，预置有效种子，关账仅出现在全量输入，并发、事务隔离和真实持久化在边界之外。结果说明该有限模型对这两处源码调用移动的敏感性。[冻结模型说明](../../../v1/E3-07/model/MODEL.md) · [原复核](../../../v1/E3-07/REVIEW.md)
