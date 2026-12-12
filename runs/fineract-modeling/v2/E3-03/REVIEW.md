# PR-5102-R05 独立复核

**结论为 qualified。** 固定版本 `1252055d17f7505767477f8f6bf729f22c209fdc` 的源码支持四个模型反例所示的三类执行路径。模型在可重建的单笔放款、纯本金、单次重排和串行提交范围内有效。N+1 的到期下限、等额及 EMI 的完整适用历史仍需额外证据。冻结输入哈希与证据一致。类型检查穷尽 8,940 个生成状态、4,428 个不同状态，深度 11。17 个探针均有触发见证，25 项断言有 21 项通过、4 项违例。以下为源码与模型证据。

## 反例复核

- **`UndoLaterRejected`、`UndoLaterPreserves` 支持。** 首条轨迹在日 40 重排本金 150，日 45 还款 20，再发起撤销。校验仅查是否曾有重排，候选只在未冲正的重排中选择。REAGE 不适用还款类退款顺序检查。撤销事务重建原计划、冲正并保存重排，重放仍有效的还款，然后返回成功。模型中的未付 130 保留，日 45、55 的重排计划被原计划取代。见 `LoanReAgingValidator.java` 的 `validateUndoReAgeBusinessRules` 211–219 行，`LoanReAgingService.java` 的 `undoReAge` 169–203 行、`reverseReAgeTransaction` 和 `findLatestNonReversedReAgeTransaction` 226–239 行，`LoanChargeValidator.java` 105–116 行，`LoanTransaction.java` 688–692 行。
- **`UndoSameDayRejected` 支持。** 首条轨迹中重排和后来录入的还款生效日均为 40，业务提交日均为 42。两个普通事件先按生效日、再按提交日、最后按创建时间比较。可选严格递增的创建时间实现后序，时间戳相等时序不在该见证范围。无计息重算时，同生效日的还款仍可走最新路径。撤销仍执行上述流程。见 `ChangeOperation.java` 的 `compareTo` 195–238 行，`LoanTransactionService.java` 的 `isChronologicallyLatestRepaymentOrWaiver` 45–50 行，`LoanTransactionProcessingServiceImpl.java` 71–75 行。
- **`PayoffReverseReplaysAge` 支持。** 生效日 40 的重排为 150，随后补记生效日 20 的还款 150，由较早生效日进入全段重放。共同策略将重排金额更新为零，自动冲正复制项并提前退出。原记录由替换路径冲正，已冲正复制项不入有效表。零额冲正该还款时会再次重建，但读取的有效交易已没有 REAGE。纯本金初态回到原三期各 50，余额恢复 150。见 `LoanDownPaymentHandlerServiceImpl.java` 95–102、129–167 行，`AdvancedPaymentScheduleTransactionProcessor.java` 的 `handleReAgeWithCommonStrategy` 4374–4388 行、`createNewTransaction` 1633–1669 行，`LoanAdjustmentServiceImpl.java` 210–226、294–297、329–331 行，`ReprocessLoanTransactionsServiceImpl.java` 65–82、134–159、183–195 行，`LoanTransactionRepository.java` 408–429 行。样例采用普通单笔放款、无关联拒付、非提前结清命令及允许的业务日期。见 `LoanRefundValidator.java` 103–114 行和 `LoanTransactionWritePlatformServiceImpl.java` 329–358 行。

## 通过项及覆盖边界

| 检查 | 复核依据与结论 |
| --- | --- |
| InitialAge | 支持。活动渐进式贷款使用高级分配，正常放款后触发重放并写入模型。重排按首期与业务日的较早者定生效日，按参数处理并刷新保存记录。正常最近路径要求可取到已存模型。见 `LoanDisbursementWritePlatformServiceImpl.java` 486、511–520 行，`LoanTransactionProcessingServiceImpl.java` 114–125 行，`LoanReAgingValidator.java` 110–128、160–187 行，`LoanReAgingService.java` 104–115、206–223、242–284 行，`ReprocessLoanTransactionsServiceImpl.java` 92–107 行。 |
| BackAccepted、BackRecalculated、ReverseAccepted、ReverseRecalculated | 支持纯本金样例。日 20 的 30 先分配至原第二期，重排 150→120。冲正后排除该款，重排回到 150。原参数复制，分量变化触发替换，分量相同则可保留交易记录并刷新映射。见 `LoanAccountDomainServiceJpa.java` 216–280、1026–1029 行，`LoanAdjustmentServiceImpl.java` 210–226、277–331 行，`LoanTransaction.java` 318–335、568–576 行，`AdvancedPaymentScheduleTransactionProcessor.java` 1506–1524、1592–1628、2096–2105、2187–2223 行。 |
| PayoffConserved、PayoffReverseBalanceRestored | 支持。全额支付用尽纯本金，冲正后原还款失效，零额替代项不登记。见前述全额反例；恢复余额和恢复重排是两个独立结果。 |
| RepeatStable | 有条件。同业务日、原条款重建成功且历史保持等价时，诊断性重放有正式对应入口。见 `LoanRecalculationService.java` 的 `recalculate` 82–108 行、COB 锁检查 131–135 行及 `LoanScheduleService.java` 64–86 行。该结果不外推至直接从已变形分期重放、跨日、费用退款二次重放。 |
| UndoLatestAccepted、UndoLatestRestores、UndoLaterBalance、UndoMissingRejected | 支持有界单重排情形。最新时恢复剩余历史，较晚样例仅保余额，只有已冲正重排时找不到候选并抛错。见 `LoanReAgingService.java` 169–203、234–239 行。 |
| AdditionalAmount、AdditionalDate | 有条件。规则型拒付晚于末期时新建 N+1，同一个尾部附加期续记时只向后延。原还款 40、拒付累计 20 符合上限。到期日检查使用样例日期，并未普遍追踪重建前的持久化旧到期。见 `LoanTransactionWritePlatformServiceImpl.java` 474–510、531–544、931–943 行，`AdvancedPaymentScheduleTransactionProcessor.java` 的 `processCreditTransactionByCreditAllocationRule` 1260–1329 行。 |
| AbsorbedOnce、AbsorbedDue | 前者支持纯本金样例，后者有条件。搬迁先从原期扣未付本金，再以汇总额建立新期。日期检查使用仍带贷记标记的期次作替身，旧期保留日期不能独自说明所搬金额的所有新到期日。见处理器的 `liftOutstandingBalances` 4727–4732 行、`handleReAgeWithCommonStrategy` 4378–4407、4483–4521 行。 |
| MaturityUsesExisting | 支持无重算规则型拒付分支。无未来普通期或已有尾部附加期时，事件日等于最后到期日，直接认列在原末期。见处理器 1294–1329、1398–1411 行。 |
| CollisionDate、CommonAmounts、EmiLift、UnsupportedFails | 有条件。按期号匹配的常规辅助函数允许同日合并，较晚附加期保留并调整相邻期；共同策略的全额和到日利息输入及各分量摊销有源码分支；EMI 的模型外本金受差额与附加期未付额约束，且需实测利息、已结算金额和排程；有息默认关闭重算及免除策略确会抛异常。见处理器 3615–3662、3666–3715、3911–3925、4238–4300、4389–4407、4647–4710、4733–4783 行。四项探针只进入 `Model.tla` 254–294 行人工局部场景，Unsupported 的拒绝值直接赋予，未观察整笔异常回滚。 |

各算术断言用输入金额重算，但部分口径读取实现产出的有效标记。同日及较晚撤销的探针共享模型的历史分类，验证的是该分类下响应。N+1 探针的首个见证分别停在首次拒付和首次重排，其他重放由同一谓词覆盖，未逐分支给出触发见证。当前模型还省略了提前至原到期日内重排时的已付存根、多个重排、费用和利息完整历史、异步与并发、期限变更、重建返回空时的行为、主数据错误及读写失败回滚。已付存根见处理器 4419–4481 行，重建空结果见 `LoanScheduleService.java` 50–60 行。模型提交是单次事务的原子抽象，未据此推导并发隔离。持久化路径可在 `Loan.java` 308–314 行及 `LoanRepaymentScheduleService.java` 54–60、228–243、271–275 行核查，整机、数据库和 API 读回均未执行。
