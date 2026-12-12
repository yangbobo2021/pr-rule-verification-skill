# E3-06（FINERACT-2881）修复后模型对照

冻结模型对季度内错月份的正余额流水漏选敏感。相同场景在修复前后均可达，第 16 日的存款从未参加普通利息分流变为参加。原账面断言 `QuarterDates` 在两版均有反例。修复后的冻结混合余额样本仍有普通余额裁剪和分流间复利的偏差。

## 源码与模型对应

| 输入版本 | 生产实现 | 对应模型 |
| --- | --- | --- |
| 修复前 `d99bf9eb6b6a78625c4e432536221dced36647a2` | 普通和透支流水筛选及首类判断都比较交易日与期初的月号。排除期内不同月份的流水，也无法据此区分不同年份的同名月份。 [筛选与首类判断，第 362–405 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L362) | `Distribution` 从交易日与期初同月的非零余额段生成两组，以首个非零余额的符号决定顺序。 [冻结实现，第 188–196 行](../../../v1/E3-06/model/Model.tla#L188) |
| 修复后 `ddfe071a1b851fcb0c90c0a8cfea6e575541bf67` | 普通流在第 381 行、透支流在第 366 行、首类判断在第 396、398 行统一改用 `hasBalanceWithin`。第 409–410 行的助手接受完全落在付息期内的余额段，以及包含付息期任一端点的余额段。 [补丁](https://github.com/apache/fineract/commit/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67) · [新的判断，第 362–410 行](https://github.com/apache/fineract/blob/ddfe071a1b851fcb0c90c0a8cfea6e575541bf67/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L362) | `Distribution` 改用 `HasBalanceWithin`，条件为余额段起日不晚于期末且余额段末日不早于期初。第 192–197 行共用筛选后的非零余额段，覆盖普通、透支及首类三个调用点。 [对照实现，第 188–197 行](model/Model.tla#L188) |

Java 以业务日作为最后一段的结束日期，前段截止到下一笔非利息流水的前一日。交易 DTO 将早于起日的余额段结束日期调整为起日。闭区间重叠与 Java 的「付息期包含整个余额段，或余额段包含付息期任一端点」等价，涵盖边界相等和完全跨越付息期。模型已有这些起止日期，直接用于筛选。 [余额段构造，第 633–647 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java#L633) · [DTO 取整段，第 516–519 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionData.java#L516) · [DTO 余额段末日，第 548–558 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionData.java#L548) · [DTO 端点判断，第 705–708 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionData.java#L705) · [闭区间包含，第 56–69 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/infrastructure/core/domain/LocalDateInterval.java#L56) · [模型余额段，第 176–186 行](model/Model.tla#L176)

## TLC 结果

两版分别复制到包内临时目录，由包内 `./tlc` 运行。每项检查单独使用原配置或追加一条 `INVARIANT` 的临时配置。类型检查两版均穷尽 30 个初态、198 个不同状态，队列清空。两版使用相同的 [场景谓词](focus/Trigger.tla#L15) 和[分流检查](focus/DistributionCheck.tla#L14)。

| 检查 | 冻结模型 | 对照模型 |
| --- | --- | --- |
| `TypeOK` | 通过 | 通过 |
| 原探针 `QuarterAbsent` | 违规，季度场景可达 | 违规，季度场景可达 |
| 补充探针 `TriggerAbsent` | 违规，分流账户首轮的季度内跨月正余额存款可达 | 违规，同一场景可达 |
| `CrossMonthDepositSelected` | 违规，第 16 日存款的余额段未入普通流 | 通过，该余额段进入普通流 |
| 原断言 `QuarterDates` | 违规，普通 12 分、无透支付息 | 违规，普通 192 分、透支付息 62 分 |
| `FocusedQuarterDates`（`TriggerAbsent \/ QuarterDates`） | 违规 | 违规 |

季度反例在首轮第 34 日完成写入。冻结输入第 1、5、16 日的余额依次为 3,000、−3,000、4,000 分，原断言期望普通 84 分、透支 66 分。原实现排除了第 5 日和第 16 日的异月余额段。对照实现纳入两段，第 16–34 日的正余额段在第 33 日截断，普通流裁剪分支把第 1–4 日留下的 3,000 分作为开余额，再加上第 16 日的 7,000 分存款，得到 10,000 分。之后透支流使用普通流先累积的复利，减少第 5–15 日的负计息本金绝对值。这两个计算步骤仍可令金额偏离逐日账面期望。 [原始季度轨迹](../../../v1/E3-06/evidence/QuarterDates/trace.json) · [源裁剪，第 474–509 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountTransactionData.java#L474) · [源共享复利，第 41–65 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/CompoundInterestHelper.java#L41) · [源计息本金，第 63–85 行](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/EndOfDayBalance.java#L63) · [模型裁剪，第 200–219 行](model/Model.tla#L200) · [模型复利，第 254–288 行](model/Model.tla#L254)

## 覆盖边界

生产差异的三个筛选调用点都映射到同一处实施改动。对照仅涉及该筛选，冻结初态、用例域、裁剪、复利、写入和业务断言沿用原模型，`Model.cfg` 和 `checks.json` 经逐字节比较相同。其他断言未在本对照中逐项复核。包内无独立的 `observer/`。

历史记录是两笔存款、全正余额、每日复利、365 天年基准的季度案例，涉及 124.03 与 373.64 的完整金额。冻结案例只有月复利、360 天基准下的正负混合季度见证，验证的是余额段筛选变化。完整历史金额和生产记账结果不属于本次 TLC 对照的验证范围。 [历史案例](../../../../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md) · [冻结评估](../../../v1/E3-06/ASSESS.md)
