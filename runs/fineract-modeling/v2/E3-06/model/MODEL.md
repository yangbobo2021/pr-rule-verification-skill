# PR-4886-R01 储蓄付息作业的有界模型

固定修订 `d99bf9eb6b6a78625c4e432536221dced36647a2`。模型以一户处于 ACTIVE 状态的储蓄存款账户为观察对象，正常完成后读回账户余额、有效交易、撤销状态、交易身份及总账引用。这里的执行结果是 TLC 对抽象模型的穷举结果。依据来自包内生产源码，未运行 Fineract 或数据库。

## 核对后的实现路径

- `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/jobs/postinterestforsavings/PostInterestForSavingTasklet.java:64–95,144–169` 按 ACTIVE 账户派工。`fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java:244–263,346–371,422–428,525–530,598–637` 对交易内连，已付息截止日须不晚于业务日的前一日。pivot SQL 保留截止日起的交易。`fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountAssembler.java:390–414` 在已有截止日时截去第一笔有效付息及其之前的行，把该笔账后余额留下作 pivot。两笔同日付息时只有第一笔被截去。`SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:680–735` 的 DTO 重载用普通或获准透支的正利率决定是否计算，并在非 pivot 模式为新交易选择会计科目。
- `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java:498–565,633–646` 按交易日、提交日、ID 生成余额，旧付息先参与余额重算。反向记录的特殊标志在批读 DTO 里没有恢复。有效非付息行之间的间隔决定余额段，包括零余额之后结束前段及同日非末笔零天。衍生透支金额改变可使旧行撤销并产生新 ID，同样适用于付息行。
- `fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsHelper.java:50–96,127–196` 产生闭区间；`domain/interest/PostingPeriod.java:259–263` 决定期末或次日的付息日。`SavingsAccountInterestPostingServiceImpl.java:201–229,303–341,362–420` 按余额符号和交易月份分桶，先处理同月份第一笔非零交易所在桶，空桶原样返回；无应收映射时以全列表和普通标记走同一个构造器。`PostingPeriod.java:169–240` 和 `fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionData.java:440–455,474–519,548–558` 分别执行全落入、相交裁剪、全部在期外时的期初余额补段。首桶期末成为次桶期初，最后一桶期末传给下一期间。
- `domain/interest/PostingPeriod.java:288–319,326–451,454–538` 按复利边界结转并为每桶舍入；`CompoundInterestHelper.java:41–68` 在所有桶之间共用复利状态，作业固定关闭转账引起的复利清除分支。`MonthlyCompoundingPeriod.java:46–153` 区分日余额与平均余额；`DailyCompoundingPeriod.java:44–94` 和 `EndOfDayBalance.java:56–88,97–129,139–166` 按段计日复利。季度、半年复利计算历史日期时用业务年的当月天数，故历史 2023 年 2 月可在 2024 年 2 月执行时遇非法日期。
- `SavingsAccountInterestPostingServiceImpl.java:82–185,572–630` 按到期和（日期、桶标记）找旧账；新交易按舍入后金额符号选择 3 或 17。旧记录同金额保留，异额撤销并新建；纠正可能撤销同日税记录，批读只加载无关联细节的税组（`TaxGroupData.java:38–41`），因此 DTO 流无从计算新税明细。`SavingsAccountSummaryData.java:165–185,203–266` 的全史与 pivot 汇总分别处理，后者两次加列表总额，原本已被存入账户汇总的剩余付息行会重复进入累计额。
- `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsSchedularInterestPoster.java:75–114,116–161,190–275,278–296` 无新非零行时跳过 JDBC；有新增时用版本匹配选择成功账户，再写新交易和旧行更新、回查新 ID、写会计分录。总账门槛要求储蓄控制、储蓄利息两个 ID 都非零。缺应收 ID 的透支贷方会传 0，pivot 模式的新行未设置借贷科目。账户 ID 非空及外键见 `fineract-provider/src/main/resources/db/changelog/tenant/parts/0001_initial_schema.xml:112–118,7611–7615`。模型把违反约束表示为同一事务整体回滚。

## 状态、初态与观测

模型按场景选择产品、计算模式、日期、存取款流水与事件序列。存取款初态通过流水重算出运行余额和衍生透支额。每次作业依次加载和保存读前库快照、计算余额段及两桶金额、执行提交或跳过、读回。随后可在同日或较晚业务日再次执行，也可先补记当日已到付息日的存款。作用于持久账本的同一金额和不同 ID 有区别。终点自环。检查在读回阶段触发，用原始日期、产品配置、请求流水及本轮前的持久记录构造场景条件。

参考算法先按最终日余额拆正负贡献，再按配置各自计算和舍入。跨期间用真实日历边界和每日至多一次的归属；同日交易用末笔。缺映射的已知首次基线按单计算流合并带符号金额。源码固定修订只支持检验该单计算流的实际行为，较早实现的兼容性没有历史证据。金额用分表达，内部用千分之一分，使用半升入；日期用连续整数映射 2023 至 2026 年，覆盖月末、跨年、闰年失败与非月度区间。

模型包含无交易 DTO、已有余额但整期无交易、先正后负与先负后正、期末正负或零、同日多笔、按月和按季或周年及按日付息、期末和次日、两种天数与利率、门槛等于与越过、每日与历月复利、平均余额、错误类型造成的再入、持久 ID 纠正、版本跳过、总账失败和 pivot 裁剪。检查分别观察贡献日和本金利息、到期成功、有效交易种类和笔数、余额、重新入账、更正、税与既有路径。

## 边界

单户和同一 worker，事务及行版本语义按标准条件更新抽象。没有模拟真实并行 SQL 锁、驱动批写返回值差异、任务重试调度或其他账户使仅撤销的账户得到批写机会。模型固定两位小数，输入远离舍入不确定边界，省略 BigDecimal DECIMAL64 和 Math.pow 尾数。费用、反向交易来源、税明细实体或外部转账服务的独立写入、总账分录整行字段没有完整建模。付息实例化日、月、季、半年、年及周年月；复利实例化每日、历月及季度闰年失败。其他复利周期、周年季／半年／年按源码核对，未进入本模型状态空间。源代码可以支持在两类付息都载入且衍生透支额稳定时更正一个 ID；补记业务校验的实库可执行性仍需运行环境确认。

## 具体样本与复现

- 金额均为分。通常以 10% 年利率、360 天、月底复利、期末付息运行。单日余额 360000 应派 100；换成 -360000 应扣 100。月底余额为零的双类控制样本使用 1 月 29、30、31 日的流水 +360000、-720000、+360000。将末笔改为 +720000 或删去末笔可区分期末正、负余额。
- 界线裁剪样本用月底最后一笔存款 +720000，在 2 月 1 日运行次日付息模式。正桶把累计传入的 360000 加到 720000 上，得到 1080000，实际日终仍为 360000。先正后负复利样本则用 1 月 30、31 日的 +36000000、-36000100。实现先结转正利息 10000，再按负桶的 -100 加这份利息。负桶金额约为 +3，查找透支旧记录却追加普通记录。后续业务日重新加载，仍可追加此类金额。
- 复核规则时，对现有两类交易使用同一补记的正末余额与零末余额控制。首轮旧正、负交易均由作业实际产生。次轮补记同一付息日，之后由 DTO 作业纠正。`SavingsAccount.java:1318–1335` 的日期条件为严格早于，`SavingsAccountDomainServiceJpa.java:199–228` 在相等时走纯计算而不触发实体付息。另一份二次作业输入用 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:789–858` 同日期撤销支取；已生效透支交易可能从负桶消失，期间循环不再访问该旧记录。外部实体重算 `SavingsAccount.java:882–951` 对已有、衍生透支额非零且改变的行可撤销并替换。
- 旧税样本允许持久化历史由实体付息路径产生。`SavingsAccountPostInterestServiceImpl.java:69–114` 与 `SavingsAccount.java:581–597` 的历史普通付息 100、税 10 可由实体读到完整税组时创建。新作业在下一业务日从读不到关联的 DTO 重新计算。利息转账样本用按日付息及次日已有的一笔转账支取，覆盖 helper 的转账 ID 命中且立即清复利开关为 false；保留交易检查比较业务 ID 与票面金额。外部税配置统一为 10%，无需在模型内推导税率服务。
- 版本冲突通过读快照后同户版本递增、计算结果携带旧版本、条件更新为 0 来表示。模型在下一次业务日重新加载，从实际旧库重新计算。总账失败通过科目映射和 pivot 开关导出，不依赖任意失败布尔值。

包内 `./tlc Model` 在仅复制 `Model.tla` 和 `Model.cfg` 的临时目录运行。每项判定另向临时配置添加一个 `INVARIANT` 名。触达由对应 `Unreached` 断言的反例确认。一份检查未遇到反例只说明此模型的有限样本。未交付临时状态和日志。

TLC 版本为 `2026.12.06.053005`（`ee917f6`）。`TypeOK` 全量遍历生成 292 个状态，发现 245 个不同状态，最大深度 12，待处理队列为空。

31 项业务检查的触发全部可达。12 项通过，19 项出现反例，无 TLC 错误。下表保留各个失败断言的首个读回状态摘要。金额单位为分。

| 失败断言 | 场景与轮次 | 本轮结果 | 持久的有效利息与税记录 |
| --- | --- | --- | --- |
| `MixedInterest` | `contamination` 第 1 轮 | `committed` | 01-31 普10000（ID 3）、01-31 普3（ID 4） |
| `ZeroExcluded` | `oldSameMonth` 第 1 轮 | `committed` | 2025-01-31 普100（ID 3）、2026-01-31 普3101（ID 4） |
| `OpeningDays` | `carryPos` 第 1 轮 | `committed` | 01-31 普100（ID 2） |
| `OpeningAmounts` | `carryPos` 第 1 轮 | `committed` | 01-31 普100（ID 2） |
| `ActualEod` | `bounded` 第 1 轮 | `committed` | 02-01 普400（ID 4）、02-01 透100（ID 5） |
| `CalendarOwnership` | `yearCarry` 第 1 轮 | `committed` | 12-31 普100（ID 2） |
| `CalendarInterest` | `yearCarry` 第 1 轮 | `committed` | 12-31 普100（ID 2） |
| `LeapCompletes` | `fiscalLeap` 第 1 轮 | `calendar` | 无 |
| `Idempotent` | `contamination` 第 2 轮 | `committed` | 01-31 普10000（ID 3）、01-31 普3（ID 4）、01-31 普3（ID 5） |
| `CorrectAmounts` | `cloneUnaffected` 第 2 轮 | `committed` | 01-31 透100（ID 8）、01-31 普300（ID 7） |
| `UnaffectedRetained` | `cloneUnaffected` 第 2 轮 | `committed` | 01-31 透100（ID 8）、01-31 普300（ID 7） |
| `UnchangedJournal` | `cloneUnaffected` 第 2 轮 | `committed` | 01-31 透100（ID 8）、01-31 普300（ID 7） |
| `LegacyWithAccounting` | `receivableFk` 第 1 轮 | `journal` | 无 |
| `PivotRetainsAndPays` | `pivotSolo` 第 2 轮 | `emptyBatch` | 01-31 普100（ID 2） |
| `PivotWithAccounting` | `pivotFk` 第 1 轮 | `journal` | 无 |
| `TaxTreatment` | `newTax` 第 1 轮 | `committed` | 01-31 普100（ID 2） |
| `RemoveZero` | `correctionEmpty` 第 2 轮 | `committed` | 01-31 透100（ID 6）、01-31 普200（ID 7） |
| `PivotSummaryCorrect` | `pivotPair` 第 2 轮 | `committed` | 01-31 普200（ID 4）、01-31 透100（ID 5）、02-28 普5601（ID 7） |
| `TaxCorrectionTreatment` | `taxCorrection` 第 1 轮 | `committed` | 01-31 普200（ID 5） |
