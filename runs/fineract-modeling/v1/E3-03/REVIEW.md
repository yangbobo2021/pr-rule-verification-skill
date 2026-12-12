# PR-5102-R05 独立源码复核

**结论为 qualified。** 冻结源码支持三条 TLC 业务反例。两个显式撤销入口均可在存在更晚普通还款时撤销重排。Re-Amortize 因回溯还款归零并自动冲正后，再冲正该还款也不会恢复原重摊。通过项支持选定的无息、单次放款、指定纵向分配规则下的金额和日期计算。分期级分配、零额交易读回及持久化后的重复重放仍有证据缺口。

## 初始条件与执行边界

- `LoanDisbursementWritePlatformServiceImpl.disburseLoan`（473–487、511–521 行）重建放款计划、重放渐进式交易并进入放款状态。`ReprocessLoanTransactionsServiceImpl.processLatestTransaction`（93–107 行）要求有已保存模型，放款的全量重放经 `LoanTransactionProcessingServiceImpl.reprocessLoanTransactions`（113–126 行）在可写事务保存模型。第 3 天时首期逾期且仍有未来期，满足 `LoanReAmortizationValidator.validateReAmortizeBusinessRules`（87–112、156–163 行）。`LoanReAgingValidator.validateReAgeRequest/validateReAgeBusinessRules`（109–128、152–187 行）允许活动渐进式贷款在到期前按日重排。费用可由 `LoanChargeAddUpdateWritePlatformService.addLoanCharge`（154–165 行）和 `LoanChargeService.addLoanCharge`（237–253 行）在前序还款之前入账。假定许可的日历日期、正常活动客户、无互斥命令和放款成功，金额用租户 HALF_UP、零位小数及无金额倍数配置。
- `LoanTransactionsApiResource`（621–628、745–767 行）分派重排、撤销及交易调整。`LoanAccountDomainServiceJpa.makeRepayment`（218–280、1026–1029 行）先验证后处理并保存。渐进式贷款通过 `LoanTransactionValidatorImpl.validateActivityNotBeforeLastTransactionDate`（756–760 行），`LoanTransactionRepository.findLastTransactionDateForReprocessing`（123–143 行）又把有效重排纳入日期比较，因此第 2 天付款走 `LoanDownPaymentHandlerServiceImpl.handleRepaymentOrRecoveryOrWaiverTransaction`（95–102、136–167 行）的重建分支。普通日 10 付款走最新交易增量分配。
- `LoanScheduleService.regenerateRepaymentSchedule`（50–61 行）和 `LoanScheduleComponent.updateLoanSchedule`（38–62 行）从原条款恢复分期。`LoanTransactionService.retrieveListOfTransactionsForReprocessing`（40–57 行）仅选有效交易。`ChangeOperation.getEffectiveDate/compareTo`（143–160、193–238 行）按生效日为主排序。`AdvancedPaymentScheduleTransactionProcessor.reprocessProgressiveLoanTransactions`（218–298 行）重建并重放分期和费用。`ReprocessLoanTransactionsServiceImpl.reprocessTransactionsAndFetchChangedTransactions/handleChangedDetail`（134–159、183–196 行）保存有效替换、刷新摘要。`Loan`（308–314 行）级联保存分期及交易。计划和交易读回分别经 `LoanRepaymentScheduleService.findLoanScheduleData`（54–60 行）与 `LoanTransactionDataReadServiceImpl.retrieveLoanTransaction(s)`（59–89、96–104 行）。以上是源码路径，未实际执行服务或提交数据库事务。

## 逐项结论

| 检查 | 结论及源码依据 |
| --- | --- |
| BackAgeRule | **部分支持，TLC 通过。** `LoanTransaction.copyTransactionProperties`（318–333 行）保留原参数。`AdvancedPaymentScheduleTransactionProcessor.handleReAgeWithCommonStrategy`（4364–4387、4414–4521 行）重算本金、存根和到期日。日 2 补 1 使重排本金由 12 变 11。断言覆盖付款组件合计，未比较最终分期级映射。 |
| BackAmortRule | **部分支持，TLC 通过。** `AdvancedPaymentScheduleTransactionProcessor.reamortizationOnNonInterestBearingLoan`（887–935 行）按仍到期的本金重摊且末期补尾差。日 2 补 1 后重摊 3，未来两期未付 6、5。分期级交易分配仍未验证。 |
| BackZeroRule | **部分支持，TLC 通过。** 日 2 补 4 后计算副本为零并自动冲正，旧交易由 `AdvancedPaymentScheduleTransactionProcessor.reamortizationOnNonInterestBearingLoan/createNewTransaction`（906–914、1654–1669 行）冲正。持久层仅保存未冲正替换（`ReprocessLoanTransactionsServiceImpl` 134–140、183–193 行）。模型槽中的零是计算结果，原 ID 的历史金额依旧为 4，明细查询可读回旧金额与冲正状态。 |
| ReverseRule | **部分支持，TLC 通过。** `LoanTransactionWritePlatformServiceImpl.adjustLoanTransaction`（370–376、428–432 行）提交零额调整，`LoanAdjustmentServiceImpl.adjustExistingTransaction`（294–297、329–331 行）标记冲正并触发重放。零额替代付款不保存（217–226 行）。日 2 付款 1 冲正后，仍有效 Re-Age 的计算金额由 11 回到 12。最终映射未核对。 |
| RestoreZeroRule | **反例成立，TLC 违反。** 重摊 4 → 日 2 补 4 → 冲正该付款。零额副本不会作为有效交易保存，旧重摊已经冲正，`LoanTransactionService.retrieveListOfTransactionsForReprocessing`（40–57 行）无法选到它，也没有恢复步骤。结果为原三期各欠 4，缺少按原参数恢复的 0、6、6。规则把补记前已生效的重排纳入冲正后的恢复义务。 |
| ReplayRule | **部分支持，TLC 通过。** `ProgressiveLoanModelRecalculationService.getRecalculatedModel`（49–66 行）确实按条款和有效交易重建，但属于只读事务且只返回模型。探针实际执行了两次重放，首条见证没有付款或费用，且计数器不绑定历史。固定输入的值相等没有验证保存、换代和重新装载后仍然相等。 |
| FeeMergeRule | **部分支持，TLC 通过。** `SingleLoanChargeRepaymentScheduleProcessingWrapper.reprocess/addChargeOnlyRepaymentInstallmentIfRequired`（41–57、127–149、235–259 行）重建指定到期平费。`AdvancedPaymentScheduleTransactionProcessor.insertOrReplaceRelatedInstallment/mergeReAgedInstallment`（3615–3657 行）按期号匹配，只在新日期不早于原日期时合并。首条见证费用 2 原额保留、日期同为日 8，未从该费用中收款。 |
| FeeSplitRule | **部分支持，TLC 通过。** 同一方法（3643–3653 行）遇原附加期更晚时保留该期并移号，3911–3925 行按日期重排。首条见证最后正常期为日 6，日 8 附加期仍欠 2。判据只为三期等号冲突场景设探针，并以重排仍有效为前提。 |
| FeeRestoredRule | **部分支持，TLC 通过。** `AdvancedPaymentScheduleTransactionProcessor.reprocessProgressiveLoanTransactions`（225–239、275–288 行）清已付、重建费用并按有效历史重新分配。见证日 2 补 5 实付本金 4、费用 1，冲正后日 8 附加期未付费用 1 → 2。该见证覆盖已付金额，未验证费用关联和合并场景的同类见证。 |
| UndoAgeLatestRule | **部分支持，TLC 通过。** `LoanReAgingService.undoReAge`（169–188 行）重建计划、冲正及保存重排、重放剩余交易。见证只有放款和一次重排，恢复三期各欠 4。断言未对最终付款分期关联做独立比对。 |
| UndoAmortLatestRule | **部分支持，TLC 通过。** `LoanReAmortizationService.undoReAmortize/reverseReAmortizeTransaction`（117–129、176–183 行）重建、冲正、重放并保存。见证恢复三期各欠 4。单重排范围成立，多条候选的选取未检验。 |
| UndoAgeLaterRule | **反例成立，TLC 违反。** `LoanReAgingValidator.validateUndoReAgeBusinessRules`（207–219 行）只要求曾有 Re-Age。`LoanReAgingService.findLatestNonReversedReAgeTransaction`（234–239 行）仅在该类型中找最新，随后直接撤销。日 3 重排、日 10 还 1 后，现行分期到期日 2、3、4、5 与未付本金 0、0、5、6 可变为原日 2、4、6 与 3、4、4，未付总额 11 掩盖了计划变更。 |
| UndoAmortLaterRule | **反例成立，TLC 违反。** `LoanReAmortizationValidator.findAndValidateReAmortizeTransactionForUndo`（166–177 行）对未冲正同类型用 `findAny`，没有比较后续还款。`LoanChargeValidator.validateRepaymentTypeTransactionNotBeforeAChargeRefund`（105–116 行）只拦类还款之后的费用退款，两种重排均不属该类（`LoanTransaction.isRepaymentLikeType` 688–692 行）。日 10 还 1 后仍可撤销，三期未付本金 0、5、6 变成 3、4、4。 |

## 证据及遗漏

- 冻结模型三份输入的哈希与 `evidence/results.json` 一致。类型与十项通过搜索均生成 39,067 个状态，其中 14,947 个不同状态，队列清空。十三份探针都有具体动作见证，三份失败轨迹均有四个状态。探针报告的是有界可达性。撤销谓词只在已执行撤销后的状态区分前置较晚付款，有助于定位本版违规，但若实现正确拒绝，仍需能观测拒绝的独立尝试事件。
- `Model.tla` 256–310 行用原始金额和独立余额公式，基础余额判据具有一定独立性。然而有效输入部分取自结果账本，可能掩盖其他有效付款被误丢弃的情况。分配只检查 `seen` 的本金和费用合计。一个本范围内可区分的路径是无费用时日 2 补 5，4 进首期、1 进原第二期。源码把该 1 的已收本金移到日 3 存根（处理器 4419–4425、4454–4480 行），而映射持有的是分期实体（`LoanTransactionToRepaymentScheduleMapping` 40–48 行），原分期实体可沿 3634–3657 行改用作新重排期。共同策略没有展示把这条映射转到存根的动作。需按实体 ID、日付和分项对照，金额合计可在指向不一致时仍通过。
- 重放费用始终按给定的早提交时间入列。未检验在重排之后录入费用、多个费用与分期关联、费用退款、计息和不同分配策略。同日交易的提交时间、多个重排的目标选取、旧 ID 和换代关系也未验证。模型按顺序原子提交，未检验并发、回滚和实际租户环境。
