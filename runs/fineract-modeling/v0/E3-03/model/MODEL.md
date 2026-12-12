# PR-5102-R05 渐进式贷款的重排重放

## 范围与源码

这里的重排是贷款交易 `REAGE`，撤销是 `UNDO_REAGE`。模型固定为可重建的渐进式贷款、高级付款分配、无利息、无费用和罚金、无首付，水平分配本金，先逾期后当期，提前款优先最早下一分期。工作日、权限、金额以及补记等外围校验预设通过。以一个贷款的已完成操作为可观察边界。初始重排的最近交易路径预设可读取计划模型。

源文件路径以下用四个目录缩写表示：

- `P = src/fineract-provider/src/main/java/org/apache/fineract/portfolio/loanaccount`
- `L = src/fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount`
- `G = src/fineract-progressive-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/domain/transactionprocessor/impl`
- `E = src/fineract-progressive-loan/src/main/java/org/apache/fineract/portfolio/loanproduct/calc`

| 路径与符号 | 对应步骤 |
| --- | --- |
| `P/api/LoanTransactionsApiResource.java:621–624`，`P/handler/loan/reaging/LoanUndoReAgingCommandHandler.java:34–47` | 解析重排、显式撤销命令，调用重排服务。 |
| `P/service/reaging/LoanReAgingValidator.java:101–133,152–204,228–240`，`P/service/reaging/LoanReAgingService.java:104–137,206–223,242–284` | 初始重排可用资格、有效日、参数创建和处理。 |
| `P/domain/LoanAccountDomainServiceJpa.java:1025–1029`，`P/service/LoanDownPaymentHandlerServiceImpl.java:95–115,129–168`，`L/service/LoanTransactionService.java:40–56`，`L/domain/LoanTransactionRepository.java:123–143` | 有效日早于最新可重放交易的还款触发重新生成原计划并全量重放。 |
| `P/service/LoanTransactionWritePlatformServiceImpl.java:329–358`，`P/service/adjustment/LoanAdjustmentServiceImpl.java:186–210,277–331,351–398`，`P/service/LoanDownPaymentHandlerServiceImpl.java:95–102,136–168` | 调整金额为零时冲正原还款，零金额替代交易不入有效集合，调整标记使流程全量重放。关联拒付的原始还款不可调整，因此模型只冲正另一个可编辑的还款。 |
| `P/service/LoanScheduleService.java:50–61`，`P/service/ReprocessLoanTransactionsServiceImpl.java:65–82,92–127,183–196`，`L/domain/LoanTransactionComparator.java:33–62`，`G/ChangeOperation.java:143–182,193–238` | 原计划重建，选择未冲正的历史，按有效日等顺序处理，提交替代记录与更新汇总。 |
| `G/AdvancedPaymentScheduleTransactionProcessor.java:218–298,314–325,606–624,1506–1525,1592–1669`，`L/domain/LoanTransaction.java:318–330,455–462` | 清理旧重排和附加期、重建交易分配、复制原重排参数，金额改变时冲正旧交易并带重放关系保存新交易。 |
| `G/AdvancedPaymentScheduleTransactionProcessor.java:2096–2105,2946–2975,3666–3719,4364–4522,4564–4582,4714–4788`，`E/ProgressiveEMICalculator.java:2543–2564` | 还款按配置分配；重排从现行重放上下文提取未付本金，保留提前付款金额至已付款短期，按原始周期分摊未付本金。 |
| `G/AdvancedPaymentScheduleTransactionProcessor.java:1260–1331,3615–3663,3911–3926`，`L/domain/transactionprocessor/AbstractLoanRepaymentScheduleTransactionProcessor.java:456–484,535–544` | 通过 `P/service/LoanTransactionWritePlatformServiceImpl.java:435–510` 入账的到期后拒付重建附加期、更新该期应收并延长到期日；重排碰到同编号附加期时若重排期更早则插入新行，附加期不提前。清除全空尾期，按实际日期衔接期次。 |
| `P/service/reaging/LoanReAgingValidator.java:207–219`，`P/service/reaging/LoanReAgingService.java:169–203,226–239`，`P/service/LoanBalanceService.java:100–130` | 显式撤销仅选有效重排交易中的最新一笔，重建原计划、标记冲正、重放余下交易，再更新计划和汇总。当前服务未检查其他类型的更晚有效交易。 |

## 初态、边界和事件

贷款本金为 16。原两期各 8，到期日为 4、8。第 1 日先入账固定还款 4。第 3 日以默认策略执行唯一一笔重排，起始到期日从 5、6 选择，周期从 2、4 日选择，共两期。初态以这些事件构造，而不是任意给定现行余额或重排交易金额。另有有界种子分支在重排到期后第 12 日登记关联固定还款的本金拒付 2 或 4，或者在第 12、13 日各登记一笔 2，形成或延长一笔附加期。附加期检查中的“原到期日”以这些已入账事件所形成的原附加期记录为准。

- `Post` 允许补记一次。有效日 2，金额 2 或 4，可改变重排交易金额。存在拒付种子时另可补记日 11 金额 2，或者入账日 14 金额 13，后者会部分结清附加期；普通贷款可另登记一次日 10 金额 2 的后续还款。请求提交于较晚的营业日。
- `Reverse` 对该笔还款执行金额零调整，反转原条目并重放其他有效条目。金额为零的再次请求可重新标记条目并重放。规则要求这时有效余额不再变化。
- `Undo` 显式撤销重排。模型实现沿服务校验，只要唯一的重排仍有效就成功，即使存在更晚有效交易；规则对这类调用另要求拒绝并保留原快照。无有效重排的重复撤销会被拒绝。
- `Replay` 是内部完整重放观察，不代表新增公开接口。它先从原始条款重新生成基础计划，再清除派生期次和付款余额并按当前有效记录重建，最多执行两次。重放以有效日排序；测试中的有效日互异，提交日、创建时间和 ID 比较不会打破同日并列。
- 除初始固定还款、重排和两笔种子拒付外，最多补记一笔可冲正还款和一笔较晚还款；最多九个操作，存在停止和终点自环。内部逐笔重放用有界函数表达。同一操作中间状态不公开，数据库事务失败、监听、记账分录与并发操作不在边界内。

## 规则对应的独立检查

- 补记和冲正后从请求的有效日期、原计划、有效金额和保存的原参数独立重建期次、应付、已付、各笔还款分配的本金总额及未付本金。若重排本金改变，还要求旧条目被替换，当前只有一笔逻辑重排，替代金额正确。
- 同一历史两次重放对比重放前后的期次、未付金额和还款分配。冲正分项另验证原还款不再出现在有效分配中，重复冲正不改变视图。
- 附加期分项验证唯一性、应收和已付的独立金额、日期与前期的衔接，以及重建日期不早于种子原到期日。撤销后若仍存在附加期来源，继续纳入分期与汇总。
- 明确验证重排最新时撤销成功、使用余下历史恢复原计划和未付；更晚有效交易存在时必须拒绝并保持原计划及余额。
- 未覆盖利率及不同计息策略、各金额分项的非零舍入和尾差、含首付或有效条款变化的同日优先级、非拒付来源的附加期、重排期间较早计划期与附加期发生同编号碰撞、复数有效重排和多币种。还款分配比较交易本金分项和各分期已付额，未建模 JPA 映射行的主键和重排时的关联迁移。附加期日期下限的检查在本数据范围内验证重建及追加拒付，源码中碰撞时的插入分支仅作定位。所有结果限于源模型和有限输入，没有运行实际服务。


## TLC 验证

使用包内包装器 `../tlc Model.tla` 在临时目录对模型副本运行，版本为 TLC2 2026.12.06.053005，修订 `ee917f6`。每次验证分别在配置副本追加一个 `INVARIANT`，交付配置保留三行。类型和七项业务不变式分别完成穷举，每轮 16 个初态、21,112 个生成状态、11,504 个不同状态、深度 11、队列为零，单轮约 1 秒。八个 `Unreached` 断言都找到了见证，分别证明各检查场景可达。

`UndoLaterRejects` 在深度 2 找到反例。初态已有第 3 日重排，分期到期为 3、5、7，另有第 12 日较晚的有效拒付 2。显式撤销返回成功并将重排标记为冲正，期表改为第 4、8 日的基础计划及第 12 日附加期，未付本金为 14。规则要求拒绝该请求并保留撤销前的计划。对应源码为 `LoanReAgingService.java:169–203,226–239`，它只比较未冲正的重排交易。
