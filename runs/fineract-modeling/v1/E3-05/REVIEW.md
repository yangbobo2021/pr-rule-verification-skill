# PR-1933-R02 独立复核

**结论：revise。** 在固定修订 `f738441da8360ccc2508694f661fdbc9482431ed`，截点漏承本金和运行余额、普通和免费提款费的处理差异、手续费冲正后摘要陈旧、批量结息现金科目缺失都有生产路径依据。模型把减免瞬态摘要当成持久值，批量全量对照则继承生产全量路径把减免额填入实收费的缺陷。两者都削弱了业务判据。并发通过项只覆盖无截点或固定快照的样本。下表的状态表示源码对检查路径和判据的支持程度，TLC 的通过、反例另外列出。

核对了模型三项输入的 SHA-256、基础日志和各检查的配置、结果与首条轨迹。TLC 完整探索 29 个模型初态、553 个生成状态、345 个不同状态，深度 8，得到 16 通过和 15 反例。31 个可达探针均有模型见证。生产路径和持久行为以下述源码核对为准。

## 逐项结论

下列 Java 文件按唯一文件名标示，源码根为 `src/`。交易写入可从 `SavingsAccountTransactionsApiResource.java:308–325,369–382` 和利息、费用入口 `SavingsAccountsApiResource.java:545–551`、`SavingsAccountChargesApiResource.java:218–229` 跟到服务。表中“写服务”为 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java`，“领域服务”为 `SavingsAccountDomainServiceJpa.java`，“实体”为 `SavingsAccount.java`，“实体摘要”为 `SavingsAccountSummary.java`。

| 检查 | TLC / 源码支持 | 依据 |
| --- | --- | --- |
| NewAccount | 通过 / supported | `SavingsAccountAssembler.loadTransactionsToSavingsAccount:347–386` 在无结息日时全读，实体摘要初始余额及运行期初为零（63–87）。空账户须已激活且无强制开户存款。探针首例是首笔存款，另有空账计算；利息比较共享模型算法。 |
| NoPivotAccount | 通过 / supported | 同一装载分支读到既有存款，实体 `calculateInterestUsing:696–708,803–807` 从零重放；首例取款，无费且无退回关联。全量比较只验证该边界下分支一致。 |
| CutBalance | 反例 / supported | 首例窗外存款 10000 分，截点账簿利息 30 分，随后存 1200 分。装载在无宽限时不给期初赋值（`SavingsAccountAssembler.java:372–379`）；实体摘要 `updateSummaryWithPivotConfig:185–205` 只合计窗口。漏掉 10000 分的差异成立。可用余额按数据库余额扣两种冻结值（`SavingsAccountReadPlatformServiceImpl.java:948–960`），本样本两者皆零。 |
| CutRunning | 反例 / supported | 同一存款反例，查询包含截点当日且按日期、创建时间、ID 排序（`SavingsAccountTransactionRepository.java:44–47`）。实体 `recalculateDailyBalances:886–924` 用零重算，领域服务 `handleDeposit:208–228` 保存有限集合。探针见证截点后的错误运行余额；相同日存款选项有界可达，缺少同日多笔有效、已冲正交错的独立计次断言。 |
| SilentInterest | 反例 / conditional | 首轨迹的窗内仅减免和利息，旧本金确实丢失。实体 `calculateInterestUsing:703–707,737–758,775–807` 与 `PostingPeriod.createFrom:140–157` 的空段用起始余额，丢失本金的方向成立。模型 `GSilent`（514）查整个旧账有存款，未直接检查实际窗口没有资金行，且只约束存款存在，未直接约束提款、费用及税。金额和期间分割仍依赖近似。 |
| EmptyWindow | 反例 / conditional | 截点存在且窗口为空时实体保留初始化空集合（`SavingsAccountAssembler.java:349–383`、实体 325–326），重算可能把摘要置零（实体 803–807、实体摘要 185–205）。`Seed` 322 直接写截点 6；JDBC 回退允许这类状态，但具体每月正利率和日期种子未重放，见下文。 |
| GraceInterest | 反例 / conditional | 首例在宽限首日存款，期初前一日没有行。装载只查恰好前一日并按 ID 取末行（`SavingsAccountAssembler.java:354–369`、`SavingsAccountTransactionRepository.java:49–52`）；实体 `isBeforeLastPostingPeriod:1322–1341` 和领域服务 208–217 走重结，结息服务 113–155 冲正并重发。模型所示漏本金和运行余额可行；税、旧行、金额及冲正记录受产品、创建顺序和冲正开关影响。 |
| ExactAnchor | 反例 / supported | 首例恰有前一日有效存款，实体以其运行余额承接（装载 364–369，实体 703–707、741–758），但实体摘要 190–205 仍把累计存款替换为窗口存款，也漏算窗口费用。回溯日前已赚利息的差异可推导，轨迹精确分值未复算。 |
| TooOld | 通过 / supported | `SavingsAccountTransactionDataValidator.validateTransactionWithPivotDate:91–105` 和实体 `validatePivotDateTransaction:1077–1093` 均在严格早于下界时拒绝。写服务 `deposit:279–313` 在保存前验证。首例无宽限，模型探针只比较原截点，非零宽限的拒绝边界缺独立见证。 |
| RegularFee | 反例 / supported | 首例有前次提款费和本次费。实体 `payWithdrawalFee:1238–1253`、`handleChargeTransactions:3092–3104` 产生并增记窗口手续费，但实体摘要 185–205 重算余额时未减旧、新手续费。模型的第二个差异是伪差异：136–141 对 `totalFeeCharge` 也增记提款费，实体全量摘要通过 `SavingsAccountTransaction.isFeeCharge:843–855` 只计 `PAY_CHARGE`。现金费分录路径见 `CashBasedAccountingProcessorForSavings.java:183–221`。 |
| ExhaustedFreeFee | 反例 / supported | 实体 `countValidation:1303–1313` 把模式固定为 false，`handleChargeTransactions:3092–3104` 将超过额度的费放在全量级联集合。有限重算和会计从另一集合读取（实体 803–807、1810–1827），首次遗漏费额、摘要和适用分录有直接依据。需处在计数周期内并配置适用免费额及有效费用。 |
| FeeFollowup | 反例 / supported | 初次手续费有级联持久路径（实体 309–314、3103–3104）。第二次无结息日读取会捞到该行，但实体摘要 185–205 既不扣手续费也不重建其累计，且写服务 `calculateInterest:517–538` 按本次请求前已有 ID 排除正常旧分录。轨迹的三项缺口方向成立；后读交易的运行余额可恢复。 |
| WaiveNow | 通过 / conditional | 有效未付且非提款费的费用才可减免（实体 `waiveCharge:2841–2891`）。写服务 1341–1401 保存费状态和减免行；`SavingsAccountCharge.waive:349–359` 更新余额之外的费用金额，实体摘要 150–157 在本事务增记，现金处理无减免分录分支。模型只存布尔和一个减免额，未独立装载费用关联、到期日或罚金。 |
| WaiveFollowup | 反例 / contradicted | 模型 `Execute` 243–247 每个操作把减免累计重设为本操作减免额，`Summary` 160–163 以此冒充持久摘要。实体摘要 66–71 是瞬态；空参数分支 185–205 未清除既有瞬态值。实际持久累计及标志在 `SavingsAccountCharge.java:113–129,349–359`，`SavingsAccountChargeReadPlatformServiceImpl.java:73,96,138` 读回金额，独立重算无更新该费用的分支。若业务要求独立的账户级减免累计，需明确其读回契约。 |
| ReverseOnce | 通过 / supported | 无费提款首例成立。写服务 `reverseTransaction:739–779` 可按单笔进领域服务 `handleReversal:315–349`，原行反转、另存带原 ID 的冲正行（`SavingsAccountTransaction.reversal:352–357`）。实体桥接 1818–1827 跳过标记行并送原行反转一次，现金处理 128–138。批量同参号、费用关联和二次请求均未测试。 |
| TaxInterest | 反例 / conditional | 首例有旧已入账税，再结息重算漏早期本金。实体摘要 185–205、233–243 从窗口重建税和利息，`SavingsAccountPostInterestServiceImpl.postInterest:72–89,113–155` 会纠正已有结息并在有旧税时处理更正。轨迹精确零息置换和分录不能仅从该简化确认；探针没覆盖旧税已落窗外。 |
| OverdraftInterest | 通过 / conditional | 无结息日且已透支的首次样本，实体 710、760–790 与 `SavingsAccountPostInterestServiceImpl.java:91–109` 支持负利息行。模型共享两路径计息并合并会计科目，未验证各透支阈值、已有截点及重算导致原行替换。 |
| OverdraftLimit | 通过 / supported | 无截点无费用。实体 `validateAccountBalanceConstraints:1344–1396` 对透支用全段末余额，`minRequiredBalanceDerived:3300–3308` 减限额；抽样含可接纳及 15000 分超限选项，探针首例只见证可接纳。 |
| MinimumBalance | 通过 / supported | 同一校验 1356–1377，最低余额启用后应用于可校验借记行。样本无费用、无截点，包含低于门槛的选项。费用可覆盖储蓄规则的例外（`SavingsAccountTransaction.java:834–840`）未建模。 |
| HeldBalance | 通过 / conditional | 固定 `savingsHoldAmount` 对应实体 1394–1396、1426–1437；`holdAmount` 实际还保存冻结交易（写服务 1865–1907），重算行余额受其影响（实体 916–924）。另一类 `onHoldFunds` 通过时序调整（实体 1404–1423）且可用余额同时扣两类，模型未重放冻结行及释放。 |
| BlockedWithdrawal | 通过 / supported | 领域服务 `handleWithdrawal:90–104` 在财务变更前验证借记和账户阻断，实体 `validateForDebitBlock:3617–3622` 抛异常。写服务的较早支付资料写入在同一事务（352–368），样本的账户状态不落账。 |
| RaceBoth | 通过 / conditional | 无截点、无费的两笔可并发进入请求，再由实体拿锁串行，依据见下文。探针仅见证两请求处于重叠阶段，且不能证明存在持有不同历史快照的两个成功操作。 |
| RaceFunds | 通过 / conditional | 同一隔离假设下 10000 分的两笔 7000 分取款可出现一成一拒，资金路径见 1344–1396。没有截点、费用、最低余额或冻结同时参与，断言没有要求具体是哪一笔在先。 |
| BatchVersion | 通过 / supported | JDBC 用 `WHERE id=? AND version=?`，更新 0 行跳过该账户交易和分录（`SavingsSchedularInterestPoster.batchUpdate:238–274,286–290`）。探针允许 `skipped` 且首个过期快照见证的两请求业务日不同；SQL 结论限摘要确实推进版本、批次到达条件更新，未涵盖非版本化关联变化或 JDBC 返回值异常。 |
| BatchNew | 通过 / conditional | 无截点时批读以激活日为下界（`SavingsAccountReadPlatformServiceImpl.java:244–263`），无装配截断（`SavingsAccountAssembler.assembleSavings:390–413`）。首例有正息、无现金会计，代码能保存批量首期；断言只比两个结果，未要求所有样本必须产生入账和税明细。 |
| BatchJournal | 反例 / supported | 正入账、有效现金产品配置时，写服务 DTO `postInterest:702–714` 只在全量分支调用 `selectAccountId`。DTO `SavingsAccountTransactionData.java:112–113` 科目默认为空，JDBC `batchUpdateJournalEntries:127–160` 依此插入必填科目（`fineract-provider/src/main/resources/db/changelog/tenant/parts/0001_initial_schema.xml:112–118`）。`postInterest:68–105` 收集异常并回滚整个 JDBC 事务。备选科目配置和重试状态未建模。 |
| BatchCumulative | 反例 / conditional | 丢累计存款真实，DTO 摘要 164–185 只重算窗口存取金额。首轨迹中有限/全量累计利息同为 311 分，余额差 400 分来自全量 DTO 自身把减免额填为实收费；该相对差异有源码支持，但不能证明有限路径的本金余额或旧利息出错。批量在窗口内已有入账时，两次摘要累计可能重复加计，现有首探针没有这类行。 |
| ReverseFee | 反例 / supported | 普通费可单独反转，实体 `undoTransaction:2346–2365` 也撤销费对象付款。窗口仍从零开始，实体摘要 185–205 可恢复余额，却没有重建 `totalWithdrawalFees`，旧 250 分仍留。会计事件按原反转行处理（实体 1818–1827，现金处理 183–221）。 |
| NewTax | 通过 / supported | 无截点首期结息路径。实体 `isWithHoldTaxApplicableForInterestPosting:540–542`、`createWithHoldTransaction:581–596` 配正税率会生成并保存税行，现金处理 177–180 根据税拆分记账。模型已断言正额，但不能验证具体组件科目、税明细与舍入。 |
| WaiveVersion | 通过 / conditional | 写服务 1350–1358 从收费对象关联账户后锁历史，再于 1395–1401 保存。实体 142–143 是版本字段，版本检查支持防止已被更新的账户摘要被旧快照覆盖。ORM 何时实际加载关联、是否因锁竞争提前失败，以及仅费用状态改变时是否推进账户版本均未验证；模型（395–423）硬设版本冲突。 |
| BatchEmptyWindow | 反例 / conditional | `SavingsAccountReadPlatformServiceImpl.java:244–263,350–358` 使用内连接和日期下界，空窗会令整个账户读不到；实际执行为不可见账户，模型（279–285）在计算后标跳过。两者对正常数据库输出相同，但首轨迹直接设置的截点仍需合法种子。 |

## 持久化、判据与漏项

- **空窗种子。** `SavingsSchedularInterestPoster.batchUpdate:190–203,211–240` 在同批次至少一户产生非零新行时可以更新无新行的账户，并在无结息日时以最后计算日回退。模型 `Seed:322` 只拼接回退结果。该种子的月结、正利率、1 月 29 日已有可生息存款在第 6 日前已过首个结息边界；未给出为何目标户无入账以及同批另一户有非零新行的历史。可达性证明应先执行一次多账户批次，再把业务日期推进至目标户应该处理的期间。
- **批量全量基准。** `SavingsAccountSummaryData.updateSummary:246–266` 先算实收费罚，再用减免费罚覆盖这两个字段并在余额中扣除。`Model.tla:159` 再现了该错误；以全量 DTO 作业务正确性的基准会把这一差异归错路径。DTO 受限摘要确实在 `SavingsAccountInterestPostingServiceImpl.calculateInterestUsing:348–356` 和 `postInterest:177–183` 各更新一次。批次无任何新行才直接退出（`SavingsSchedularInterestPoster.java:238–241`），模型把退出条件施加在单账户。批量税 DTO 可产生税拆分（`SavingsAccountInterestPostingServiceImpl.java:589–608`），当前 JDBC 写入只列主交易字段及两条 GL 科目（`SavingsSchedularInterestPoster.java:127–161,209–228,262–283`）；税明细、历史重发和反转既有分录应单独核对。
- **并发。** 普通写服务有事务，`SavingsAccountRepositoryWrapper.findSavingsWithNotFoundDetection:60–72` 先对账户走 `SavingsAccountRepository.findOneLocked:42–44`，窗口查询也持写锁（`SavingsAccountTransactionRepository.java:44–55`）。模型 395–423 让普通请求总读最新并将所有非批处理锁合并，不能推出数据库隔离、既有 ORM 读、账户锁与交易行锁阻塞顺序。JDBC 明确在 `READ_UNCOMMITTED` 事务中写（`SavingsSchedularInterestPoster.java:68–76`），DTO 由任务 72–92、119–152 在工人开始前读取。版本保护的成立有 SQL 依据，读取同一快照、保护费用关联及两个成功请求发生在已有截点的义务仍开放。例如两笔存款都在截点后获准并串行保存，有限摘要仍可能同时丢掉两次操作以前的本金。
- **断言独立性和状态域。** `VerifiedRunning`（484–489）直接折叠带身份的全历史，能检出生产重放漏本金。`SameFunds`（478–482）大多由同一 `Execute` 及共享计息函数生成对照，无法检出共有舍入、时间跨度和计费错误。`VerifiedGL`（490–498）和生产侧模型共用 `Journalizable`（202），只比交易 ID、金额及反转次数，未验证借贷平衡、具体科目、分拆及结账拒绝（`CashBasedAccountingProcessorForSavings.java:42–57,149–221`）。实体比较器对新同日无创建时间与 ID 的行容许相等（`SavingsAccountTransactionComparator.compare:29–42`），模型预配 ID 并固定排序；类型检查（433–473）证明模型行 ID 唯一与界限，未证明时间戳、关联和数据库可达性。
- **原交易替换与配置边界。** 实体 `recalculateDailyBalances:929–959` 更换已存透支行、复制付费关联并可产生冲正行，领域服务 `postJournalEntries:274–283` 还更新转账引用，模型没有重访引用。装载宽限窗口还会修改实体的持久计息起始日（`SavingsAccountAssembler.java:360–362`、实体 303–304），后续请求能观察该值，模型每次从窗口重导。宽限事件未覆盖有窗、缺首日行且有期初资金、同日冲正交错或日终/手工结息；`Publish` 195 和 257 只按请求种类决定标记，但存取款从配置读取它（领域服务 100–101、209–216）。资金限额、冻结、费用和拒绝在截点及并发组合中均开放。
