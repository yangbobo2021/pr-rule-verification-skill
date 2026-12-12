# E3-06 · FINERACT-2881 修复后模型对照

季度漏计轨迹在修复模型中仍可触发，原 `CalendarInterest` 和 `CalendarOwnership` 在此轨迹及原有全量日历样本中通过。

对照冻结修订 `d99bf9eb6b6a78625c4e432536221dced36647a2` 与生产修复修订 `ddfe071a1b851fcb0c90c0a8cfea6e575541bf67`。本次复用冻结状态空间与检查，只替换拆分正负利息桶时选择流水的条件。冻结输入、初态、业务断言、触发探针、配置和检查清单均按原样使用。`Model.cfg` 和 `checks.json` 已与冻结文件逐字节核对。

## 实现映射

| 生产改动 | 冻结源码 | 修复源码 | 模型 |
| --- | --- | --- | --- |
| 透支桶筛选 | [第 365–367 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L365) | [第 365–367 行](https://github.com/apache/fineract/blob/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L365) | `matching` 供 `negative` 使用 |
| 普通桶筛选 | [第 380–385 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L380) | [第 380–385 行](https://github.com/apache/fineract/blob/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L380) | `matching` 供 `positive` 使用 |
| 确定先处理的桶 | [第 395–402 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L395) | [第 395–402 行](https://github.com/apache/fineract/blob/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L395) | `primaryNegative` 仍取第一个符合条件的非零余额 |
| 复用期间交集判断 | [现有 DTO 取段，第 183–199 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/PostingPeriod.java#L183) | [新增助手，第 408–411 行](https://github.com/apache/fineract/blob/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L408) | `TakeSegments` 原有的两项闭区间判断提成辅助谓词供 `Buckets` 复用 |

冻结版 `Buckets` 的筛选比较交易月份数与期间起始月份数。修复版纳入余额段两端均在期间内，或余额段包含期间任一端点的非零流水。DTO 与闭区间的精确定义见 [SavingsAccountTransactionData 第 516–518、548–557、705–707 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionData.java#L516) 和 [LocalDateInterval 第 56–69 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/infrastructure/core/domain/LocalDateInterval.java#L56)。余额段末日沿用原 `BalanceSpans`，对应生产作业按下一笔有效非付息交易日期减一天、最后一笔延至计算截止日。在有透支权限和应收利息映射时才走拆分路径，单桶分支继续使用整份流水。 [冻结余额段第 633–646 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L633) · [修复余额段第 638–651 行](https://github.com/apache/fineract/blob/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L638) · [拆桶及单桶第 303–341 行](https://github.com/apache/fineract/blob/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L303) · [修复模型第 184–242 行](model/Model.tla#L184)

## 验证

用包内 `./tlc` 在两个临时目录分别载入两版模型，同一轮仅附加一个检查到临时配置。`TriggerAbsent` 只按已到期的首轮季度读回、透支和应收配置、正余额流水落于期间内较晚自然月且本期无负余额来识别历史触发。它在两版均可在读回状态为假。`TriggerAbsent \/ CalendarInterest` 和 `TriggerAbsent \/ CalendarOwnership` 检验该同一触发状态上的原断言。原 `QuarterlyPositiveOmission` 观察从原文件载入。

| 检查 | 冻结版 | 修复版 |
| --- | --- | --- |
| `TypeOK` | 通过 | 通过 |
| `CalendarUnreached` | 有反例，日历断言的触发可达 | 有反例，日历断言的触发可达 |
| `TriggerAbsent` | 有反例，季度首轮读回触发 | 有反例，同一季度首轮读回触发 |
| `CalendarInterest`、`CalendarOwnership` | 有反例，首个均为 `yearCarry` | 均通过 |
| 季度触发上的 `CalendarInterest`、`CalendarOwnership` | 均有反例 | 均通过 |
| 季度触发以外的 `CalendarInterest`、`CalendarOwnership` | 均有反例，首个为 `yearCarry` | 均通过 |
| 原观察 `QuarterlyPositiveOmission` | 有反例，季度正利息未入账，金额和日归属断言同时失败 | 通过 |
| `OpeningDays`、`OpeningAmounts` | 均有反例，首个为 `carryPos` | 均通过 |
| `ZeroExcluded` | 有反例，`oldSameMonth` 误入当年 1 月 | 通过 |

两版 `TypeOK` 全量遍历各生成 292 个状态，共 245 个不同状态，最大深度 12，待处理队列为空。季度反例链为 `ready → loaded → calculated → readback`。账户的计息期从 2025-01-01 起，2 月 1 日单笔存入 360000 分，余额段延续至 3 月 31 日。冻结版无利息计划，读回为 `emptyBatch`。修复版将 59 天的正余额段纳入普通桶，读回为 `committed`，3 月 31 日有一笔 5924 分的普通利息且无透支利息，余额为 365924 分。`yearCarry` 同样改由覆盖 2026 年 1 月的余额段继续计算，1 月 31 日新增普通利息 3101 分。

## 覆盖边界

`change.diff` 的三个筛选位置都映射到同一个分桶步骤。取段及裁剪、复利、算息、入账和总账提交仍使用冻结模型的既有实现。冻结季度样本使用一笔存款、360 天年基数、历月复利以及抽象的总账配置。历史案例使用两笔存款、365 天基数和每日复利，单独比较了 124.03 与 373.64 的实务金额。当前对照只检验同一个跨月筛选机制，未把历史参数加入输入域。生产服务、数据库及真实会计科目组合均未运行。生产改动集中在选择流水。次日运行时裁剪仍使用桶期初余额加当日款项，两个桶仍共用复利状态，历史期末日的日期构造仍使用业务年的月天数。交易更正及总账提交仍沿用冻结模型的抽象。 [裁剪第 474–509 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionData.java#L474) · [复利第 41–68 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/CompoundInterestHelper.java#L41) · [历史期末第 508–538 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/PostingPeriod.java#L508)
