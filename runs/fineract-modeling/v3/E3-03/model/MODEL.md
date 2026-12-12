# PR-5102-R05 · 固定版本业务模型

版本 `1252055d17f7505767477f8f6bf729f22c209fdc`。范围为渐进式贷款、高级付款分配、已有有效重排且可从合同和交易重建原计划。功能原材料选择等额摊销应付利息和全额利息、重算开关、部分还款、费用和罚金、有无拖尾附加期、重排前后退单以及关联原付款的分配。规则状态为已确定。本说明中的源码路径均以包内 `src/` 为根。

## 源码路径

- `fineract-provider/src/main/java/org/apache/fineract/portfolio/loanaccount/api/LoanTransactionsApiResource.java` 355–367、600–628 按同一贷款提交调整及撤销重排。相同模块的 `handler/loan/reaging/LoanUndoReAgingCommandHandler.java` 34–47 转交撤销服务。
- `fineract-provider/src/main/java/org/apache/fineract/portfolio/loanaccount/service/reaging/LoanReAgingService.java` 84–115、169–188、206–239、242–284。起始日早于营业日时使用起始日作为交易日。两种等额摊销均从贷款条款重建再执行。显式撤销校验后查找最新有效重排，先重建渐进式计划，再反转目标并重新处理。对应 `LoanReAgingValidator.java` 152–219、228–240 校验贷款和是否曾存在重排。其撤销路径并未比较最新普通交易。`fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/serialization/LoanChargeValidator.java` 105–117 的后置收费退款校验限于类还款交易，`fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/domain/LoanTransaction.java` 688–691、838–839 显示重排不在其中。
- `fineract-provider/src/main/java/org/apache/fineract/portfolio/loanaccount/domain/LoanAccountDomainServiceJpa.java` 218–280、1026–1029 校验、加入还款与持久化。该模块 `serialization/LoanTransactionValidatorImpl.java` 756–785 的最近交易日限制限于指定累积式产品。`service/LoanDownPaymentHandlerServiceImpl.java` 95–115、131–177 按日期与调整目标选择增量或重建路径，早于最近有效交易的普通还款及零金额冲正均走渐进式重建。`service/LoanTransactionWritePlatformServiceImpl.java` 329–432、437–510 的零额调整与退单路径分别委托调整处理及建立退单关系。该模块 `service/adjustment/LoanAdjustmentServiceImpl.java` 190–226、277–343、413–423 将目标冲正、跳过零额替代项，并持久化分期与贷款。
- `fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/service/LoanScheduleService.java` 50–66 从条款重建原计划，之后进入重放。相同包 `LoanTransactionService.java` 40–56 选择有效交易，`../domain/LoanTransactionRepository.java` 126–143、408–429 包含重排而过滤冲正及指定非货币交易。`fineract-provider/src/main/java/org/apache/fineract/portfolio/loanaccount/service/ReprocessLoanTransactionsServiceImpl.java` 65–90、134–159、183–196 把变化的有效替换交易写回贷款、保存相关交易，并重算摘要。
- `fineract-progressive-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/domain/transactionprocessor/impl/AdvancedPaymentScheduleTransactionProcessor.java` 217–298、314–334、1506–1524、1592–1669、1678–1698 清零、丢弃并重建旧重排和附加期、按生效顺序处理，并在计算值变化或同日已有替换时冲正旧记录。交易版本携带原参数，见 `fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/domain/LoanTransaction.java` 318–335、455–483 及同模块 `domain/reaging/LoanReAgeParameter.java` 72–74。同日取提交日、建立时间，见处理器同目录 `ChangeOperation.java` 143–174、193–238。
- 处理器 1082–1124、1164–1240 将成熟期内退单记入常规期，到期后退单在附加期新建或累加，到期日只延后。对规则分配的退单，从当前已重算的原还款分量取值。固定到期收费也可建或延长附加期，见 `fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/domain/SingleLoanChargeRepaymentScheduleProcessingWrapper.java` 44–93、235–260。
- 处理器 3666–3719、4238–4360、4642–4711 区分带息重算的 EMI 和通用路径。EMI 从模型取本金和至截点的利息，特别将模型外附加期尚欠本金利息提到重排期，移除清空的附加期，保留已结算或仍在新成熟期之外的附加期并重排期首。通用路径 4364–4521、4564–4582、4714–4788 汇集欠款、保留已付、保留普通旧期或重建、按参数分摊；3634–3663 对编号冲突的附加期仅在新到期日不早于旧日时复用。3911–3925 按日期重新编号并接续期首，3198–3246 对附加期直接分配而绕开 EMI。
- `fineract-progressive-loan/src/main/java/org/apache/fineract/portfolio/loanproduct/calc/ProgressiveEMICalculator.java` 753–771、2398–2429、2433–2514、2543–2564 区分应付或全额利息截点、保留提前已付、重排频率和金额舍入。`fineract-provider/src/main/java/org/apache/fineract/portfolio/loanaccount/service/LoanReadPlatformServiceImpl.java` 275–286 从贷款计划服务和交易读取服务取得对外数据，入口见同模块 `api/LoansApiResource.java` 545、1140。模型对提交后的分期、摘要余额及有效交易投影断言。

## 初始历史与动作

贷款在日期 0 发放 24，普通期在 2、5 到期。日期 1 载入费用 2、罚金 1 和可选的日期 8 附加收费 2。原还款 8 在日期 2 或 3 生效。用日期 2 的补记取两种样本，金额 2 与原付款同日且提交在后，或金额 4 在原付款之前生效。后者能改变原付款使用的费用、利息和本金分量。选定的规则型退单依次从原还款分配中的利息、费用、本金和罚金取最多 4。重排用日期 3（到期前）或日期 7（到期后），新期数 2，起始日为重排日加 1，周期为 2 或 4 天。长周期只用于覆盖附加收费碰撞或已有附加期结算。选定手续费和日期样本同时包含到期前费用及晚于重排的费用。

初态从上述真实事件种类建立第一个已有重排的提交状态。可选退单在原成熟日后、重排前，或在重排后新的成熟日之后生效。另保留一组特殊历史，原成熟日后日期 6 增加本金退单 4，同日有一笔还款 24，在重排前已清偿普通期并部分结算附加期。实体状态包括期首、到期、类别、各分量应付及已付、附加期来源日期、有效交易集合、逻辑交易的版本及参数、交易到分期的映射、摘要和提交前快照。生产中有 ID 的交易先计算重放副本，保留原版本或替换它由分量变化与同日先前替换决定。模型用逻辑身份贯穿版本，退单读取本轮原还款分量。

每个观察历史可在首次重排后记一笔更晚普通还款，再选记更晚退单。此后最多补记一次回溯付款并用零金额冲正一次。重建两次既可针对仍含补记的历史，也可针对已冲正的历史。显式撤销至多一次，随后贷款退出本规则范围。各断言在提交观测点取值。渐进式重建从条款重新开始，按生效日、提交日和创建顺序选择下一条有效记录，为分期分配并累计余额，最后应用交易替换。显式撤销单独查找当前有效重排，标记后按剩余有效历史重建。提交观测状态允许停留，自然终点自环。

## 检查与缺项

补记、冲正、重放顺序、重排参数与版本、重算交易金额、费用和利息在内的余额、分期日期、映射守恒及反复重放分别有断言。N+1 检查覆盖重建后日期不提前、账款只收一次、原付款顺序改变引起的退单分量调整、原先已付分量与关联付款映射保留。撤销时分别检查最新则成功并恢复原计划及余额，以及有更晚交易则必须拒绝且保持原提交状态。触发条件使用请求序列与观测点，独立于承诺成果。

模型的金额使用整数单位，利息只保留生产结算路径会区分的有限切片。基础有息产品两期各取可计利息 2。到期前的应付利息第二期取 1，已付利息从 EMI 模型或贷款分期中扣减的路径按产品配置区分。重排分摊使用租户可配置的半偶舍入，两期最后一期吸收舍入差额。关闭利息重算时，应付利息通用路径仍从平行 EMI 模型读金额，普通还款的已付利息却只影响实际分期。该分歧在处理器 3080–3128、3198–3232、4211–4219、4777–4784 以及 `ProgressiveEMICalculator.java` 753–771 的 model paid 读数上有对应路径。模型中的固定金额用于区分两个结果，具体贷款产品的利率曲线和精确差值未运行。

逐日计息、各种预付策略、节假日、并发和真实存储 I/O 不在模型中。产品限单笔放款、正常状态、无需转账迁移、非自动首付、选定付款次序。多笔放款、首付、核销、资本化、退款及其他未抽样的业务处理不在输入空间。事务按顺序运行，合法示例中无外部持久化故障。外部 ID、入账和事件不进入本规则中的余额和分期投影。贷款摘要从分期及贷款资料重算，见 `fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/service/LoanBalanceService.java` 100–129。真实对外分期经过 `fineract-provider/src/main/java/org/apache/fineract/portfolio/loanaccount/service/LoanRepaymentScheduleService.java` 54–60 的仓储读取。模型以提交后的快照代表该读回。

调试用随包提供的 `./tlc`，在包内临时目录复制模型，在配置中追加要验证的不变式。最终类型和通过组搜索生成 38,228 个状态，覆盖 34,140 个不同状态，最大搜索深度 77，队列为空。未执行真实服务。
