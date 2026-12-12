# PR-5102-R05 有界业务规则模型

范围为可从原始条款重建的渐进式、先进还款分配、单次放款、无息贷款。分别走常规 Re-Age 与 Re-Amortize。金额为 0 位小数货币的整数单位，选取 HALF_UP。原计划三期，每期本金 4，到期日为放款后第 2、4、6 天。允许一笔先于重排的付款，可在重排前提交，另有一笔在重排后提交、实际生效日为第 2 天的付款，以及一笔实际生效日为第 10 天的普通付款。固定指定到期日费用用来考察原到期日第 8 天的 N+1。费用有无分别保留。保留逾期本金在重放时变为零、N+1 拆分或合并的边界。实例先放款再产生操作，不用重排后的分期作为重建基线。

## 源码与路径

以下省略路径中的共同包前缀 `src/<模块>/src/main/java/org/apache/fineract/portfolio/loanaccount/`。模块 P、L、G 分别为 `fineract-provider`、`fineract-loan`、`fineract-progressive-loan`。

| 路径 | 可观察行为与源码行 |
| --- | --- |
| P `api/LoanTransactionsApiResource.java` | 621–628 分派两种重排和撤销。745–767 分派交易调整，496、522 读取交易。P `api/LoansApiResource.java` 1109–1140 读取交易与还款计划，P `service/LoanReadPlatformServiceImpl.java` 275–286、456–463 委派读回。`service/LoanRepaymentScheduleService.java` 54–60 从分期仓库查询。`service/LoanTransactionDataReadServiceImpl.java` 59–74、96–104、115–124 分别读交易列表、详情及分页。列表上手工冲正可见，有效重放输入仍排除冲正。 |
| P `service/LoanTransactionWritePlatformServiceImpl.java` | 156–203 读取日期与金额并委派。329–432 按交易查找、验证并建立调整参数，金额为零属于冲正。P `domain/LoanAccountDomainServiceJpa.java` 218–280、1026–1029 验证普通还款、处理并持久化。P `serialization/LoanTransactionValidatorImpl.java` 756–760 不对渐进式贷款施加累计式的最近日期限制。 |
| P `service/adjustment/LoanAdjustmentServiceImpl.java` | 193–226、277–331 先设置原交易冲正和手工冲正标记，再以非空旧交易参数委派，零金额不保存替代付款。L `service/LoanDownPaymentHandlerServiceImpl.java` 95–102、110–140、161–178 只添加非零还款，若日期早于已处理交易或有调整对象，重建后重放，最后更新生命周期。P `service/LoanTransactionProcessingServiceImpl.java` 71–75、96–129 在适用的最新交易上走增量分配。 |
| P `service/reaging/LoanReAgingService.java` | 84–87 建立事务边界，104–115 按验证和处理结果保存。206–223 选择全量或增量。242–284 用较早的业务日/起始日、原期限和间隔建交易。169–188、226–239 在独立撤销命令中选最后有效 Re-Age，重建、冲正并重放。P `service/reaging/LoanReAgingValidator.java` 109–128、152–219、228–241 给出参数和初始余额约束，撤销校验只要求存在历史重排。 |
| P `service/reamortization/LoanReAmortizationService.java` | 71–74 建立事务边界，89–96、186–198、218–231、241–252 设置参数并按无息最新路径处理。117–129、176–183 撤销时重建、冲正、重放。P `service/reamortization/LoanReAmortizationValidator.java` 87–163 验证到期前有逾期本金。166–177 撤销查找未冲正的重排。两条撤销路径调用的 L `serialization/LoanChargeValidator.java` 105–116 仅为类还款交易检查后续费用退款。L `domain/LoanTransaction.java` 688–692 的分类不含两种重排。 |
| L `service/LoanScheduleService.java` | 50–61、69–85 从原始贷款参数更新分期。L `service/schedule/LoanScheduleComponent.java` 38–62 按期号复制或创建、清除超出原计划的期，L `domain/LoanRepaymentScheduleInstallment.java` 1172–1189 清理旧派生值和附加、重排标志。L `domain/Loan.java` 308–314 的受管集合级联限定数据库提交的分期和交易。L `service/LoanTransactionService.java` 40–57 和 L `domain/LoanTransactionRepository.java` 404–429 各自筛选有效交易。G `domain/transactionprocessor/impl/ChangeOperation.java` 138–160、193–238 给出事件有效日期、提交日、创建时间顺序。本模型用互异的交易生效日，费用提交事件先于还款。 |
| G `domain/transactionprocessor/impl/AdvancedPaymentScheduleTransactionProcessor.java` | 218–298 去除旧重排期和附加期，重置余额，按排序后的事件重放并提交交易变化。1506–1524、1592–1629、1654–1669 按金额组件判断是否复用。换代时旧记录冲正、清还款映射并建立关联。L `domain/LoanTransaction.java` 318–335、455–462、568–576 保留原政策参数并定义冲正和金额比较。P `service/ReprocessLoanTransactionsServiceImpl.java` 66–89、93–159、183–196 保存替换记录并重算摘要。L `service/LoanBalanceService.java` 100–129 汇总分期。 |
| G 同上处理器 | 887–935 将已到期各期未付本金重新均分到原剩余正常期，末期补尾差。金额归零即冲正。4364–4407、4414–4521、4564–4582、4714–4758 汇总 Re-Age 的剩余本金、生成提早已付款存根、按起始和间隔生成新期。G `../loanproduct/calc/ProgressiveEMICalculator.java` 2542–2564 给出均分与最后一期调整。 |
| G 同上处理器 | 2096–2105、2946–2975、3364–3526 重算交易分配。模型选纵向的 NEXT_INSTALLMENT，按逾期、到期、未到期顺序，在各组内先费后本金，同份额按期号先后。L `domain/SingleLoanChargeRepaymentScheduleProcessingWrapper.java` 41–107、127–149、235–259 重建固定费用期。处理器 3615–3663、3911–3925 实现追加/合并、防止提前到期以及归一化编号。 |
| G `service/ProgressiveLoanModelRecalculationService.java` | 49–66 提供按原条款和相同有效交易重建的内部路径。检验里显式执行两次相同数学重放，比较实际两轮派生结果。只读重建本身不持久化贷款。 |

## 状态、事件与预期

贷款条款场景包含重排类型、起始日、间隔、期数、可选平费和先前付款。账本保持付款原始参数和有效集，并记录旧重排/付款版本在换代时被冲正。分期保留期号、起止日、类型、本金/费用和已收列。交易分配记下重放过程中实际采用的期号和金额，作为分配来源，期号调整后的数据库映射读回未在模型内验证。模型从已经放款、首次交易发起前初始化，可选先前付款为 2，回溯付款取 1、2、4、5，较晚还款取 1 或 3，费用取 0 或 2。可选预付及费用通过初始重排前的实际记账进入账本。每次事件原子提交供读回的业务结果。回溯补记、零额冲正、重排有效时可选较晚还款、同历史重放、显式撤销都是独立动作。金额上界使贷款始终保有未付本金，保留的是重排和还款交易的有效／冲正状态。按同一历史重放时保留前一次观察结果供比较。到达界限或结束后自环。

规则预期从固定条款、原始未冲正付款的日期金额以及当前事件独立计算。检查回溯还款的总额、分期、分配和重排金额。冲正恢复及排除已冲正交易。同一历史的重复重放。附加期不重复收取固定费用、保留原日期下限并跟随付款或冲正。两种撤销在重排为最新交易时恢复原分期与余额，有普通后续还款时应拒绝并保持之前的可观察结果。另检查曾有效的 Re-Amortize 因回溯付款重放至零而自动冲正后，回溯付款的冲正是否能恢复该重排。按交易生效日判断最新，因此补记虽在重排后录入，若生效日更早仍可测试最新重排撤销。检查触发根据命令路径和输入条件，不依赖断言能否通过。

本模型不覆盖计息 EMI、未付利息、罚金、还款时序相同的排序、允许其他多种高级分配配置、多个重排、多次放款、票据和总账、费用退款、并发、数据库事务异常和实际读回对照。无息分支的罚金和利息固定为零，验证结果只对所列整数样本与重建路径成立。

## TLC 局部校验

使用任务包内 TLC 2026.12.06.053005（ee917f6），单工作线程，种子与指纹索引均为 0。在包内临时目录复制两份模型文件，执行 `../../tlc Model.tla`。逐项在临时 `Model.cfg` 追加 `INVARIANT <算子名>`。用正式配置单独跑完类型检查用时 12 秒。13 个场景触发器全部可达，对应 `Unreached` 检查分别以反例退出。10 条业务不变式完成穷尽，3 条记录了首次反例。通过的搜索均生成 39,067 个状态，其中 14,947 个不同状态，深度 8，队列清空。

| 首次反例 | 覆盖的业务序列与读回 |
| --- | --- |
| `UndoAgeLaterRule` | 第 3 天执行 Re-Age，第 10 天付款 1，再执行显式撤销。撤销前到期日为 2、3、4、5，未付本金分别为 0、0、5、6。撤销成功，到期日恢复为 2、4、6，未付本金为 3、4、4。两次读回总额均为 11。依据为 Re-Age 撤销服务没有检查较晚普通还款。 |
| `UndoAmortLaterRule` | 第 3 天执行 Re-Amortize，第 10 天付款 1，再执行显式撤销。撤销成功，到期日仍为 2、4、6，未付本金从 0、5、6 变为 3、4、4，总额为 11。依据为 Re-Amortize 撤销服务没有检查较晚普通还款。 |
| `RestoreZeroRule` | 第 3 天将到期本金 4 重摊，未付本金为 0、6、6。之后补记第 2 天的还款 4，重摊金额重放为零，原重摊被自动冲正。再冲正这笔补记，仍无有效重摊，三期各未付 4。规则检查将初次生效的重排视为补记及其冲正需重放的既有重排。源码的零额处理与后续排除冲正交易共同产生此模型结果。 |

附加期的冲正触发见证为第 2 天补记 5，其中应到期本金占 4，附加期费用占 1。冲正后原第 8 天附加期的未付费用从 1 恢复到 2。模型和固定源码支持上述有界回归结论，未运行贷款服务或数据库。
