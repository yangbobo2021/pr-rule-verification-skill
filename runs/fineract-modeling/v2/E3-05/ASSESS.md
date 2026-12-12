# PR-1933-R02 历史对照

**settled，`SilentJob`，选项 0。** `case.md` 所述 FINERACT-2869 的触发是截点模式下有正期初余额、整个待入账期间无新交易。修复前已冻结的 `SilentJob` 首轨 `jobNoRows` 在查询层排除了账户，受限端期初为 0，不能据此认定命中。补充观察同时要求 `SilentJob` 与 `JobBalance` 为假，从同一模型得到 `jobQuiet`。原模型、配置和检查表的 SHA-256 与冻结记录一致。 [原首轨](evidence/SilentJob/trace.json) · [观察谓词](observer/Observer.tla) · [TLC 轨迹](observer/trace.json)

`jobQuiet` 的初始账本只有第 2 日存款 1000 和第 5 日既有入息 30，截点为第 5 日。受限侧入选并承接 1030，在没有后续交易的期间产生零个计息期间，状态为 `noNew`，账本仍只有原入息 30。全量侧在第 7 日新增正入息 20，累计入息到 50，余额到 1050。观察器只筛现有状态，TLC 返回 12。初态中的旧入息、日期与金额由模型预置，轨迹证明有界模型中的同因漏入账，金额与期间长度只代表抽象示例。 [模型](model/Model.tla) · [观察日志](observer/tlc.log)

## 源码因果、可达性与补丁

- 截点模式下 SQL 按 `transaction_date >= interest_posted_till_date` 保留截点当日的有效入息，并要求截点至少早于当前业务日一天。组装器从该行读取运行余额、保留上一笔交易引用并移除已消费的行。正余额和空 DTO 因此可同时到达计息服务。此前有存款且尚未形成截点时，调度可从激活日起读取交易、计算到期入息。摘要将新的有效入息日期设为截点，批写同时落账，随后一个静默期的运行可再读取这条旧入息。 [读端 244–263、352–355](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java#L244) · [组装器 390–413](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountAssembler.java#L390) · [摘要 203–223](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountSummaryData.java#L203)
- 服务从截点起算。DTO 行为空时，`retrieveLastTransaction` 使用组装器保留的旧入息，`calculateInterestUsing` 仍取其运行余额。普通非拆分分支传入空列表，旧 `appendPostingPeriodIfAny` 立即返回，跳过创建整个期间。入账循环因此看不到应入账期，只有该账户时，批写按无新增交易提前返回。 [修复前计息 62–109、201–225、276–283、309–341、462–465](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L201) · [批写 209–220、238–274](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsSchedularInterestPoster.java#L209)
- 对照文件让普通分支传入 `true`，有非零期初余额时允许空列表进入 `PostingPeriod.createFromDTO`。无流水覆盖时，后者用期初余额填充期间日余额，恢复后续计息和到期生成入息的路径。透支拆分分支仍传 `false`，SQL 入选条件也在本补丁之外。 [修复差异](https://github.com/apache/fineract/commit/2832071a07e3d7b1c5b3fd9299289b7191e8f41b) · [实际对照文件 209–233、329–349](https://github.com/apache/fineract/blob/2832071a07e3d7b1c5b3fd9299289b7191e8f41b/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L209) · [期间回退 214–239](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/PostingPeriod.java#L214)
- 运行时需有效旧入息、截点晚于激活日、正有效利率、余额满足计息门槛、待入账期间已到期且舍入后金额非零。月度入账的可达路径是首月有存款并于次月初成功入息，次月无活动，第三月初调度仍可读到截点标记。本轨还限定普通非透支拆分并无 GL 映射触发账务约束，修复后写入需要版本更新成功。这里仅做源码对照与 TLC 检查，未运行真实服务、数据库或补丁后的集成测试。 [期间生成](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsHelper.java#L50) · [金额和日期门槛](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L82) · [GL 与 CAS](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsSchedularInterestPoster.java#L125)

## 其余 23 项原违例

没有待确认选项。表中 `unresolved` 包含可由源码支持、但属于其他机制的差异，以及仍缺生产前提的轨迹。未失败的 9 项不计入违例，其中盲审指出 `ReplacementLinks` 的双端引用建模有误。 [独立盲审](REVIEW.md) · [冻结检查结果](evidence/results.json)

| 原断言 | 归因 | 首轨与证据限制 |
| --- | --- | --- |
| `JobBalance` | `same_case` | 首轨同样因 SQL 漏选。补充轨迹同时违反此断言，显示漏入息直接传到累计和余额。 |
| `Allowed` | `unresolved` | `strictWithdraw` 的实体窗口以截点后 30 验资，旧本金缺失使取 50 误拒。 |
| `EndBalance`、`AvailableBalance`、`RunningBalance`、`Totals`、`HistoryCarry` | `unresolved` | `strictDeposit` 的实体窗口零期初导致余额、流水和存款累计分流。可用余额首轨没有冻结，累计首轨只支持存款列。 |
| `QuietEntity` | `unresolved` | `justNoWindows` 是实体路径，期初已为 0。预置无旧入息却有截点，实际形成该历史还需前一次同批有新增等条件。 |
| `Accrued` | `unresolved` | `pivotDate` 实体日余额承接 1000，独立计息期初却为 0。 |
| `RetroPost`、`Entry` | `unresolved` | `unchangedPost` 是回溯重算分流并冲正旧入息，真实同额历史、舍入及分录重数仍待核对。 |
| `WithdrawalFee` | `unresolved` | `fixedFee` 扣费后限制摘要重算漏计提款费，余额回增。 |
| `Rejected`、`FeeFunding` | `unresolved` | `spentFeeEvadesLimit` 的免费次数已用完，费用绕过限制验资。轨迹观察到错误接受，无限制侧拒绝回滚。 |
| `FeeTier` | `unresolved` | `spentAllowance` 的费用也绕过限制列表及会计桥，费用行的实际级联写入待查。 |
| `ExplicitReverse` | `unresolved` | `reverseBase` 有旧行冲正及凭证，失败的期末余额来自实体截点前本金丢失。 |
| `ZeroReversal` | `unresolved` | `jobReverseFlag` 的调度 DTO 漏读冲正标志，落账仍需有新增且批事务成功。 |
| `JointCommits` | `unresolved` | `pairPivot` 的串行截点余额丢失，使另一笔提款误拒。轨迹仅一笔成功。 |
| `JobTaxOnce` | `unresolved` | `jobCarryTax` 的旧税重复累计有源码依据，轨迹中累计 29 依赖真实 DTO 无法创建的新税。 |
| `JobTaxDetails` | `false_positive` | `jobCarryTax` 新税缺明细的首轨不可达。真实调度 DTO 税组关联为空，上游已拦住新预扣税。 |
| `JobGL` | `unresolved` | `jobMapPresent` 有非零新增并在选定映射下因分录科目为空回滚，失效发生在写账环节。 |
| `JobFirst` | `unresolved` | `jobFirstThenDeposit` 在调度已成功后由普通存款的实体截点重算丢本金。 |
| `CarryOrder` | `unresolved` | `carryIdOrder` 依赖同日创建顺序与 ID 反排，生产历史尚未证明这一前提。 |
