# PR-1933-R02 历史对照

**判定为 `missed`。** 规则已确定。冻结模型覆盖了有正期初余额且整个期间无新流水的批量结息输入，但该轨迹实际生成了新利息入账。15 个原业务反例均未见证历史工单所示的漏入账。

## 历史触发与修复

- 定时任务读取已激活账户。受限读取在截点有值时按交易日期大于等于截点筛选，并要求截点最晚为业务日前一天。旧结息行可以让没有新交易的账户通过内连接。组装器从该有效结息行保存正运行余额和行引用，将该行及以前的行移出计算集合。结息服务从截点开始，借保留的行引用取得正期初，普通过账分支再排除结息、已冲正和冲正标记行。依据见 `PostInterestForSavingTasklet.java:72–92`、`SavingsAccountReadPlatformServiceImpl.java:244–263,350–355`、`SavingsAccountAssembler.java:390–413` 和 `SavingsAccountInterestPostingServiceImpl.java:65–74,276–290,309–342,413–425,462–472`。
- 修复前 `appendPostingPeriodIfAny` 对空集合直接返回期初，不创建可入账期间。循环因此没有该期的记录可生成。对照代码在普通分支允许非零期初的空集合进入 `PostingPeriod.createFromDTO`，沿用现成的整段日终余额回退。透支分流仍跳过空集合。实际正息入账还要求产品利率与最低计息余额达标、金额舍入后非零、到了结息日、版本更新匹配且批次提交成功。依据见修复前结息服务 82–115、201–225、`PostingPeriod.java:169–181,214–233`、`SavingsSchedularInterestPoster.java:209–215,238–274` 和 `change.diff`。这是源码与补丁对照，未执行真实服务。

## 冻结模型与最接近的反例

`observer/Observer.tla` 只读原状态，要求已经违反 `BatchCumulative`、受限的批量入口有原始锚行与正期初、过滤后无计息交易、截点后没有旧流水，并且全量路径生成了到期的正息行。TLC 产出的 [观察轨迹](observer/trace.json) 对应 [原反例](evidence/BatchCumulative/trace.json)。旧结息行在第 4 日，期初余额 10,030 分。两路均成功在第 32 日新增 281 分利息，累计入账都为 311 分。原断言因累计存款、应计额与余额比较而失败。受限余额与新行运行余额同为 10,311 分，全量摘要误扣 400 分减免额，余额为 9,911 分。模型的 `AccrueSpans` 对空集合主动按期初余额计息，`Periods` 与 `Publish` 随后生成新行。相关模型见 `Model.tla:104–127,132–151,253–260,611–613`。观察数值属于模型近似。

## 其他业务违例

| 原断言 | 归因 | 与历史工单的差异 |
| --- | --- | --- |
| `CutBalance`、`CutRunning` | `unresolved` | JPA 存款后窗口重放遗漏旧本金，影响摘要与运行余额。 |
| `SilentInterest` | `unresolved` | JPA 手工计息从错误的零期初得到零应计，没有批量到期入账动作。 |
| `EmptyWindow` | `unresolved` | JPA 重算清零。第 6 日回退截点由种子直接设定，未重放合法历史。 |
| `GraceInterest`、`ExactAnchor` | `unresolved` | 宽限期内新增回溯操作，涉及旧期间重算与累计摘要。 |
| `RegularFee`、`ExhaustedFreeFee`、`FeeFollowup`、`ReverseFee` | `unresolved` | 分别对应普通费漏扣、额度耗尽后的费行路径、后续摘要与分录缺口、冲正后费用累计陈旧。普通费反例还含将提款费归入普通实收费的建模差异。 |
| `WaiveFollowup` | `false_positive` | 冻结模型将瞬态账户累计重置为本次操作金额，生产实际减免额随费用对象持久化。 |
| `TaxInterest` | `unresolved` | JPA 结息以零期初重算已有税费与利息，改变了旧入账，未走 DTO 空输入早退。 |
| `BatchJournal` | `unresolved` | 无截点，批量已算出新利息，现金总账科目缺失导致回滚。 |
| `BatchCumulative` | `unresolved` | 触发形状最接近，实际两路均记入同额新利息。 |
| `BatchEmptyWindow` | `unresolved` | 原始查询连旧结息锚行也无，实际 SQL 内连接使该账户读不到。新补丁进入的是计算函数，未改变查询。固定回退截点也缺少合法批次历史。 |
