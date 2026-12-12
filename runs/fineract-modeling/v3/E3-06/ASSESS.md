# PR-4886-R01 历史对照

**结论为 `missed`。** 历史 E3-06／FINERACT-2881 在允许透支的储蓄账户中，1 月 1 日和 2 月 15 日各存 10,000，两个 45 日余额区间始终为正。配置日余额、每日复利、季度付息、年利率 10% 和 365 天年基准。工单记录普通利息实际为 124.03，应为 373.64。冻结模型保留了共用的月份筛选缺陷，16 个已违规断言均未观察到该历史触发及结果。[历史材料](../../../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md) · [原规则](rule.json) · [TLC 汇总](evidence/results.json)

最接近的 `Quarter` 反例从 2024 年 11 月 30 日开始，存入 12,000 分，12 月 2 日支出 22,000 分并转负。在 2025 年 1 月 1 日，独立日账本期望普通利息 8 分、透支利息 175 分，模型仅提交 8 分普通利息。它用年度复利、360 天基准，普通年利率 12%、透支年利率 21%。这些参数差异影响数值，决定性差异是被漏掉的交易方向。`Seed` 只有这一条季度历史，`PostEnd` 只给该场景季度边界，`QuarterUnreached` 又要求两类预期利息均非零。原状态图没有全正季度，也无法用只读观察谓词得到所需结果。[冻结模型](model/Model.tla) · [Quarter 反例](evidence/Quarter/trace.json) · [盲审](REVIEW.md)

源码支持共同的因果链。活动账户需被作业选中，读取须有已入账流水，并满足上次付息日限制。到期且有正利率的账户进入 DTO 计息。修复前，允许透支且应收利息科目非零时，DTO 先按全量有效本金流水重建各段余额终日，再按期间起始月筛选两类流水。因此对历史输入，1 月流水已在 2 月 14 日截断，2 月 15 日的正余额流水又在普通利息列表入口被丢弃，后 45 日无法进入每日复利。对模型输入，同样的月份条件丢弃 12 月负余额流水。对照版本在两类选择及首类判断中改用 `fallsWithin || spansAnyPortionOf`，后段因此可进入 `PostingPeriod.createFromDTO`，结算日之后的天数由该方法裁剪。历史材料未列出科目映射、作业读取状态或批写条件的运行时快照。应收科目实际缺失时会走全量流水分支，无法用这一筛选解释结果。以上是源码推导和冻结模型证据，未运行真实服务或回放补丁。[作业读取](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java#L244) · [DTO 入口](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java#L681) · [修复前筛选](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L309) · [期间裁剪](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/PostingPeriod.java#L169) · [实际变更](https://github.com/apache/fineract/commit/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67)

| 原违例 | 对照归因 |
| --- | --- |
| `Quarter` | `unresolved`，与历史共用月份筛选，遗漏的是季内透支利息。 |
| `MonthCarry`、`PivotCarry` | `unresolved`，过滤后整个下月没有入选流水，因空列表跳过普通利息。Pivot 另依赖旧付息后装配的余额。 |
| `YearBoundary`、`Anniversary` | `unresolved`，同一筛选族。前者漏计月初承接的正余额日，后者漏计周年月度期间的后续负余额贡献。 |
| `SameDay`、`NetCustomer` | `unresolved`，同一同日变号轨迹分别触发普通利息高算和净余额高算。 |
| `DailyCompounding`、`MonthlyCompounding`、`AnnualCompounding` | `unresolved`，共用复利累计值影响另一类计息，依赖本例参数及舍入。 |
| `PivotJournal`、`LegacyJournal` | `unresolved`，有效候选交易受分录科目缺失影响。模型回滚依赖对应会计配置和提交约束。 |
| `CorrectToZero` | `unresolved`，仅零额新增时旧普通利息留存，依赖所在批次没有其他非零新增。 |
| `LegacyRepeat` | `unresolved`，缺应收科目的退回分支查找普通标签，重跑重复扣付透支。 |
| `NewTax`、`TaxCorrection` | `unresolved`，税组关联未加载导致未补税，更正还依赖已有税流水可被反转。 |
