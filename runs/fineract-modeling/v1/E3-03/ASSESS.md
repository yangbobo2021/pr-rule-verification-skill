# E3-03 冻结后历史对照

**判定为 `missed`。** 历史记录要求在渐进式贷款用等额摊分 Re-Age 将未付费用分配到替换分期后，冲正较早的还款应成功并恢复有效还款计划。记录中的失败表现为冲正被拒绝或报错，或者计划留下重复期号。冻结模型的三个原违例均未出现这些结果。

## 生产代码对照

- 修复前，`LoanAdjustmentServiceImpl.adjustExistingTransaction`（294–331 行）冲正原还款并把旧交易交给后续处理。`LoanDownPaymentHandlerServiceImpl`（136–167 行）因有调整对象进入计划重建和重放。`AdvancedPaymentScheduleTransactionProcessor`（4280、4409、4485–4513、4558–4562 行）按未付费用均分，并为替换分期生成费用明细。重建时，`LoanScheduleComponent`（38–62 行）按期号重用或删除分期，`LoanRepaymentScheduleInstallment.copyFrom`（1172–1189 行）清理分期侧费用，重放还会直接删旧重排期及 N+1（处理器 232–235 行）。分期和贷款费用各有可级联删除的费用明细集合（`LoanRepaymentScheduleInstallment` 173 行，`LoanCharge` 168–172 行）。旧明细在被替换后仍可能通过贷款费用保留，因而保存冲正结果时可以失败或留下旧分期。该因果链来自修复前源码与包内历史记录，具体错误和持久化结果取决于实际保存在两侧的关联、分期重用与事务提交。
- `control/` 在重建、重放和替换分期时调用 `removeInstallmentCharges` 或 `detachFromLoanCharges`，从贷款费用侧同步摘除旧明细，并把重建后的明细加入两侧（`LoanScheduleComponent` 55–85 行、`LoanRepaymentScheduleInstallment` 1173–1196、1285–1311 行、处理器 236–237、4656、4695–4702 行）。修复前后的差异支持上述原因。这里做了静态源码对照，未执行服务、数据库提交或分期读回，无法独立复现具体状态码和重复期号。

## 原违例归因

| 原断言 | 已有轨迹与归因 |
| --- | --- |
| `RestoreZeroRule` | `unresolved`。第 3 天 Re-Amortize 把未付本金改为 `[0,6,6]`，之后补记第 2 天还款 4，重摊归零并自动冲正。再冲正该款后计划为 `[4,4,4]`。盲审和修复前源码支持零额替代不保存、重放排除旧冲正重摊，历史补丁未改变这条无费用重摊路径。 [原轨迹](evidence/RestoreZeroRule/trace.json) |
| `UndoAgeLaterRule` | `unresolved`。第 3 天 Re-Age、第 10 天还款 1，显式撤销 Re-Age 仍成功，期日从 `[2,3,4,5]` 变成 `[2,4,6]`，未付总额仍为 11。盲审验证了撤销只在 Re-Age 中选最近一条。修复后 `LoanReAgingService`（177–188 行）将冲正重排提前到重建之前，仍无后续普通还款拦截。 [原轨迹](evidence/UndoAgeLaterRule/trace.json) |
| `UndoAmortLaterRule` | `unresolved`。第 3 天 Re-Amortize、第 10 天还款 1，显式撤销重摊仍成功，未付本金从 `[0,5,6]` 变为 `[3,4,4]`。盲审核实撤销验证仅筛选有效重摊，修复差异未触及这一入口。 [原轨迹](evidence/UndoAmortLaterRule/trace.json) |

最接近的 [费用冲正触发见证](evidence/FeeRestoredUnreached/trace.json) 在第 3 天 Re-Age 后补记第 2 天还款 5，再冲正补记款。第 8 天单个 N+1 的未付费用从 1 正常恢复到 2。`ReverseRule` 和 `FeeRestoredRule` 的原检查均完成搜索并通过。`ReverseBack` 只冲正重排后补记的 `Back`，`Fee`、`AgeBuild` 和 `Replay` 只处理固定到期的单笔费用与纯金额重建。`Number` 为 Re-Age 分期顺序编号，模型没有旧费用明细关联、冲正失败或持久化留下重复期号的结果。观察谓词只能筛选已有结果，因此未增加观察器。
