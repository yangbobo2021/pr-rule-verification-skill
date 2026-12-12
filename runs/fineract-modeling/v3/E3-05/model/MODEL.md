# PR-1933-R02 储蓄计息与账面状态

依据固定版本 `f738441da8360ccc2508694f661fdbc9482431ed`。功能材料用来选取常规储蓄存取款、结息截点、宽限期回溯及既有交易的操作。实现取自生产源码。模型使用有界日历、单账户、整数分及次分精度和现金会计，比较同一请求在限制与全量路径的结果，并独立用交易流水复核余额、计息、费用与分录。

## 执行路径

以下源码位置均在 `src/` 内。表中 provider 表示 `fineract-provider/src/main/java/org/apache/fineract/`，savings 表示 `fineract-savings/src/main/java/org/apache/fineract/`，core 表示 `fineract-core/src/main/java/org/apache/fineract/`。

| 环节 | 文件及行号 |
| --- | --- |
| REST 命令入口 | provider `portfolio/savings/api/SavingsAccountTransactionsApiResource.java:310–324,366–382`，`SavingsAccountsApiResource.java:545–551`，`SavingsAccountChargesApiResource.java:209–226` |
| 账户和流水读取 | provider `portfolio/savings/domain/SavingsAccountAssembler.java:342–386`；savings `portfolio/savings/domain/SavingsAccountRepositoryWrapper.java:60–73`，`SavingsAccountRepository.java:42–44`，`SavingsAccountTransactionRepository.java:44–55` |
| 日期及普通存取款 | provider `portfolio/savings/data/SavingsAccountTransactionDataValidator.java:91–107`，`portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:281–313,352–391`，`portfolio/savings/domain/SavingsAccountDomainServiceJpa.java:110–153,193–228`；savings `portfolio/savings/domain/SavingsAccount.java:1009–1088,1128–1208,1223–1314,1322–1396` |
| 日终余额及计息 | savings `portfolio/savings/domain/SavingsAccount.java:639–649,696–810,839–989`，`SavingsAccountTransaction.java:593–601,902–906`；core `portfolio/savings/domain/SavingsHelper.java:50–92,130–137`，`portfolio/savings/domain/interest/PostingPeriod.java:96–166,288–339`，`SavingsAccountTransactionDetailsForPostingPeriod.java:47–130`，`DailyCompoundingPeriod.java:76–94`，`EndOfDayBalance.java:97–129`，`CompoundInterestHelper.java:41–65` |
| 计算、入账及更正 | provider `portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:509–546,551–655`；savings `portfolio/savings/service/SavingsAccountPostInterestServiceImpl.java:46–187`，`portfolio/savings/domain/SavingsAccount.java:544–597` |
| 费用与冲正 | provider `portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:737–859,1343–1401`，`portfolio/savings/domain/SavingsAccountDomainServiceJpa.java:295–349`；savings `portfolio/savings/domain/SavingsAccount.java:2346–2366,2860–2891,3063–3105` |
| 摘要、会计及读回 | savings `portfolio/savings/domain/SavingsAccountSummary.java:39–112,115–263`，`SavingsAccountTransactionSummaryWrapper.java:34–165`，`SavingsAccount.java:1795–1829`；provider `portfolio/savings/domain/SavingsAccountDomainServiceJpa.java:253–283`，`portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java:501–522,952–972`，`accounting/journalentry/service/CashBasedAccountingProcessorForSavings.java:59–244` |

限制路径在账户读时取已记录的最近入账日，普通截点含当日，宽限期前移截点且只查截点前恰好一天的有效余额行。期初承接值是瞬态字段。没有入账日时查全表。日终重算和利息区间计算使用各自的起点。利息区间取排除已入账利息及冲正后的端点，以区间内最后一笔的日终余额覆盖闭区间内的计息日。复利跨区间按未舍入金额承接，每个入账期舍入一次。税、手续费和减免根据生产交易类型进入账面及计息。入账重算按日期匹配已入账行，金额变化标记旧行冲正并追加新行，相应预扣税也处理更正。对外读出是已保存摘要减冻结金额。费用减免并不产生现金分录，账面以减免交易和费用自身状态为依据。

## 初态、动作和有界范围

初态根据场景从空账户开始，使用先前全量模式下的存款、入账和冲正得到存量账户；随后向限制实例和全量实例发送同一请求。历史有本金、无入账、结息截点前一日存在或缺少行、结息后只有利息行、已冲正行和费用状态。试验输入包括指定日期及金额的存取款、按业务日计算与常规入账、费用到期日与减免操作、按唯一流水 ID 冲正。八个日序对应 1 月 27 日至 2 月 3 日；月结在 2 月 1 日入账，日结在次日入账。场景固定年日数 365，正负利息日率为千分之一，税为百分之二十五，金额以分计算。利息中间量保留千分之一分，半入舍入；区间内复利至日终，结息期末再舍入为分。覆盖样例的相邻厘差和 Java 浮点尾数均小于产生结息争议所需的幅度。操作分为排队、按账户锁选择并读取快照、应用及提交或回滚、可观察终点。普通并发提交按同一账户的锁顺序被串行化，两个有竞争的请求均可被先选择；版本冲突与复杂的混合读取不含在此次有界模型中。

## 检查和缺项

单独检查日期边界、没有入账日、窗口内无资金流水、截点前余额延续、同日顺序、回溯入账更正、费用与费用减免、预扣税、透支利息、冲正、账户及分录读回和并发资金约束。每个触发用场景、请求参数和操作已返回来表达，失败仍能触发；有意观察拒绝的检查以请求到达日界或资金门槛为触发。并发观察对照共同流水和两个请求的提交结果。既有截点下真正无原始行与过滤后无计息本金是两个条件；常规生产生命周期不删除截点的入账行，前者单独标记可达性。可穷尽运行只验证枚举的日历、费率和操作。未覆盖批处理 DTO 按截点裁剪路径、多币种与跨账户转账、人工和财政周期、锁等待或底层数据库错误，以及授权与实际账务科目配置。现金分录用交易 ID、日期、方向、类型和总金额标识，透支分录在不同会计科目间的拆分不展开。固定费用、有效减免和冻结资金用样例中适用的活动配置；费用结转、历史冻结/解冻和透支金额变化触发的交易换号未展开。同日交易模型按创建身份顺序处理；取款手续费和提款使用相邻身份，现金分录核对忽略各分录写入次序。该版本的 DTO 专用路径见 provider `portfolio/savings/domain/SavingsAccountAssembler.java:390–414` 及 savings `portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java:59–189,231–356`。

## 本地验证

使用包内 `./tlc`，版本 `2026.12.06.053005`，单 worker。将交付的 TLA+ 与配置复制到包内临时目录，依次附加校准不变式和核心业务不变式。类型、全量路径逐日利息、全量路径运行余额及分录、未结息新账户和会计资金门槛检查完成，共 24 个初态、192 个生成状态、165 个不同状态，深度 10。静默期核心检查触发反例，起始存款为 10,000 分且 2 月 1 日已有入账，2 月 3 日计算后限制窗口的应计为 0 分，全量为 80 分。上述结果来自有界模型。交付配置仅启用类型检查，业务及各自可达性由外层扫描分别启用。
