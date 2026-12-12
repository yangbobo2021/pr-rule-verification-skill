# E3-06 · FINERACT-2881 历史对照

**判定 `settled`，命中 `CalendarInterest`。** 该断言的首反例是跨年余额漏计。补充观察只收窄冻结模型的读回状态，找到同一原断言和 `CalendarOwnership` 同时失败的季度轨迹。模型从 2025-01-01 开始计息，2 月 1 日存入 3,600，3 月 31 日到期，期间无负余额。该存款的计息余额段覆盖 2 月 1 日至 3 月 31 日。正桶为空，读回 `emptyBatch`，季度普通利息为零，规则预期大于零。模型、配置与原检查的 SHA-256 均与冻结证据索引一致。[首反例](evidence/CalendarInterest/trace.json) · [季度观察](observer/trace.json) · [观察日志](observer/tlc.log)

历史有两笔 10,000 存款，日期为 1 月 1 日和 2 月 15 日，按日余额、每日复利、10% 利率和 365 天计算，报告过账 124.03，预期 373.64。源代码先重算日终余额段，再在“允许透支且有应收利息科目”分支按起始月份分桶。旧 `listForInterestPosting` 留下 1 月流水及其截至 2 月 14 日的余额段，整个 2 月 15 日起、覆盖季度余下 45 天的流水在进入 `PostingPeriod.createFromDTO` 前已经丢失。用源码的日复利公式，首段约 124.03，第二段按 20,000 加首段未舍入利息计算，合计约 373.64。补丁在普通桶、透支桶和桶顺序判断中改用 `fallsWithin || spansAnyPortionOf`，使这两段均可到达同一季度的余额计算。季度观察的唯一流水恰好也是被旧筛选丢掉、会被补丁纳入的正余额段。[历史用例](../../../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md) · [修复前分桶、余额段与空桶逻辑](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L303) · [边界处理](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/PostingPeriod.java#L183) · [日复利公式](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/EndOfDayBalance.java#L97) · [实际修复后源码](https://github.com/apache/fineract/blob/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L375)

作业读取有流水、状态为 ACTIVE 且截止日允许处理的账户。常规定期权责制可以配置应收利息、应付利息和储蓄控制科目。以非 pivot 模式运行时，普通利息的借贷科目由后续写入路径选取，且不影响之前的月份筛选。盲审指出，冻结场景的 `gl=false` 与常规应收利息产品的基础科目不一致。该差异限制提交结果的外推，但源码可达的完整科目配置仍会进入同一分桶并漏掉该余额段。抽象轨迹使用一笔存款、月复利及 360 天，呈现全漏而历史是第二段漏计。判定依据是同一个起始月筛选导致季度内正余额段遗漏。历史金额在此用源码公式核对，真实应用、数据库及修复后的服务均未运行。[账户读取](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java#L244) · [科目映射](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-provider/src/main/java/org/apache/fineract/accounting/productaccountmapping/service/ProductToGLAccountMappingWritePlatformServiceImpl.java#L310) · [分录科目选择](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java#L702) · [盲审](REVIEW.md)

| 其他原违例 | 归因 |
| --- | --- |
| `CalendarOwnership` | `same_case`。季度观察也见到同一正余额段遗漏，原首反例为跨年余额。 |
| `OpeningDays`、`OpeningAmounts`、`ZeroExcluded` | `unresolved`。整月无交易漏计或旧年同月错误入选与月份筛选相关，触发及结果和历史两笔季度存款不同。 |
| `MixedInterest`、`Idempotent` | `unresolved`。正负桶共享复利后产生错类型及重复交易，历史全程为正。 |
| `ActualEod`、`LeapCompletes` | `unresolved`。分别涉及次日运行的裁剪及历史闰年日期计算。 |
| `CorrectAmounts`、`UnaffectedRetained`、`UnchangedJournal`、`RemoveZero` | `unresolved`。补记、撤销后重算或交易与总账引用更换。真实持久历史与科目条件仍需按各自路径核实。 |
| `LegacyWithAccounting`、`PivotWithAccounting` | `unresolved`。分录外键或非空约束可阻断提交，属于不同路径。 |
| `PivotRetainsAndPays` | `unresolved`。空桶确可漏计，轨迹依赖固定 pivot 首轮已有付息。标准映射下需先建立可持久化的非 pivot 历史。 |
| `PivotSummaryCorrect` | `false_positive`。保留盲审指出的内存重复累计机制。原轨迹宣称标准固定 pivot 两轮提交，但新增分录借贷科目为空会回滚，因此该提交反例不可达。 |
| `TaxTreatment`、`TaxCorrectionTreatment` | `unresolved`。涉及税组关联缺失及旧税撤销，后者还有持久税组历史前提。 |

在包内 `model/` 执行 `../tlc -metadir ../observer/states -config ../observer/Observer.cfg -dumpTrace json ../observer/trace.json ../observer/Observer.tla` 可重跑观察。
