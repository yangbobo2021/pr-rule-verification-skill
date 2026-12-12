# PR-5102-R05 独立源码复核

**结论 `revise`。** 较晚交易后仍能撤销重排的 TLC 反例有当前源码路径。重复冲正探针走了源码会拒绝的分支。其余通过项限于一笔重排、单次放款、无息无费、互异有效日和指定分配规则。

## 最晚交易反例

`evidence/UndoLaterRejects/trace.json` 中第 3 日重排后已有第 12 日的有效拒付 2。撤销仍返回成功，重排冲正，到期日由 3、5、7、12 变为 4、8、12，未付本金仍为 14。这个反例违反「拒绝并保留现行计划」，金额恰未改变。第 12 日可用第 1 日还款 4 作拒付来源，日期由营业日设置，金额未超原款，关系与交易可入库（`LoanTransactionWritePlatformServiceImpl.java:437–454,474–510,531–544`，`chargebackLoanTransaction`、`validateLoanTransactionAmountChargeBack`）。作为较晚交易，普通还款也可触发同一遗漏。

`LoanTransactionsApiResource.java:623–624` 与 `LoanUndoReAgingCommandHandler.java:34–47` 接通 `undoReAge`。`LoanReAgingValidator.java:207–218` 的 `validateUndoReAgeBusinessRules` 只检查存在重排记录，`LoanReAgingService.java:169–203,226–239` 只选未冲正重排中的最新一笔并重建、冲正、保存、重放。其费用退款校验只针对还款类，REAGE 不属于还款类（`LoanChargeValidator.java:105–116`；`LoanTransaction.java:688–700`）。后续保存成功是源码路径上的正常结果，未实测服务。

## 初态和逐项核对

放款入库后可产生初始计划模型（`LoanDisbursementWritePlatformServiceImpl.java:296–305,511–518`；`LoanTransactionProcessingServiceImpl.java:114–125`）。第 3 日活跃贷款可用默认重排和正数期数、日间隔，最近交易路径依赖保存模型，否则会抛错（`LoanReAgingValidator.java:109–128,160–204,228–240`；`LoanReAgingService.java:104–115,206–223,242–284`；`ReprocessLoanTransactionsServiceImpl.java:93–107`）。两笔拒付各 2 与单笔 4 都符合原还款 4 的累计上限。

| 检查 | 源码和断言判断 |
| --- | --- |
| `TypeOK` | 通过有限域结构检查。日期互异符合所选输入，生产排序还用同日次序（`LoanTransactionComparator.java:33–62`；`ChangeOperation.java:193–238`）。 |
| `PostRecomputes` | 支持。第 2 日补款早于第 3 日重排，晚于重排的第 11 日补款仍早于第 12 日拒付，均走全量重放（`LoanTransactionService.java:40–56`；`LoanTransactionRepository.java:123–143`；`LoanDownPaymentHandlerServiceImpl.java:95–102,136–168`）。重排复制参数（`LoanTransaction.java:318–330`），用现行期表提取本金并重算交易金额和期次（`AdvancedPaymentScheduleTransactionProcessor.java:4364–4407,4419–4513,4727–4732`）。 |
| `ReverseRecomputes` | 支持。零金额调整标记原还款冲正，调整参数强制重放，零额替代不会进入有效集合；关联拒付的原款不可调整（`LoanAdjustmentServiceImpl.java:210–226,277–297,329–331`；`LoanDownPaymentHandlerServiceImpl.java:95–102,136–168`；`LoanTransactionWritePlatformServiceImpl.java:354–358`）。 |
| `ReplayStable` | 有条件。必须每次先重新生成基础计划，之后才清派生期和重放；直接在现有派生计划调用处理器没有这个保障（`LoanScheduleService.java:50–66`；`AdvancedPaymentScheduleTransactionProcessor.java:218–256`）。模型两次都调用同一个纯 `Rebuild`，且计数未绑定同一有效历史。 |
| `ReversalNotCounted` | 模型路径矛盾。已冲正普通还款不再满足 `isRepaymentLikeType`，第二次零金额调整在逆转和重放前抛错（`LoanTransaction.java:688–700,731–732`；`LoanAdjustmentServiceImpl.java:283–297`）。因此再次请求不影响余额有源码支撑，但 `Model.tla:124–129` 中第二次成功重放不可达。首次冲正后从有效历史剔除同一笔款有独立过滤（`LoanTransactionService.java:53–56`）。 |
| `AdditionalBalanced` | 有条件。所选拒付都晚于重排新到期日。无重计息、无信用分配规则时，`processCreditTransaction` 会创建或更新尾部附加期并只延后日期（`AdvancedPaymentScheduleTransactionProcessor.java:1247–1257`；`AbstractLoanRepaymentScheduleTransactionProcessor.java:540–614`）。附加期先出现并与重排期号碰撞时，源码按日期决定合并或另插（`AdvancedPaymentScheduleTransactionProcessor.java:3634–3662`），模型未触发该分支。 |
| `AdditionalPaidRebuilt` | 支持所选固定金额。第 14 日还 13 在 12 本金重排期结清后分配 1 到附加期。重放重建应收后重新按期分配（`AdvancedPaymentScheduleTransactionProcessor.java:232–240,2946–2955,2979–2989,3028–3052`）。 |
| `UndoLatestRestores` | 支持。最新重排冲正后恢复基础计划并以有效历史重放，重算汇总（`LoanReAgingService.java:177–188`；`LoanTransactionService.java:40–56`；`ReprocessLoanTransactionsServiceImpl.java:183–196`）。 |
| `UndoLaterRejects` | 断言及反例路径受支持，源码违反断言。见上。 |

## 证据与未覆盖义务

- 原始日志显示类型和七条通过项各完成 11,504 个不同状态，八条否定触发探针都找到见证。`PostUnreached` 和 `ReverseUnreached` 见证实际修改重排本金，`AdditionalPaidUnreached` 见证附加期部分结清再重放。 `AdditionalUnreached` 只见证拒付在重排之后的重放，`ReverseAgainUnreached` 只在模型中见证重复冲正成功。
- 金额断言用有效历史独立重算本金和期表（`Model.tla:172–202`），但共享固定金额和假定分配策略。`Replacement` 在写入和断言使用相同的金额变动条件（`Model.tla:92–97,204–206`）。它未检查旧交易失效、新交易关联、各笔交易到期次的分配映射。源码有替代或更新映射和保存顺序（`AdvancedPaymentScheduleTransactionProcessor.java:1506–1524,1592–1629,1654–1669`；`ReprocessLoanTransactionsServiceImpl.java:134–159,183–196`）。未付值由模型期表求和，未单验账面汇总写入（`LoanSummary.java:190–204,267–269`）。
- 未覆盖零余款自动冲正重排（`AdvancedPaymentScheduleTransactionProcessor.java:4382–4388`）、利息与费用、同日顺序、多重排和附加期碰撞。模型只观察顺序执行后的单贷款，其原子步骤省略事务失败、并发提交与批处理、会计和事件副作用。持久化上下文的隔离和回滚未实测（`LoanReAgingService.java:85–87,185–193`；`Loan.java:114–115,308–314`）。
