# PR-4886-R01 储蓄付息作业

## 范围和源码

建模对象为一个激活的普通储蓄账户与它在日终批处理数据库中的有效交易和客户余额。使用产品／账户的普通及透支利率、年天数、门槛、每日或每月复利和期末／次日付息。配置含应收映射、无应收映射、未启用透支及两类利率均零的分支。期次使用真实连续日序及真实月末日期，包含跨月、跨年、隔年的同名月份，以及 3 月为财年起始月的季度期次。

| 路径（模块内，根前缀为 `src/`） | 实际职责 |
| --- | --- |
| `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/jobs/postinterestforsavings/PostInterestForSavingConfig.java` 64–74，`PostInterestForSavingTasklet.java` 64–96、144–170 | 作业入口、有效账户读取、工作批次调用 |
| `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java` 243–263、284–297、347–371、525–529、562–589、598–674，`../domain/SavingsAccountAssembler.java` 390–414 | SQL 交易内连接、已付日期最多为昨天、应收映射及账户参数，通过枢轴读取时取首笔有效利息的余额并裁掉前缀 |
| `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java` 680–735 | 利率入口守卫、业务日和期末模式、DTO 草稿与分录科目选择 |
| `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java` 59–185、201–228、235–348、362–421、498–565、584–647 | 重算流水及余额覆盖区间。应收路径只比月份号并按运行余额正负分流，首个同月非零流水决定先后，两个流串用起始余额，空流提前返回，开闭均零的 DTO 期间被丢弃。无映射入口用完整交易集合和普通标签。按日期和流标签寻找旧交易，实际金额符号决定新交易类型，普通非负包含零，旧税按同日匹配 |
| `fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionData.java` 292–297、324–365、440–455、474–519、548–558、705–707 | 交易工厂，完整覆盖时存取款取运行余额，裁切时起点在期内可改为由串行开余额加减交易额，起点跨入新期时保留传入余额。同日多笔的非最后记录可以有零贡献日 |
| `fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsHelper.java` 50–95、127–153、199–202，`interest/PostingPeriod.java` 169–240、259–268、288–363、478–484 | 生成期次与付息日，将流水转换为余额段，有输入却无相交余额段时产生回退余额，按复利期切分与舍入 |
| `fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/EndOfDayBalance.java` 63–129、139–173，`DailyCompoundingPeriod.java` 44–94，`MonthlyCompoundingPeriod.java` 114–172，`CompoundInterestHelper.java` 41–65 | 余额段计息，非负门槛含等值，透支门槛为严格大于绝对值。共享已复利与未复利金额，余额加上已复利金额后选择利率。月内按天数线性，每日模式同一余额段内每日复利 |
| `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsSchedularInterestPosterTask.java` 43–50，`SavingsSchedularInterestPoster.java` 75–105、194–275、278–296 | JDBC 事务，非零新交易才触发单账户批次写入，按版本更新汇总，写入新交易和旧交易撤销再按引用号回读。SQL 版本不符会跳过。计算和持久化异常会使事务回滚 |
| `fineract-core/src/main/java/org/apache/fineract/portfolio/tax/data/TaxGroupData.java` 30–41 | 计划作业只用 lookup 装入税组标识，税组关联为空。读取已有交易的税明细未补全税组关联，作业的税创建守卫因此失败 |
| `fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountSummaryData.java` 164–185、203–243、246–266 | 普通、透支与税合入账户汇总，枢轴模式通过旧汇总加本批增量 |
| `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java` 1318–1337，`fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountDomainServiceJpa.java` 120–150、203–226 | 期末付息已经完成后，可在同一交易日期存取款。严格早于付息日才走实体自动补记，同日只重算实体汇总并保存流水，随后由下一次作业检查是否更正 |
| `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountPostInterestServiceImpl.java` 46–158，`fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java` 581–597、696–796 | 手工／历史收支触发的实体路径使用单个未分流余额流，另有转账、撤销记录与存款期限规则，和作业 DTO 实现分别处理 |

## 初态、事件与独立期望

初态从有限的已提交存取款历史选择。初始金额带有收支符号，期初余额来自激活后的交易或上一期的余额，启用透支的账户具有充足额度。税的历史案例先按实体路径对单一固定正余额计算普通利息和适用税，再在已付同日存款。其余历史从尚未付息的已提交存取款开始。状态保留交易种类、日期、顺序、金额、撤销与身份，及已提交汇总、业务日、上次付息日期、版本和工作阶段。先读取作业快照，再计算有序流水、符号流和草稿，随后按非零插入及版本相符条件提交、观察数据库。读后并发存款案例包含一个已成功提交的业务写入，作业持旧版本时跳过持久化，也探索没有该并发写入的正常路径。一次或两次作业足以检查首次付息、同一业务日或下一业务日的同数据重跑、前缀式枢轴重读和同日存取款后的重算。修改历史用同日追加事件实现。其金额、日期和提交顺序由具体输入决定。作业入口只计算到指定业务日，未到付息日期的期次不产生交易。正常终点自环。

独立期望从原始存取款逐日求实际余额。每个日期只落在独立日历的一期。零余额跳过，正负本金各自累计及滚动复利，分别舍入。付息结果校验每种交易数量、日期、金额、身份是否持续有效以及客户净变化。用正、负、零三种期末与双类轨迹组合，正负单类、利率和门槛控制，不交易但有期初余额，跨期及季度。无映射分支用单余额流的正、负与混合历史校验类型、金额和净额。预扣税用一个配置了有效费率和组成项的产品测试，独立期望依据普通利息金额。覆盖首次作业付息及作业更正先前实体付息所产生的税，后者需要能找到原有税交易且新旧应扣金额有变化。作业传入 `isInterestTransfer=false` 和禁用复利转出开关，因此未建模外部关联合同的转账执行。

## 有界化和缺项

日余额案例仅包括存取款和生成的普通、透支及税。金额单位为分，利息用千分之一分的中间定点近似源代码九位小数，使用半进位样本。金额和日期边界仅代表可执行案例，临界小数和其余币种舍入未穷举。无费用、冻结、手工付息日、日均余额计息、其它复利频率、关账户和会计分录余额验证。排除输入错误及外部数据库故障。只模拟单账户写入以及账户版本冲突，未模拟整批回滚、多工作批次的相互依赖或脏读。交易快照在一次作业内使用单一业务日。

每项检查都有单独的场景触发算子，布尔值为假时证明场景确实到达。触发依据来源日期、配置和独立期望，除重跑与更正所需的已持久化旧交易外，触发不依赖被检结论。模型反例反映此有限源代码投影下的行为。

## 校验记录

本包 `./tlc`（TLC 2026.12.06.053005）以 `out/Model.cfg` 三行配置完成类型和死锁检查，生成 236 个状态，198 个不同状态，搜索深度 9，队列为空。复制模型后为每个 `checks.json` 算子分别追加一行 `INVARIANT <算子名>`。28 个场景均达到触发，28 个性质各得到 14 项通过与 14 项反例。每次运行用时小于 120 秒。

下表保留可重复获得的首条反例路径。除重跑和枢轴案例需先进入下一业务日外，各路径依次执行读取、计算、发布。

| 首次反例的案例 | 检查 |
| --- | --- |
| `alias` 隔年同月有流水 | 单类金额和有效交易 |
| `sameDay` 同日先存 3,000 分又取 6,000 分，第 4 日存 6,000 分 | 期末正余额、真实日终余额与净额。普通实际 9 分、期望 3 分，透支实际和期望均为 18 分 |
| `gap` 第一期间持有正余额，次期无流水 | 全期余额延续与跨月 |
| `pivotGap` 首次已有普通付息，再按枢轴启动无流水的新期 | 枢轴余额延续 |
| `year` 年末和次年首月均有收支 | 跨年贡献日 |
| `quarter` 季度后段跨月且发生余额变化 | 季度合计 |
| `threshold` 两种余额恰好碰到各自门槛 | 配置门槛 |
| `daily` 同月正、负、正的连续轨迹 | 每日复利 |
| `legacyDebit` 无映射且首轮产生透支付息，下一业务日重跑 | 重跑再次新增透支利息，原交易仍有效 |
| `taxInitial` 首次作业付息带适用税组 | 应扣税未产生 |
| `inheritedTax` 已有实体普通付息 12 分和旧税 1 分，同日存款后重算 | 普通付息更正为 17 分，旧税撤销，新税未产生 |
