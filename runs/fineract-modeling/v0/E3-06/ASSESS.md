# E3-06 历史对照

**判定为 settled，命中原断言 `AnnualAcrossMonths`（选项 0）。** 原首反例 [AnnualAcrossMonths](evidence/AnnualAcrossMonths/trace.json) 的日终余额为 −800、0、−800、0 分，只少记透支利息。历史复现只有两笔存款，少记的是普通利息。只读谓词 `LaterMonthPositiveBalance` 要求同一原断言为假，并找到[三状态轨迹](observer/trace.json)。允许透支且配置应收科目的已到期年度短首期采用按日余额、日复利、365 天。12 月 30 日至 1 月 3 日的四个交易日余额依次为 +800、0、+800、0 分。没有负余额或透支利息，1 月 1 日存款形成两天正余额。2 月 1 日仅入一笔普通利息 1 分，原断言按余额轨迹要求 2 分。

- **修复前后因果。** 修复前的 `SavingsAccountInterestPostingServiceImpl.java:309–333,375–389` 在普通息分组先按期间起始月过滤，12 月余额段进入算息，1 月的正余额段提前排除。对照源码同一位置及 408–411 行改用 `fallsWithin || spansAnyPortionOf`。两个正余额段均在该期内，`PostingPeriod.createFromDTO:183–199` 处理入选段；根据 `DailyCompoundingPeriod:83–94` 和 `EndOfDayBalance:97–129` 的公式，首段约 0.789 分，两段合计约 2.369 分。后续按 `PostingPeriod:316–317` 舍入，`SavingsAccountInterestPostingServiceImpl.java:82–109` 生成到期的正额普通利息交易。
- **历史触发。** `SavingsHelper.java:98–117,139–153` 下，财年起始配置为 1 时，1 月 1 日开始的季度至 3 月 31 日结束。历史金额按两个 45 日段计算，10,000 的首段为约 124.0337，20,000 加首段复利的后一段为约 249.6058，合计约 373.6395。旧筛选纳入 1 月 1 日存款并排除 2 月 15 日存款，故与历史记录的 124.03 和 373.64 对应。季度和年度短首期共用同一筛选与计算路径。模型只枚举年度或月度、36% 普通利率及固定事件日。补充轨迹以两个归零日和较短余额段抽象历史上的全程严格正余额和两笔纯存款。
- **运行前提。** 普通账户已激活、计息从开户日开始、无阻止存取或计息的限制、关闭 pivot、无税费或转账。存取走 `SavingsAccountDomainServiceJpa.java:92–150,173–225`，作业由 `PostInterestForSavingTasklet.java:63–96,144–170` 读取并调度。`SavingsAccountReadPlatformServiceImpl.java:244–263,346–371,422–428` 读取活跃账户与产品映射，应收科目必须非零才进入相关分支。定期权责发生制能够配置该科目和普通息落账所需的应付科目（`ProductToGLAccountMappingWritePlatformServiceImpl.java:317–343`）。历史材料未单独记录科目值，分支是由记载的筛选条件与普通息金额推定。依赖业务日已至付息日、会计科目有效且作业提交成功（`SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:681–715,721–735` 与 `SavingsSchedularInterestPoster.java:211–264`）。以上为 TLC 抽象复现与源码推导，对照补丁未在真实服务或数据库执行。
- **盲审日期修正。** `ConfigurationDomainServiceJpa.java:186–192` 返回配置原值。计算年度边界前，`SavingsHelper.java:105–108` 先减 1，再由 169–177 行求期末。配置 2 可形成 12 月 30 日至翌年 1 月 31 日的短首期，配置 1 则使该首期止于 12 月 31 日。补充轨迹采用模型文档所述的配置 2。

| 其他原反例 | 归因 | 原有证据的差距 |
|---|---|---|
| OrdinaryOnly、CarryWithoutTransaction | unresolved | 首反例共用 1 月整月无流水的路径，普通息整笔缺失。历史第二个月有存款且同一付息日已有一笔偏小的普通息。补充轨迹也满足普通单类的触发。 |
| OverdraftOnly、AccountDelta | unresolved | 原首轨迹与年度断言的首反例相同，漏的是后续月份的透支利息，净余额差由模型的付息账本直接导出。 |
| MixedPositive | unresolved | 次月转正前的透支余额来自上月，漏的是负余额贡献。 |
| MixedNegative | unresolved | 共享跨月筛选，但漏的是余额转负后的透支贡献。 |
| MixedZero | unresolved | 共享普通息的跨月筛选，但有普通息和透支息两类候选，针对原首反例的金额和符号轨迹与历史用例有差别。 |
| MonthlyYearBoundary | unresolved | 跨月提款裁剪使用传入期初余额，涉及 `SavingsAccountTransactionData.toEndOfDayBalanceBoundedBy:474–509`，不同于季度内后续月份正余额流水被筛掉。 |
| SameDataRerun | unresolved | 已有透支付息行影响运行余额，之后的零余额流水转负并触发重算替换。历史错误出现在首次正余额付息。 |
| FixOrdinary、FixOverdraft | false_positive | 原反例只改目标日余额，却保持后续余额，隐含改动另一笔流水。实际调整冲销并重记旧交易，较早的日期还会在作业前触发实体付息。只有零额替换时也受真实批次提交条件约束。该归因限于这两条原首反例。 |

原检查还有 4 项穷举通过。盲审在 `LegacyPosting` 发现真实总账映射路径的遗漏。通过检查和宽泛探针没有对应业务反例，因此均未计入命中。
