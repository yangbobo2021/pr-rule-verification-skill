# 储蓄补录后应计冲销与重算

PR-4904-R01，观察普通存款、普通取款与应计作业提交后的交易、余额和分录。模型从已激活的两个储蓄账户出发。两账户采用定期应计、正利率、无透支、无税费、无冻结，最低计息余额为零。只向主账户提交存取款，并保持第二账户足够的独立应计与会计记录。

## 源码和提交边界

以下 S、P、C、A 路径根依次为 src/fineract-savings、src/fineract-provider、src/fineract-core、src/fineract-accounting，均接 src/main/java/org/apache/fineract/。

| 文件 | 依据 |
|---|---|
| S portfolio/savings/api/SavingsAccountTransactionsApiResource.java:252–328，S portfolio/savings/handler/{Deposit,Withdraw}SavingsAccountCommandHandler.java:30–44 | 资源从命令参数分派存款或取款，旧命令处理器调用对应写服务。 |
| P portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:290–352,364–424，P infrastructure/configuration/domain/ConfigurationDomainServiceJpa.java:366–389 | 两个写服务都有事务边界。关闭允许跨越付息日的开关进入受限模式。取款在日期验证前已写付款详情，由外层事务覆盖。 |
| P portfolio/savings/domain/SavingsAccountAssembler.java:343–393,423–428，S portfolio/savings/data/SavingsAccountTransactionDataValidator.java:92–108，S portfolio/savings/domain/SavingsAccountTransactionRepository.java:44–55，S portfolio/savings/domain/SavingsAccount.java:889–945,1027–1074 | 受限模式按最近付息日减已启用的放宽天数求截点，严格拒绝早于截点的日期。单独加载日期不早于截点的集合，无付息日期加载全部。受限存取款写该集合，未调用应计反转。全量分支反转后加入现金交易。 |
| S portfolio/savings/domain/SavingsAccount.java:3611–3637，S portfolio/savings/domain/SavingsAccountTransaction.java:469–475 | 全量分支逐条将本账户日期大于等于 D 的应计原对象设为已冲销，保留其 ID。对已冲销记录再次置位不新增记录。 |
| P portfolio/savings/domain/SavingsAccountDomainServiceJpa.java:100–173,186–254,277–318，S portfolio/savings/domain/SavingsAccount.java:744–844,1207–1283,1687–1772 | 入账前采集相应集合的原交易 ID 和已冲销 ID。入账重算余额，取款随后验证余额。先保存账户与交易，再以事务内同步会计桥创建新交易和新冲销分录。 |
| P accounting/journalentry/service/JournalEntryWritePlatformServiceImpl.java:448–464，P accounting/journalentry/service/AccrualBasedAccountingProcessorForSavings.java:45–67,171–189，P accounting/journalentry/service/AccountingProcessorHelperImpl.java:516–534,616–623，A accounting/journalentry/domain/JournalEntryRepository.java:33–34 | 先检查会计关闭日。正利息应计借记费用、贷记应付利息。冲销查询原交易 ID 的未标记反转的系统分录并沿用原科目金额、交换借贷，共用业务交易 ID。会计桥排除已冲销 ID，防止重新送入包括历史镜像的分录查询。 |
| S portfolio/savings/api/SavingsAccountTransactionsApiResource.java:127–153，P portfolio/savings/service/SavingsAccountTransactionReadServiceImpl.java:75–93，P portfolio/savings/service/SavingsAccountTransactionsMapper.java:50–58 | 按账户与交易 ID 读回已冲销的原交易及标志。 |
| S portfolio/savings/jobs/addaccrualtransactionforsavings/AddAccrualTransactionForSavingsTasklet.java:38–48，P cob/savings/AddAccrualForSavingsBusinessStep.java:37–47，P portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java:75–126，S portfolio/savings/domain/SavingsAccountRepository.java:92–112 | 批量作业和 COB 共享应计生产，传入业务日。批量逐账户开启新事务。查询活跃正利率定期应计账户，作业按全历史加载并取 accruedTillDate 或激活日为起点。COB 查询声明账户参数但 JPQL 未按该参数筛选，本模型只观察共用单账户生产路径。 |
| P portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java:129–215，S portfolio/savings/domain/SavingsAccount.java:688–706,3634–3637，C portfolio/savings/domain/SavingsInterestCalculationUtil.java:45–90,93–133，C portfolio/savings/domain/interest/PostingPeriod.java:110–171,293–305,348–373 | 作业按利息计算枚举解释期间，值 1 走每日，值 2 走默认截止日。按付息配置解释复利枚举。计算期间利息后，用同日全部记录数与反转数决定能否重建，且只生成非零应计。收盘余额仅存储，旧起始日写回，保存后同步写会计。 |
| C portfolio/savings/domain/interest/{SavingsAccountTransactionDetailsForPostingPeriod.java:47–131,MonthlyCompoundingPeriod.java:47–109}，C portfolio/savings/SavingsAccountTransactionType.java:35–89,176–188 | 应计、冲销对客户余额无借贷方向。每日余额拆段与期间平均余额都可由有限样例的现金轨迹计算。 |
| S portfolio/savings/domain/SavingsAccountInterestCalculator.java:60–103，S portfolio/savings/service/SavingsAccountPostInterestServiceImpl.java:45–189，P portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:624–652，S portfolio/savings/domain/SavingsAccountSummary.java:98–127 | 手工付息可产生金额为零的付息记录，账户汇总从该交易记录最近付息日期。受限样例无最低开立余额，月内以零余额手工付息，再加入本金。重做手工付息涉及的早期本金至多两分，仍舍入到零分。 |

## 状态、初态和事件

日期 1–5 为同月最后五天，整数金额以分计。365 天年率 365% 使每日利率为 1%。全量日型和受限日型使用实际应计生产路径的日周期，已预记到第 4 日，再运行到第 5 日。全量月型用平均日余额和月末截止，只产生该月的月末应计。已完成的初始化等价于全历史样例开立日入账、受限样例第 3 日在本金为零时手工付息随后再存 200 分，及至少一次成功作业。受限场景有放宽 0 日、1 日和无付息截点三种。数据库里的应计起始日经第一次作业变为激活日。作业窗口内利息复利累计与分币舍入的贡献在选取的余额和金额样例内不移动舍入半分界限。

状态包括现金历史、客户余额、带账户、日期、作业序号和金额的原应计、已冲销集合、按同一 ID 对应的会计镜像与原始凭证科目及最后事件的观察。普通存取款先检查日期，计算候选修改，再验证余额和会计关闭。成功时原子提交现金、会计和冲销标记，失败不提交候选。全量取款与受限取款分别使用各自加载的余额历史。选取已有有效历史且同日后来操作排在末尾的样例，每日收盘足以覆盖新取款产生的最低点。会计关闭设在种子作业后，可使日期合法、余额足够的请求在会计检查失败。映射变化用旧记录和后续记账的科目不同来观察。

应计作业根据所选日期窗口和当前本金得出期末和金额，随后按同日活跃状态和非零条件生成新 ID。只枚举成功的作业提交，最多 5 个后续事件并容许正常终点自环。读回用原交易 ID 上的冲销标志和会计原分录、反向分录比对。累计预期从不含应计金额的最终现金历史独立重算。

## 检查与缺项

即时检查分开探测全量、受限、当天与以后、之前和其他账户、已冲销及无受影响记录。日期检查有无放宽的当天接受与此前拒绝，余额失败和会计失败验证原子性。作业检查有同日冲销历史时再生成、当期末余额为零且仍有期间利息、重算为零、每期唯一和多次补录后应计与会计一起收敛。

样例覆盖串行的普通储蓄交易与两种计息设置。未穷举并发、隔离级、无穷调度、会计设置失败的其他来源、未选用的计息配置、精确半分边界、费用税项、透支、特殊取款、转账、集团交易，也未运行服务核验 COB 查询参数和回滚。日型与月型样例均采用下日付息，零额既有付息继续为零。

## 有界校验记录

修订 69da08b9efd04e15156d3436b5285ab59e259ba7。包内 TLC2 2026.12.06.053005（ee917f6），单 worker，seed 0、fp 0。每次把模型与配置复制到包内独立临时目录，使用本包 tlc 包装器加 -cleanup 运行。业务检查临时为配置增加 INVARIANT 项。类型检查完整搜索 375,267 个生成状态与 124,784 个独立状态，深度 6、队列清空，耗时 32 秒。23 个 Unreached 断言均有预期的反例，表明触发可达。其余 18 个通过性质同批完整搜索，状态数相同，耗时 43 秒。五项业务性质的首个反例如下，起始实际余额 200 分，日期 3 和 4 的原应计各 2 分，受限截点为日期 3。

| 性质 | 最短反例中的可观察步骤 |
|---|---|
| LimitedDepositOK | 日期 3 存 100 分，余额变 300；两笔原应计仍有效。 |
| LimitedWithdrawalOK | 日期 3 取 100 分，余额变 100；两笔原应计仍有效。 |
| LimitedDailyOK | 日期 3 取 100 分，运行至日期 5 的作业；日期 3、4 的旧 2 分保留，预期各 1 分。 |
| ZeroOK | 日期 3 两次各取 100 分，余额归零，运行作业后日期 3、4 仍各有 2 分净应计。 |
| RepeatOK | 日期 3 取 100 分，运行作业，日期 3 再取 100 分，依次运行两次作业。日期 3、4 原各 2 分、日期 5 初次作业的 1 分均仍有效，预期三日均为 0。 |

独立的全局补录许可由 C infrastructure/configuration/service/BackdatedTransactionValidationService.java:40–50 在截点验证前检查。本覆盖取全局开关允许这几天、业务日为日期 5、所有日期都不早于激活日，以便观察两种付息截点策略。并发写与作业调度不纳入边界。
