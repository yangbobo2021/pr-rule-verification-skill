# E3-03 · PR-5102-R05 冻结模型历史对照

**判定 `missed`。** 历史用例是渐进式贷款完成等额摊销重排、未付费用已摊入新分期后，冲正一笔更早的还款。记录的后果是请求返回 HTTP 500 或 403，或保存后留下重复的分期编号。原模型的五项业务违例都未出现这些结果，无命中的原断言。

## 触发、结果与修复

- 修复前，付款调整经 `LoanTransactionsApiResource.java:351–365` 进入，`LoanAdjustmentServiceImpl.java:294–331` 冲正原付款并调用还款处理。调整目标存在时走重建，渐进式分支先重建分期，再重放有效交易。零额调整省略替代付款，之后保存分期并 flush 贷款。分期读回从仓储查询。需要可调整的有效还款、允许的日期和贷款状态，以及实际存续的重排收费关联。`LoanDownPaymentHandlerServiceImpl.java:131–167`、`LoanAdjustmentServiceImpl.java:217–226,413–435`、`LoanRepaymentScheduleService.java:54–60`。
- 修复前，`LoanInstallmentCharge` 同时引用贷款费用及具体分期，两个集合均启用孤儿删除。重建按编号复用分期时只清空分期端收费集合，移除计划行和重放丢弃旧重排、附加期时也未从费用端解绑。已加载或此前持久化的费用仍可能持有待删除的关联及其旧分期。修复在计划更新、重放移除及替换时清理双向关联，创建新的摊分映射时登记两端，并按贷款费用去重。这解释了历史现象的源码路径。具体 ORM flush、异常映射和数据库读回未执行，无法由静态差异确定某次调用的状态码。`src/` 中 `LoanCharge.java:136–137`、`LoanInstallmentCharge.java:40–47`、`LoanRepaymentScheduleInstallment.java:173–174,1172–1178`、`LoanScheduleComponent.java:38–76`、`AdvancedPaymentScheduleTransactionProcessor.java:232–235,4558–4562,4725–4749`。`control/` 中对应分期实体 1173–1185、1273–1311，计划组件 55–91，处理器 233–237、4694–4702、5032–5061。
- `observer/Observer.tla` 只读取冻结状态，要求冲正完成、冲正前重排仍有效且两个重排分期各有未付费用，同时要求原 `ExtraBalanceOnce` 为假。TLC 在第 25 个状态给出 `seed → book → reverse`。日 3 的重排后补记并冲正日 2 的 `BackPay`，原有日 2 的 `OriginalPay` 仍有效。冲正前后的日 4、6 分期各应收费用 1，日 8 附加期欠款为 0。冲正成功，重排保留，终态为本金 21、利息 3、费用 2，对照公式仅把利息算为 1，总额 26 对 24。该轨迹符合历史触发的金额投影，但冲正目标为重排后才登记的回溯付款，且结果只体现利息差。模型行缺少实体标识、分期编号和双向费用关联，映射只存到期日和金额。`Commit` 固定成功，付出与重建只提交行和相关汇总。`model/Model.tla:71–74,97–102,297–310,327–334,435–441,451–452,475–476`。[观察轨迹](observer/trace.json)

## 五项原违例的归因

| 原断言 | 判定 | 反例与历史证据 |
|---|---|---|
| `CorrectionAmount` | `unresolved` | 首例是补记后重排利息 3 对 1，本金相同。盲审追到关闭重算时的 EMI 已付利息差，具体产品参数与数值未验证。修复前后均保留 EMI 截点利息覆盖逻辑（处理器 4777–4784 对 5089–5096）。 |
| `CorrectionBalances` | `unresolved` | 同一补记历史和相同的利息差，总未付 22 对 20，差异在补记前已经存在于模型。 |
| `ExtraBalanceOnce` | `false_positive` | 首例额外带有费用 2，期末仅在两笔新分期各应收 1，尾期为空。补观察换成冲正触发后，原断言仍因同一利息公式失败。收费既未重复计入，模型也无分期编号可判重。 |
| `UndoLaterRejected` | `unresolved` | 日 4 普通付款后显式撤销日 3 重排成功。修复前校验只要求存在重排，服务挑选最近有效重排。修复后把冲正移到再生计划之前以处理费用减免，仍无拦截后来普通交易的守卫。属于另一条规则违例。`LoanReAgingValidator.java:207–219`、`LoanReAgingService.java` 修复前 169–188、修复后 169–189。 |
| `UndoLaterPreserves` | `unresolved` | 同一显式撤销移除有效重排并替换计划，未付总数仍是 20，分量从 19 本金加 1 利息变为 18 本金加 2 利息。与付款冲正的历史结果不同。 |

`ReversalAccepted` 的冻结检查遍历 34,140 个不同状态且全通过，`NoReversePoint` 证明模型可走到冲正后。该通过来自模型的成功提交路径。按到期日检查的分配和计划性质无法检验旧收费关联及持久化编号。盲审所载显式撤销和利息差可各自保留，历史用例仍漏检。
