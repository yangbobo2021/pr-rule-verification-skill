# PR-4904-R01 独立复核

**结论：有条件通过模型范围复核。** 固定修订 69da08b9efd04e15156d3436b5285ab59e259ba7 的受限存取款确会跳过旧应计冲销，下一次作业被同日有效原行阻止替换。全历史模式有独立的裁剪、持续本金及累计净额反例。源码支持这些失败路径。会计事务原子性、并发及真实环境查询行为仍有未验证前提。

## 实现与关键反例

- **同日最小差分。** 在激活业务日存入 100000 分，正常作业生成原应计 100。随后同日存入 50000，客户余额为 150000。全历史调用 `SavingsAccount.deposit` 912–916 行或 `withdraw` 1060–1064 行，然后 `reverseAccrualsFrom` 3618–3630 行标记 D 及以后原行。受限模式只加入临时集合并按 `SavingsAccountDomainServiceJpa.handleDeposit` 243–252 行、`handleWithdrawal` 158–166 行保存。即使 P 为空、临时集合加载全部交易，分支仍不调用冲销。旧应计及原分录保持，作业 `SavingsAccrualWritePlatformServiceImpl.addAccrualTransactions` 185–209 行先快照同日新旧应计，有有效行则不再写。故 100 保留而更正额 150 无法入账。原交易日、金额和冲销标记可经 `SavingsAccountTransactionReadServiceImpl.retrieveSavingsTransaction` 83–90 行读回。
- **受限日期及客户余额。** `SavingsAccountTransactionDataValidator.validateTransactionWithPivotDate` 92–108 行先检查全局限期，再按 P 或 P−N 严格比较。手工 P 可由 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.postInterest` 566–605、641–669 行生成。无放宽时 `SavingsAccountAssembler.loadTransactionsToSavingsAccount` 354–389 行从 P 装载而不补期初，`SavingsAccountSummary` 85–86 行的临时默认值为零，`SavingsAccountInterestCalculationServiceImpl.calculateInterestUsing` 74–79 行据此覆盖余额。在硬截止日脚本中，150210 对比 260210 的差额正是截掉的 110000。放宽但没有恰好 C−1 的行也得到零期初。日期 2 补存后重报正常利息不冲销日期 3 的旧应计 200，作业仍受同日守卫，独立修正轨迹约为 250。
- **平均法累计及零余额。** 作业 `addAccrualTransactions` 138–149 行以计算枚举解码过账区间，平均法值进入 `SavingsInterestCalculationUtil.determineInterestPostingPeriodEndDateFrom` 93–98、122–127 行的 INVALID 分支。月内原区间 [1,1] 产生 100，次日全取，`reverseAccrualsFrom` 保留 D 前该行，作业对新覆盖 [1,2] 又写 100。有效两笔合计 200，未变映射上的净借贷各为 200，最终本金按日加权仅为 100。反例已经出现在第一次重算。另一脚本先在业务日 2 作业生成日期 2 旧应计，当日全取则可先冲销该行，再确认区间内 100。零利息脚本仅写原账的逆向分录。
- **裁剪和余额段失效。** `SavingsAccount.resetAccountTransactionsEndOfDayBalances` 832–844 行用存取款的执行业务日截断尾段。补在日期 1 的 50000 若在日期 2 执行，新余额段跨 [1,2]，日区间触发 `PostingPeriod.createFrom` 115–130 行的裁剪。`SavingsAccountTransactionDetailsForPostingPeriod.toEndOfDayBalanceBoundedBy` 95–126 行未执行存款加法，所以两日各 100 对比独立计算各 150。平均法反例中日期 1、2 的已存余额段合计 250，只推进业务日至 3 后，作业直接读取已有余额段，`PostingPeriod.createFrom` 145–166 行只补完全空的区间，第三日本金缺失，应计 250 对比应有 400。
- **分录与回滚。** `SavingsAccount.deriveAccountingBridgeData` 1704–1719 行只发送新增及新变为冲销的原行。`AccountingProcessorHelperImpl.createJournalEntriesForReversedSavingsTransaction` 523–534 行从原会计交易号取原系统分录，保留科目并交换借贷。`JournalEntryRepository` 33–34 行按原分录 ID 排序。取款不足在 `handleWithdrawal` 131–158 行验证。会计关账则在原储蓄写入后按消息逐条处理，见 `AccrualBasedAccountingProcessorForSavings.createJournalEntriesForSavings` 45–68 行。日期 2 旧应计的镜像可以先进入持久上下文，随后列表末尾新增的日期 1 存款被拒。事务边界见 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.deposit/withdrawal` 290–325、364–404 行，作业使用 `addAccrualEntries` 75–80 行的每账户独立事务。模型 `OpenLedger` 156 行及 205–213、274–276 行把失败简化为写前预检，无法用该模型验证先写再回滚的顺序。
- **生产者诊断。** 周年月过账值 8 经 `SavingsCompoundingInterestPeriodType.fromInt` 的默认分支解为 INVALID，`PostingPeriod.compoundingPeriodsInPostingPeriod` 380–387 行不生成复利子段，首笔应计为零。此脚本无原有效应计。透支缺映射用 `SavingsAccrualWritePlatformServiceImpl.processAccrualData` 99–103 行可推导，但 `SavingsAccountRepository.findAccrualData` 92–112 行的连接缺产品类型且未使用声明的 savingsId。有效产品可依 `ProductToGLAccountMappingWritePlatformServiceImpl.updateSavingsProductToGLAccountMapping` 439–454 行重建或替换映射。数据库候选查询及绑定未实测。

## 逐项检查

| 检查 | TLC | 证据支持 | 依据 |
| --- | --- | --- | --- |
| `OrdinaryAccrual` | 通过 | 有支持 | 单日当日存入 100000，作业写入一笔 100，客户余额为 100000。见作业 addAccrualTransactions 192–215 行。 |
| `AllowCash` | 通过 | 有条件 | AllowCashTrigger 按脚本排除余额、关账、未来日等。服务另验证账户状态、冻结、余额和配置，结论适用于所走输入。 |
| `AllowBoundary` | 通过 | 有支持 | validateTransactionWithPivotDate 97–105 行只在早于 P 或 P−N 时拒绝。脚本覆盖两种等日的存取款。 |
| `RejectDate` | 通过 | 有支持 | validateTransactionWithPivotDate 92–108 行严格拒绝较早日期。withdrawal 已保存的支付资料依赖外层事务回滚。 |
| `FullReversal` | 通过 | 有支持 | deposit、withdraw 全历史分支对原行标记冲销，reverseAccrualsFrom 包含 D，两类交易均经原行 ID 回读。 |
| `RestrictedReversal` | 反例 | 有支持 | 反例可达。受限且 P 为空的同日存款进入临时集合，旧应计仍有效，受限取款走同样的绕行。 |
| `Unaffected` | 通过 | 有支持 | 日期谓词排除 D 前原行且存取款以当前账户为写范围。模型的较早应计与不同账户触发应分开理解。 |
| `NoExtra` | 通过 | 有支持 | 无受影响有效原行时无新冲销分录。脚本覆盖 D 后没有旧行及重复操作只剩旧已冲销行。 |
| `NoDuplicateMirror` | 通过 | 有支持 | deriveAccountingBridgeData 排除从操作开始就已冲销的已知 ID。支持串行重复存取款。 |
| `ExactMirror` | 反例 | 有支持 | 受限反例中的旧应计没有发生冲销标志迁移，因而不会向会计侧发送镜像请求。 |
| `FullMirror` | 通过 | 有支持 | 镜像读取同会计交易号的原系统分录，按原科目和原金额交换借贷。适用于有原系统账的记录。 |
| `RemappedMirror` | 通过 | 有支持 | 产品可更新现有 GL 映射，镜像从已持久分录取科目。更换后的新应计使用当前映射。 |
| `CustomerBalance` | 反例 | 有支持 | 有 P 且无放宽时从 P 装载，重算以临时期初零取代截窗前本金，产生 110000 的摘要缺口。 |
| `RollbackBalance` | 通过 | 有支持 | 取款日余额验证在领域已准备冲销之后、存款账户及分录写入之前抛错。事务边界支持回滚。 |
| `RollbackClosed` | 通过 | 有条件 | 会计检查在储蓄写入后抛错，源码事务支持整笔回滚。模型预检关账并直接返回旧状态。 |
| `ClosedAfterMirror` | 通过 | 有条件 | 较新的旧应计在列表中先于追加的补录交易，可先保存镜像再遇关账。探针仅见日期条件及最终状态。 |
| `RollbackClosedJob` | 通过 | 有条件 | 作业先刷新账户与游标，再生成 GL。每账户 REQUIRES_NEW 支持回滚，TLC 只观察预检失败结果。 |
| `GlobalRejection` | 通过 | 有支持 | validateTransactionDate 40–50 行支持容忍天数零的失败路径。大于零的独立边界未展开。 |
| `FutureRejection` | 通过 | 有支持 | SavingsAccount.deposit 877–887、withdraw 1003–1012 行拒绝晚于业务日的交易。探针实际为取款。 |
| `JobSuccess` | 通过 | 有条件 | 覆盖选中的可运行场景。查询绑定、缺失映射以外的筛选条件及会计写入异常未验证。 |
| `RebuildAmount` | 通过 | 有条件 | 作业允许仅有冲销行的日期重新入账。该通过限于脚本枚举子集，CropInterest 与 SpanInterest 显示广义重算仍会偏差。 |
| `RestrictedRecomputed` | 反例 | 有支持 | 受限无 P 同日补存之后，原 100 继续占用该日，作业写入守卫阻止确认 150。 |
| `RestrictedRecomputedPivot` | 反例 | 有支持 | 可先手工付息取得 P，P−1 补录重报后日期 3 的原 200 仍有效，作业无法确认补入份额。 |
| `ZeroClosingBalance` | 通过 | 有支持 | 平均法区间内先有 100000 后全取，期末为零仍有带日数的本金。作业只以应计额为零跳过。 |
| `ZeroInterest` | 通过 | 有支持 | 旧行先被全历史交易冲销，重算为零则无新行。原 GL 镜像和旧账相抵。 |
| `OnePerDay` | 通过 | 有条件 | 按同日快照检查，串行及每轮区间结束日唯一时成立。缺并发交错及可验证的存储层唯一约束。 |
| `RerunStable` | 通过 | 有支持 | 同日同一脚本紧邻重跑，原有效日期保留且已冲销日期生成后再次受守卫。观察量限于交易、余额和游标。 |
| `TotalInterest` | 反例 | 有支持 | 平均法运行区间从 [1,1] 扩至 [1,2]，日 1 原应计在边界外保留，再写日 2 累计应计，实计 200 对应本金利息 100。 |
| `TotalGL` | 反例 | 有条件 | 首反例在科目未变时确有两笔同向 100。通用判据将所有有效历史按当前映射解释，未验证较早有效行保留旧科目。 |
| `CropInterest` | 反例 | 有支持 | 存款段跨日裁剪分支跳过本金加法，旧日经替换仍只有 100，新日也只有 100，独立历史均为 150。 |
| `SpanInterest` | 反例 | 有支持 | 仅推进业务日不更新已保存余额段，作业未重建余额段，非空段也不触发空期间补齐，实计 250 对比应计 400。 |
| `EnumInterest` | 反例 | 有支持 | 日余额法加周年月过账值 8 解成 INVALID 复利，首笔应计得零。该探针是生产者诊断，未达到已有有效应计的规则前提。 |
| `MissingMapping` | 通过 | 有条件 | 作业按产品透支标志及联接所得类型 18 跳过。联接未限定映射产品类型，需无同 ID 的其他类型命中。 |

## 状态与覆盖

`TypeOK` 日志显示 30 个初态、生成 285 个状态、255 个唯一状态、深度 14、队列清空。初始是已激活的空账户。既有应计、旧系统分录和手工付息均通过脚本操作生成。模板以日期及模型创建 ID 排序，实际 `SavingsAccountTransactionComparator.compare` 29–41 行先按日期与创建时间，再以 ID 决胜，顺序提交脚本可满足此前提。TLC 共 33 个触发、23 项通过、10 项反例。触发日志各给出至少一个观察状态，未证明每条断言内部子条件都命中。例如 `RebuildAmountUnreached` 首次见证是归零全额取款，非零替换来自其余脚本。`OnePerDayUnreached` 首次见证也为零笔有效，唯一性结论还依赖对其他脚本和源码守卫的核对。

受影响集合及应计轨迹取自原交易输入和历史，镜像判据取自旧分录，均可与生产者分开比对。余额判据采用结果中的付息净额，只能判断除此之外的余额变动。`TotalGL` 对未变科目的首例成立。判据对全部有效金额套用当前科目，若旧的有效记录本应继续保留原科目，该判据需以科目历史和每条在账记录补强。

待核验的环境与覆盖包括作业查询绑定、正容忍天数与跨期规则、旧账缺分录或切换会计模式后的冲销。受限入口使用账户行锁，见 `SavingsAccountRepositoryWrapper.findSavingsWithNotFoundDetection` 105–117 行，作业则用 `addAccrualEntriesFor` 117–125 行的全量无显式锁入口。实体 `SavingsAccount` 139 行有乐观版本。若两个作业同时读到同日无有效行，两者均可通过 Java 日期守卫。模型未验证两次写入何时由版本、数据库隔离或调度串行化，也未覆盖作业读取旧余额后与补录交错提交。上述结论来自源码和模型证据。
