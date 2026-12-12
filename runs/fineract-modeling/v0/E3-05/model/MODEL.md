# PR-1933-R02 储蓄截点模型

范围是已激活普通储蓄账户在同一业务日的核心存取款、算息、自动结息、费用减免、单笔冲正及批处理无资金交易场景。实现状态和规则状态分别保留交易历史、账务和摘要。实现使用截点读到的行、独立持久摘要和派生余额。规则以首次输入的完整历史和获准请求推演历史，账务比较按业务种类、日期、金额、方向聚合。结息冲正、新分录和非存款本金的支出区分记录。规则为确定项。

## 路径、状态和步骤

以下文件路径均相对于包根，`S` 为 `src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/`，`P` 为 `src/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/`，`C` 为 `src/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/`。

| 来源位置 | 模型中的作用 |
| --- | --- |
| `P/api/SavingsAccountTransactionsApiResource.java:291–325,360–384`，`P/api/SavingsAccountsApiResource.java:545–549` | 存取款、冲正、算息及入账的命令入口 |
| `P/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:279–308,352–391,507–538,550–654,739–778,1341–1401` | 从组装后的账户操作，记录已有和已冲正 ID，持久化并出账。减免由费用实体取账户，再加载流水，独立于标准组装加锁路径 |
| `P/domain/SavingsAccountAssembler.java:342–387`，`S/domain/SavingsAccountRepositoryWrapper.java:60–72`，`S/domain/SavingsAccountRepository.java:42–44`，`S/domain/SavingsAccountTransactionRepository.java:44–55` | 既有结息日时日期下界含当日。无结息日读取全量。关闭宽限时不加载截点期初，瞬态余额为零。开启宽限时仅查截点前一日有效行并取最大 ID 的运行余额。标准请求先取得账户行锁 |
| `P/service/SavingsAccountTransactionDataValidator.java:91–106`，`S/domain/SavingsAccount.java:1047–1088,1179–1207,1322–1341` | 存取款验证有效日期，下界相等可通过。在既有结息日前回溯触发重新入账 |
| `P/domain/SavingsAccountDomainServiceJpa.java:104–153,203–228,274–282,295–349` | 新交易、重算、取款约束、持久化、分录。冲正标记原行并生成冲正行，重新计算后再验证，拒绝时回滚 |
| `S/domain/SavingsAccount.java:639–648,696–810,839–875,886–990,1112–1125`，`S/domain/SavingsAccountTransactionComparator.java:29–42` | 截点期初用于运行余额，截点日是否存在有效行另行决定利息起点余额。按交易日、创建日期和 ID 排序。冲正原行和冲正凭证不计本金，后者不重复发分录。利息区间由有效非结息交易及期初承接 |
| `C/domain/interest/PostingPeriod.java:97–160`，`C/domain/interest/CompoundInterestHelper.java:41–68` | 有流水时形成余额区段，无流水时以期初生成静默区段。正、负余额按有符号敞口表示，模型限定非日复利的简化计息实例 |
| `S/service/SavingsAccountPostInterestServiceImpl.java:54–187`，`S/domain/SavingsAccount.java:557–595` | 对已到期期间按日期寻找有效结息。金额变化则冲正旧息和已有旧税，创建新利息或透支利息及适用税。匹配金额不新增分录 |
| `S/domain/SavingsAccountSummary.java:86–87,93–112,115–205,210–259`，`S/domain/SavingsAccountTransactionSummaryWrapper.java:34–134` | 单笔手续费、减免的增量摘要。重算以窗口重置存款、取款、入账息、透支息和税累计，余额公式漏扣费用，费用累计在窗口重算时保留先前值 |
| `S/domain/SavingsAccount.java:1223–1254,1259–1313,1344–1395,1426–1437,1465–1515,2389–2409,2870–2891,3063–3105,3300–3308` | 正常手续费与取款同窗口。免费额度耗尽时费用写入全量集合，余额验证和账务桥仍读取窗口。最低余额、透支限额、定额冻结及减免入账规则 |
| `S/domain/SavingsAccount.java:1794–1831`，`P/service/SavingsAccountReadPlatformServiceImpl.java:501–522` | 会计桥选择新 ID 或新冲正 ID，跳过反向交易凭证。可用余额为摘要余额减冻结。现金会计详见 `src/fineract-provider/src/main/java/org/apache/fineract/accounting/journalentry/service/CashBasedAccountingProcessorForSavings.java:59–223,239–243` |
| `P/service/SavingsAccountReadPlatformServiceImpl.java:243–262,352–355`，`P/domain/SavingsAccountAssembler.java:390–414`，`S/service/SavingsAccountInterestPostingServiceImpl.java:61–74,82–155,157–183,275–290,462–472` | DTO 批处理以截点读取，然后移除至首笔有效结息（含该行），将其运行余额作为期初。可形成物理空窗口。无交易账户被内连接落下 |
| `S/service/SavingsSchedularInterestPoster.java:178–274`，`S/domain/SavingsAccount.java:142` | 批处理带版本条件写入。锁失效、版本冲突及具体事务隔离不作数据库级证明 |

初态由有限种历史构成，包括新账户、无结息日的现有流水、已结息本金及税、截点同日行、宽限前精确命中或跨日空隙、有效提现费、历史已取消的本金和实存透支。种子派生字段按原始历史计算，已有会计效果随种子保留。对标准操作，请求进入队列后竞争账户锁，持锁者从当前状态计算、提交或回滚，再释放锁。竞争场景各有两次存取款。减免、单笔冲正和批处理单独执行。完成后可自环。

日期 1–6 为抽象记账日，结息边界在第 4、6 日，利息敞口按余额日单位聚合，税率固定为四分之一并作整数取整。费额固定 2。请求族覆盖截止日、宽限边界及越界、大额与小额、低于最低余额及透支/冻结门槛、结息、减免和冲正。区间、货币、会计科目和资金配置只在上述有限实例中比较。税组细分、日历与舍入全组合、提前支取、强制取款、转账、借贷拆分会计科目、费用重置月份/付款方式、批处理跨服务并发、减免与标准请求竞争及租户数据库的真实锁/版本行为留在模型之外。运行余额变动导致透支拆分重分类的自动换行在此仅按业务总额比较。这里的检查与证据是固定源码抽象的可达性和反例。

## 逐项覆盖

- 账户初始化和截点承接由新账户、已有无结息历史、截点当天有交易、宽限下界前一日有或缺少流水等场景覆盖。运行余额检查保留顺序和重复行的个数。独立参考从原始全量历史逐笔累加余额、逐日计算本金敞口、重计累计，并以单独的历史记录获准操作。
- 静默期包括 JPA 窗口只有结息或税，以及 DTO 组装删除截点结息后窗口为空。新账户无交易的批处理分支视为空操作。截点后剩余本金、应计利息、总累计和入账分别比较。DTO 的摘要由 `C/data/SavingsAccountSummaryData.java:164–185` 在计算和入账各更新一次，既有税在该路径可能重复累加。
- 宽限回溯的成功预期覆盖已结息结果重写，日界前拒绝覆盖交易和摘要的整体回滚。冲正由 `P/handler/ReverseTransactionSavingsAccountCommandHandler.java:33–44` 的事务入口发起，覆盖原行失效、反向行不重复产生本金和分录。新冲正选取单笔存款。
- 费用场景包括已形成的历史费用、普通取款手续费、免费额度首次消费及用尽后的收费、已有未付普通费用的减免。扣税和透支利息分别检查金额与账务。账户无联动持有审批、无多费用类别和动态税率。标准竞争只检查有重叠等待的活动，保留两笔均应成功及争用余额时应拒绝的路径。
- 摘要比较以交易类型计数金额，空和零按金额等同。会计比较借贷对的业务种类、金额、日期、方向和出现次数。利息金额为模型单位，主要捕捉窗口与带入状态差异，实际币种的税/息舍入和复式科目的组合留在抽象之外。

## TLC 核验

将 `Model.tla` 和 `Model.cfg` 复制到包内临时目录，运行 `JAVA_TOOL_OPTIONS="-Djava.io.tmpdir=$PWD/tmp" ../tlc Model`。分别在临时配置追加每个业务断言和触达断言后，以同一命令重跑。TLC 版本 2026.12.06.053005（ee917f6），单 worker、seed 0、fp 0。基础配置穷尽 76 个初态、544 个生成状态、426 个不同状态，深度 7，待处理状态为 0，本次运行 3 秒。

下表为最短反例的压缩轨迹。各请求经过提交队列、取得锁和提交阶段，数值为模型单位。

| 业务断言 | 输入与观察 |
| --- | --- |
| CutoffOK、CutoffRowsOK、CutoffTotalsOK | 截点前存款 12，截点当日之后还有多条交易。在第 4 日增存 2。实现余额 15、总存款 6，规则值 27、18。运行余额缺少带入的 12 |
| SilentOK、SilenceInterestOK | 存款 12，第 4 日结息 9，读取窗口没有存取款，第 5 日存款 4。实现应计 2，规则应计 29。余额为 13、25 |
| EmptyOK | 存款 12，第 4 日结息 9。批处理移除截点结息后读取窗口为空。两边余额 31，但实现总存款 0、应计 17，规则总存款 12、应计 26 |
| GraceOK、PriorDayOK | 第 2 日存款 12，第 4 日原结息 6。宽限一天后，第 3 日回溯存款 4。实现累计入账息 14、余额 30，规则为 18、34 |
| GraceBlankOK | 更早的第 1 日存款 12，第 2 日没有交易。第 3 日回溯存款 4，实际和规则余额为 7、39。实现仅寻找第 2 日运行余额 |
| FeeOK | 存款 12、取款 7、手续费 2。实现费用累计含 2，但余额 5，规则余额 3 |
| OldFeeOK | 存款 12、旧手续费 2 后结息 8。重算仍保留费用累计 2，余额由实现算为 8，规则为 18 |
| FreeOK | 存款 12 和先前一次免费提现 1，接着取款 7。实现写出取款分录，费用累计 0、余额 4。规则要求手续费分录 2、费用累计 2、余额 2 |
| TaxOK | 存款 12、历史入账息 9 和税 2，第 6 日再结息。实现冲正旧息及旧税且没有新正额利息和税，累计税 0。规则累计税 4 |
| BatchTaxOK | 同类历史用批处理结息，余额均为 27。实现累计税 8，规则为 4 |
| ReversalOK | 截点当日冲正一笔存款 2。反向分录可生成，余额仍缺少截点前有效存款 12，实现为 11，规则为 23 |
| ReplayOK | 已结息账户在同一业务日连续结息两次，第二次实现新增 1 笔零金额结息记录，无新增分录。规则未产生新的结息记录 |

共 29 项业务检查，13 项在边界内通过，16 项出现上表反例。所有触达断言在对应场景出现时均按预期失效。

通过的业务断言为 `NewAccountOK`、`NoPivotOK`、`BatchEmptyNewOK`、`BeforeOK`、`WaiverOK`、`OverdraftOK`、`ReversedHistoryOK`、`ConstraintsOK`、`FreezeOK`、`FloorOK`、`LimitOK`、`ConcurrentOK`、`ConcurrentCommitsOK`。
