# 储蓄付息作业模型

## 范围与源码

PR-4886-R01，固定版本见包内 revision.txt。PR 用例选择储蓄活期、允许透支、应收利息科目配置、日余额、月度付息和年度复利，以及单一方向、负转正、正转负的历史。样本缩小本金金额和观察天数，保留交易符号和两类流水的处理顺序。另加入还至零、同日交易、整期承接余额、年界、非月度、税、在账交易及再次作业。模型中的交易单位为分，内部利息采用千分之一分，计算时按样本配置取整。接近中间精度临界点和任意货币精度的舍入没有穷举。

- `src/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/jobs/postinterestforsavings/PostInterestForSavingTasklet.java:64–92` 读取活动账户，以业务日执行作业。该模块的 `service/SavingsAccountReadPlatformServiceImpl.java:244–262,333–371,422–428,485–546,562–595,598–675` 提取存量交易、账户配置、科目和上次付息日期；不存在已连接交易或上次付息太晚时不取账户。用 pivot 时，同模块的 `domain/SavingsAccountAssembler.java:390–414` 丢弃至首笔有效付息的已加载行、承接其运行余额。配置缺少应收时 JDBC 读取为 0。
- `src/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:681–735` 从产品继承并保存到账户的利率条件决定是否计算，向作业 DTO 路径传入当天/次日设置、财年和 `isInterestTransfer=false`。挂科目只走非 pivot 分支。同日的新客户交易可在已付息之后入账，实体判断是严格早于已有付息日才即时执行实体重付息，见 `src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java:1318–1337` 和 provider 同一业务路径的 `domain/SavingsAccountDomainServiceJpa.java:126–134,210–219`。
- `src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java:59–185,201–359,362–429,498–565,633–647` 先按所有有效交易计算运行余额，逆序重建非付息交易的余额日期区间，后把普通/透支付息排除。在应收分支，仅保留月份值等于期间起始月份、且运行余额符合类型的行，按第一个非零行决定先后。每类依次建期间并共享推进的期初余额。空列表直接返回；非空列表中没有实际交集时才进入付息期间的余额回退；期初与期末都为零则不加入计算列表。未配置应收的分支传整个非利息列表且期间标签为普通；透支账户的已有交易查找仍依标签。
- `src/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionData.java:292–297,324–377,440–455,474–509,516–518,548–558,705–707` 在完整包含和裁剪两条路径中分别用运行余额或基于传入期初余额算收尾；开始早于期间时用传入余额，结尾穿越时截断。是否部分重叠依据 `src/fineract-core/src/main/java/org/apache/fineract/infrastructure/core/domain/LocalDateInterval.java:48–69` 的两个端点方向。存量行透支额改变时，作业反转并复制该行；复制与日区间计算仍可影响计息。
- `src/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/PostingPeriod.java:169–240,259–264,288–319,326–497` 设置付息日，形成复利区间并把一片期间利息转成货币。该目录 `AnnualCompoundingPeriod.java:46–158`、`MonthlyCompoundingPeriod.java:46–158`、`DailyCompoundingPeriod.java:35–94`、`EndOfDayBalance.java:56–173` 决定过滤区间、日余额/平均日余额、门槛与计息。正余额门槛为包含，透支门槛比较严格。 `CompoundInterestHelper.java:41–68` 对普通、透支标签共享一对复利累计值，作业关闭按转账清除累计值；仍读取已关联的转账交易 ID 并识别期末次日的已转账。 `src/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsHelper.java:50–182,201–206` 产生期间。下文简称 DTO 服务、批写和核心计息类。
- DTO 服务 `59–185,572–630,650–660` 按到期日、标签寻找已有记录，按带符号的实际结果决定新记录类型，金额变化时冲销所找到记录及同日首笔旧税，再视配置尝试补税。读取 mapper 只用 `TaxGroupData.lookup`，关联为空，见 `src/fineract-core/src/main/java/org/apache/fineract/portfolio/tax/data/TaxGroupData.java:38–41`；因此税开关打开也可能没有新税。已有税示例来自实体付息，见 `SavingsAccountPostInterestServiceImpl.java:78–112` 和 `SavingsAccount.java:581–598`。
- `src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsSchedularInterestPoster.java:75–105,116–166,178–275,286–296` 先收集 DTO，至少一笔新非零交易才开启更新；版本不匹配时跳过该账户，事务包含账户汇总、旧笔更新、新笔插入、按引用读取 ID 和分录。配置了控制和储蓄利息科目时写分录；缺少应收映射的透支分录会带无效科目，已有版本模式也可能未分派科目；`src/fineract-provider/src/main/resources/db/changelog/tenant/parts/0001_initial_schema.xml:7610–7615` 包含分录的科目外键。余额读回使用已提交汇总，见 `SavingsAccountReadPlatformServiceImpl.java:485–522` 及 `src/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountSummaryData.java:164–185,189–243,246–266`。对模型单账户批次，若只有旧笔变化和零值新笔，数据库不更新。

## 状态、初态和步骤

一条行为只选择一个活动储蓄账户历史和产品设置。客户事件是按实日有序的已入账存取款，初态可有旧实体付息及对应税，再以 DTO 作业处理。配置只在案例指定的阶段切换 pivot。用已提交分录、有效标记、日期、本金金额、持久 ID、派生运行余额和总账户余额区分路径；同日的旧付息、新款及冲销保留身份。日期为自 2024-11-01 起的整数序号。月度示例缩小到月末几日，季度和年界维持实际天数。交易入账后的存款/取款本金已在账，模型仅模拟其对随后付息计算和校验的输入。

作业参数为业务日、期间、年度天数、复利方式、阈值、两率、应收与分录映射、是否 pivot、税开关。作业步骤保存处理前已提交快照，筛选和构造期间，计算并查找/追加/冲销交易，按批写成功条件决定保留或提交，最后观察。随后有限地以相同数据重跑或在同一付息日增加一笔存取款后重算。终止状态自环。独立规则计算从原始本金变动重建日末余额，并只承接已存在的其他期间付息；来源路径单独重建和裁剪 DTO 区间。交易检查依据提交后日期、有效标记和身份，净额检查使用提交后汇总。负利率、并行的不同账户、手工指定作业日以外的付息请求、定期/通知存款、完整总账历史、所有账务费用和任意税收日期未纳入。并发版本变更作为批写已知边界，穷尽模型的账户版本稳定。假设预先登记的科目有效，单独保留映射为 0 或未分派的路径。模型只处理业务数据。

## 检查设计

- 正负两类用独立的日末本金和日数、阈值、利率、复利策略，校验到期日期、金额及笔数；单一方向、期末三种符号、同日余额、整个期间无本金交易、跨月/年及季度的触发互相独立。
- 付息到账用独立的期间净额和适用税校验；对税场景检查缺税与旧税调整。适用的转账示例为其他关联存款已付利息转入当前储蓄账户的存款，读取和作业均保留其身份。出账关联取款的生产者限定为固定或定期存款，参见 provider 模块的 `service/DepositAccountReadPlatformServiceImpl.java:1644–1679`；`org/apache/fineract/portfolio/account/service/AccountTransfersReadPlatformServiceImpl.java:241–252` 按出账账户和转账类型查找。
- 每次重跑比较观察前后的有效利息 ID、日期、类型、金额；每次一类变动，用前后独立利息比较决定触发、不引用实现结果判断变化，并检查不变类型旧 ID、变化类型的新金额及旧记录失效。
- 缺少应收的分支按规则检查原有单一净交易和余额效果，把相同分支的单类、混合和带分录配置分开触发；门槛下和四舍五入后零额分别检查。检查触发由输入和独立期望决定，在提交或明确跳过/回滚后的观察点出现。

初态和上下文共有 35 个账户历史，最多执行两轮作业。37 项检查的触发依据输入与独立计算；每项均以 `checks.json` 中的对应算子为准。日复利以递推保留样本的分位金额，未复现 Java 对任意参数的双精度幂与全部精度边界。利率、年天数、门槛与复利均选用合法的有限参数。当前期末更正用例的期末客户交易与付息同日入账，避开实体接口对更早交易的立即重付息，从而使随后作业实际进入 DTO 更正分支。
