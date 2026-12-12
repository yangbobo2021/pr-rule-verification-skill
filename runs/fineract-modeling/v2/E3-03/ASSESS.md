# PR-5102-R05 历史对照

**`missed`。** E3-03（FINERACT-3343，修复 #7076）的触发是渐进式贷款用等额摊销把未付费用分配到替代分期后，冲正较早的还款。记录的结果为冲正请求返回 HTTP 500 或 403，或重建后出现重复期号。冻结模型的四条业务反例均未见这些结果。模型输入哈希与 `evidence/results.json` 相符。盲审的 `qualified` 结论适用于其纯本金等有界场景，四条反例在这次对照中均归为 `unresolved`，即与历史案例有区别的规则差异。

| 原断言 | 原反例与归因 |
| --- | --- |
| `PayoffReverseReplaysAge` | 日 40 生效的 150 重排提交后，补记日 20 生效的全额本金还款。重放算出零额并自动冲正重排。随后还款冲正成功，余额恢复为 150，恢复到日 10、20、30 的原三期，重排仍失效。旧版处理器 `handleReAgeWithCommonStrategy` 4378–4388 行与 `ReprocessLoanTransactionsServiceImpl` 134–159、183–195 行支持零额冲正及过滤路径。对照版处理器 4511–4521 行仍保留零额冲正。无未付费用、旧分期费用关联、请求失败或重复期号。证据 `evidence/PayoffReverseReplaysAge/trace.json`。 |
| `UndoLaterRejected` | 日 40 重排后有日 45 的普通还款，显式撤销重排却成功。旧版 `LoanReAgingValidator` 211–219 行和 `LoanReAgingService` 169–188、226–239 行支持该路径。对照版服务 169–190 行将冲正移到重建计划之前，仍无较晚普通交易守卫。证据 `evidence/UndoLaterRejected/trace.json`。 |
| `UndoSameDayRejected` | 重排和普通还款均为日 40 生效、日 42 提交。后录的还款可由严格较晚的创建时间形成后序，显式撤销重排仍成功。依赖 `ChangeOperation.compareTo` 195–238 行及上述撤销路径。证据 `evidence/UndoSameDayRejected/trace.json`。 |
| `UndoLaterPreserves` | 与 `UndoLaterRejected` 为同一撤销路径，撤销后原三期取代重排计划，未付总额仍为 130。证据 `evidence/UndoLaterPreserves/trace.json`。 |

旧版 `LoanAdjustmentServiceImpl` 294–297、329–331 行先冲正还款，再把原交易传给 `LoanDownPaymentHandlerServiceImpl`。后者 136–140、161–167 行因存在被调整交易而进入渐进式计划重建和全段重放。等额策略可搬迁费用并按新期建立 `LoanInstallmentCharge`（旧版 `AdvancedPaymentScheduleTransactionProcessor` 3688–3715、4409–4412、4558–4561、4745–4756 行）。该实体同时指向贷款费用和分期，两方集合都启用孤儿删除（`LoanInstallmentCharge` 40–47 行、`LoanCharge` 136–137 行、`LoanRepaymentScheduleInstallment` 173–174 行）。旧版在重用或移除分期时直接清空分期侧费用集合或移除分期，费用侧仍可持有旧对象（`LoanRepaymentScheduleInstallment` 1172–1177 行、`LoanScheduleComponent` 39–76 行、处理器 232–235 行）。对照版在替换和移除时同步解除费用侧关联，在建新映射时写入双方（`LoanRepaymentScheduleInstallment` 1173–1184、1290–1311 行、`LoanScheduleComponent` 83–90 行、处理器 4695–4702 行）。旧对象随持久化级联导致失败或保留分期的解释与历史材料吻合，具体 HTTP 映射、提交与读回没有真实服务运行证据。

`Model.tla` 200–227、299–319 行表明，可冲正的 `back` 必须在重排后才录入，重排前可录入的 `anchor` 无冲正事件。交易主路径固定为 `default`，`commonFull` / `commonPayable` 只计算孤立的费罚摊销输入（257–265、278–294 行）。冻结状态没有分期实体号、费用关联、持久化失败结果，更具体的只读观察无法补齐这些状态或触发条件。普通部分还款冲正可达且成功（`evidence/UnreachedReverse/trace.json`），其通过结果也无法覆盖历史费用场景。
