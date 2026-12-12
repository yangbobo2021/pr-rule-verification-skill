# FINERACT-2869 储蓄静默期入账对照

原始输入为 `f738441da8360ccc2508694f661fdbc9482431ed`，修复输入为 `2832071a07e3d7b1c5b3fd9299289b7191e8f41b`。只把修复后的计息期间准入条件映射到 `Model.tla` 的 `OnePeriod` 和 `Period`。检查配置、检查清单、业务断言、原触发探针和原只读观察器沿用冻结版本。

## 源码与模型映射

- 修复前，`appendPostingPeriodIfAny` 在交易列表为 null 或空时直接返回期初余额。透支拆分的两次调用和普通调用共用该条件。截点组装器选中旧入息行后保存其运行余额、保留最后交易引用并移除该行。后续行为空时，计息服务从旧交易引用和截点运行余额获得正期初余额，随后被空列表条件挡在期间创建之前。 [原期间方法 201–225](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L201) · [原调用 309–341](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L309) · [截点组装 390–413](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountAssembler.java#L390) · [期初余额 276–289](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L276) · [历史交易引用 462–465](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L462)
- 修复后，服务先把 null 规整为空列表。普通分支允许非零期初余额的空列表创建期间，透支拆分分支的两个调用仍跳过空列表。原有 `PostingPeriod.createFromDTO` 用期初余额填满无交易覆盖的期间。模型在普通 DTO 调用启用同一准入条件，由已有的 `TraceSpan`、舍入、到期和批写逻辑产生结果。被冻结的交易序列用空序列统一表示无交易，因此 null 规整没有独立状态。 [修复期间方法 201–236](https://github.com/apache/fineract/blob/2832071a07e3d7b1c5b3fd9299289b7191e8f41b/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L201) · [修复调用 317–349](https://github.com/apache/fineract/blob/2832071a07e3d7b1c5b3fd9299289b7191e8f41b/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L317) · [期间日余额回退 214–230](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/PostingPeriod.java#L214)
- `jobNoRows` 在截点下界和交易表内连接处已无行可选，早于此补丁作用的期间方法。生产代码仍要求到期才生成入息，批写仍要求非零新增流水及成功更新。该对照以有界输入和抽象日历、金额、余额跨度及批处理为范围，未运行 Java 服务或真实数据库。 [调度查询 244–263](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java#L244) · [内连接 352–355](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java#L352) · [入息生成 82–114](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L82) · [批写 209–222、238–274](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsSchedularInterestPoster.java#L209)

## TLC 对照

用包内 `./tlc` 在临时目录分别运行各检查。两版完整遍历均为 60 个初始状态、209 个生成状态、146 个互异状态，深度 4，队列清空。下表中的违反均为退出码 12，通过为退出码 0。触发探针的违反表明触发可达。

| 检查 | 修复前 | 修复后 |
| --- | --- | --- |
| `TypeOK` | 通过 | 通过 |
| `UnreachedSilentJob`、`UnreachedJobOpen` | 违反，首轨 `jobNoRows` | 违反，首轨 `jobNoRows` |
| `SilentJob`、`JobBalance` | 违反，首轨 `jobNoRows` | 违反，首轨 `jobNoRows` |
| 冻结观察 `HistoricalSilentPosting` | 违反，首轨 `jobQuiet` | 通过 |
| `TriggerAbsent` | 违反，`jobQuiet` 到达 `done` | 违反，`jobQuiet` 到达 `done` |
| `TriggerAbsent \/ SilentJob`、`TriggerAbsent \/ JobBalance` | 违反，`jobQuiet` | 违反，`jobQuiet` |
| 独立入账诊断 `QuietInterestPosted` | 违反，`jobQuiet` | 通过 |

两版的 `jobQuiet` 都从第 5 日旧入息行承接 1030，截点装配后的输入为空。修复前受限侧没有计息期间，批次返回 `noNew`，账本仅保留旧入息 30。修复后生成第 7 日和第 8 日的期间，第 7 日到期新增正入息 21，批次返回 `saved`，账本入息合计 51。第 8 日期间的 10 尚未到期。独立诊断只检查命中触发后受限侧是否提交了一条截点后的到期正入息交易。 [触发谓词](focus/Trigger.tla) · [入账诊断](focus/Diagnostic.tla) · [冻结观察器](../../../v2/E3-05/observer/Observer.tla)

`jobQuiet` 的全量侧使用该抽象历史中的 1000 存款余额计第 5 至第 6 日，新增 20，受限侧则对承接的 1030 按两日计息并舍入为 21。修复后两侧余额分别为 1050 和 1051。全量侧的 `earned` 包含更早期间，应计累计仍为 60，受限侧的同期模型结果为 31。两项原断言的相等条件因此仍失败。对照表明冻结模型对静默期漏入账修复敏感，原规则在该有界模型中仍存在反例。
