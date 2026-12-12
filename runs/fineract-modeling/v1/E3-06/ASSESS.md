# E3-06 历史对照

**settled · QuarterDates · 选项 0**。原 TLC 反例在季度付息日只写入普通利息 12 分。冻结模型按客户余额逐日计算的期望是普通利息 84 分和透支利息 66 分。普通利息少计的 72 分来自被月号筛选排除的 2 月存款余额段。该断言见证了历史故障的触发和普通利息少计结果。 [原反例](evidence/QuarterDates/trace.json) · [TLC 日志](evidence/QuarterDates/tlc.log) · [冻结模型](model/Model.tla#L434)

历史案例为始终正余额的两笔存款，季度付息、每日复利、年利率 10%、365 天年基准。冻结案例用 1 月末至 2 月末的首个不完整季度，余额依次为 3,000、−3,000、4,000 分，使用月复利和 360 天年基准。它还漏了透支利息。冻结参数不含历史的两笔存款轨迹和 124.03／373.64 金额。 [历史记录](../../../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md) · [模型输入](model/Model.tla#L32) · [盲审](REVIEW.md#L31)

修复前的作业从存取款重算余额覆盖区间。启用透支且应收映射非零时进入分流。普通流水在检查正余额之前先比较交易日期和期初的月号，因此即使期间始终为正，2 月 15 日的存款仍在进入 PostingPeriod 前被丢弃。按历史配置，剩下的 10,000 本金计 45 天约为 124.03。对照版本用 fallsWithin 或 spansAnyPortionOf 筛选余额区间，第二笔存款进入同一季，按 20,000 本金加前段已复利金额计另外 45 天，两段合计约为 373.64。历史记录提供了金额，源码核对了因果，公式复算吻合至两位小数。 [修复前分流](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L309) · [对照筛选](https://github.com/apache/fineract/blob/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L375) · [日复利](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/DailyCompoundingPeriod.java#L76)

作业写入路径要求应付日已到、存在非零草稿、账户版本匹配和适用的总账科目有效。关闭枢轴并配置有效权责科目的活跃账户满足该分支的前提。对照补丁还会让冻结样本中的 2 月正余额段进入普通流，但混合余额段后续裁剪仍可能按普通流此前的 3,000 分开余额加回 7,000 分存款。源码对照确认了历史漏选修复，冻结混合样本的全部账面结果仍受独立的裁剪逻辑影响。本次评估采用包内源码、公式复算和 TLC 证据。 [作业与科目选择](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java#L680) · [批写入](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsSchedularInterestPoster.java#L209) · [余额裁剪](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionData.java#L474)

## 其余原业务反例

| 原断言 | 分类 | 理由 |
| --- | --- | --- |
| SingleKind | unresolved | 延迟作业令同月异年流水误入旧期，旧期出现两条普通交易。与季度漏掉异月余额段有共同筛选缺陷，触发与结果不同。 |
| MixedPositive、NetEffect、UsesEndOfDay | unresolved | 同一天先存后取的混合余额轨迹，后续普通流重用开余额，普通金额算成 9 分，期望为 3 分。两类交易均存在。 |
| CarryAcrossQuietPeriod、CalendarMonths | unresolved | 同一无流水月漏息轨迹，涉及上月余额延续。历史案例由季度内第二笔正存款被丢弃触发。 |
| CalendarYears | unresolved | 次年首月漏掉跨年延续的负余额期间。历史案例少计同季正余额普通利息。 |
| PivotCarriesBalance | false_positive | 原轨迹的第一次枢轴作业直接提交普通息。常规权责配置下新草稿未赋分录科目，非空外键使正常批写回滚。若另有入口建立有效锚点，空后缀漏计仍需单查。 |
| ConfiguredThreshold、ConfiguredDaily | unresolved | 各自的首反例包含正负分流后的开余额裁剪偏差，无法把结果单独归因于门槛比较或每日复利。 |
| ReplaySame | unresolved | 无会计映射时重跑可因普通标签找不到原透支交易而重复写。正常现金制配置的提交另有科目限制。 |
| TaxInitially、TaxReplaced | unresolved | 税组加载缺少关联项，导致新税不产生。更正路径还会撤掉旧税。 |
