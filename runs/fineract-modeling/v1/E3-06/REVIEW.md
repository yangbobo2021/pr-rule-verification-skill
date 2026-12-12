# PR-4886-R01 独立源码复核

**结论 `revise`。** 固定修订 `d99bf9eb6b6a78625c4e432536221dced36647a2` 支持数条核心计算反例，包括同日多笔后的普通计息虚增、空月缺计和跨月季度遗漏。模型的提交分支省略了同一 JDBC 事务中的总账写入。该写入在枢轴和无应收的现金制配置下有直接可追踪的失败路径，会改变账面反例和通过项。以下 TLC 结果来自包内证据，涉及提交的结论均需满足相应会计配置及成功提交条件。

## 入口、初态和提交边界

- `PostInterestForSavingTasklet.java:64–92,144–170` 的 `execute/postInterest` 选择有效账户并交付工作批次。`SavingsAccountReadPlatformServiceImpl.java:243–263,347–371` 的 `retrieveAllSavingsDataForInterestPosting` 以内连接要求存在交易，最多选取上次付息日期为昨天的账户。非枢轴读取全部交易，枢轴只读截点后缀。模型的已激活、已有流水初态有依据。可用透支额度由 `SavingsAccount.java:1340–1391,3296–3304` 的 `validateAccountBalanceConstraints/minRequiredBalanceDerived` 约束。同日追加存取款走 `SavingsAccountDomainServiceJpa.java:120–150,203–226`，因 `SavingsAccount.java:1318–1337` 严格判定日期早于已付息日而保留旧交易供次日作业更正。
- `SavingsSchedularInterestPoster.java:75–105,194–275,278–296` 的 `postInterest/batchUpdate` 在同一 JDBC 事务中计算、按账户版本更新、插入及撤销交易、按引用号回读、最后写总账。非零新增触发条件作用于整批。版本零行跳过该账户，异常导致本工作批次回滚。账户读取发生在工作事务前，工作事务设置 `READ_UNCOMMITTED`。模型只覆盖一个账户、当前快照上一个已提交的存款、正常完成或版本过期；未验证其它并发写是否递增账户版本、跨账户批次、重试和总账失败。
- `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:706–735` 的 `postInterest/selectAccountId` 仅在非枢轴时赋新交易借贷科目；`SavingsAccountTransactionData.java:112–113` 的字段初值为空。存在储蓄控制和利息支出映射时，`SavingsSchedularInterestPoster.java:127–160` 的 `batchUpdateJournalEntries` 仍用这些科目插入。`0001_initial_schema.xml:112–118,7611–7614` 要求有效且非空的 `account_id`。因此有通常权责映射的枢轴作业无法产生冻结轨迹中首轮已提交付息。若已有其他入口产生的枢轴付息锚点，空后缀遗漏仍有计算依据。
- 合法的现金制配置由 `ProductToGLAccountMappingWritePlatformServiceImpl.java:278–292,310–343` 的 `saveSavingsBaseAccountMapping/createSavingProductToGLAccountMapping` 建立控制和利息支出映射；应收、应付映射来自权责配置。缺失映射由 `SavingsAccountReadPlatformServiceImpl.java:422–429` 的 `extractData` 读为 0；`selectAccountId:721–735` 直接用 0 作为透支贷方或普通借方，导致同一外键失败。无会计映射的产品可跳过该总账分支。由此，无应收的交易兼容和重跑反例不能覆盖正常现金制配置。
- 包内 `TypeOK` 完成搜索，236 个生成状态、198 个不同状态、深度 9。28 个探针均有触发轨迹，业务不变式 14 个通过、14 个终止于首个反例。日余额预期按原始存取款逐日重放，但与实现投影共享月表、利率、日期模式和舍入（`Model.tla:32–53,434–477`）。类型通过只约束模型记录域；真实的空科目、会计制度、交易税明细、转账及批内提交均没有状态。

## 检查复核

下表中“计息服务”指 `SavingsAccountInterestPostingServiceImpl.java`，“交易 DTO”指 `SavingsAccountTransactionData.java`，“写入器”指 `SavingsSchedularInterestPoster.java`。结论针对检查的路径和判据。

| 不变式 | TLC | 源码复核 |
| --- | --- | --- |
| SingleKind | 反例 | **支持。** `alias` 的同月异年流水进入旧期两流，旧期透支流无相交段却按串入正余额回填。计息服务 `listForOverdraft/listForInterestPosting:362–389, appendPostingPeriodIfAny:201–228` 与 `PostingPeriod.createFromDTO:183–240` 支持旧期生成两笔普通利息。该样本需延迟首次作业。 |
| MixedPositive | 反例 | **支持金额反例。** `sameDay` 实际两类仍各一笔；反例由合并判据中的金额触发，与 UsesEndOfDay 为同一轨迹。计息服务 `calculateInterestUsing:309–333` 串接流，交易 DTO `toEndOfDayBalanceBoundedBy:474–509` 复用错误的开余额。 |
| MixedNegative | 通过 | **支持样本。** `mixedNegative` 正段、负段各有贡献，计息服务 `listForInterestPosting/listForOverdraft:362–389, postInterest:82–109` 产生各一笔。条件仅比第一期。 |
| MixedZero | 通过 | **支持样本。** `mixedZero` 两个非零段均入流，最后归零的流水不入流。计息服务 `appendPostingPeriodIfAny:210–225, listForInterestPosting/listForOverdraft:362–389` 不仅依赖全账户期末符号；同流开闭俱零和异号复利仍需单查。 |
| NoEarlyPayment | 通过 | **支持样本。** 计息服务 `postInterest:82–87` 在交易日期守卫内才发付息；`SavingsHelper.determineInterestPostingPeriods:68–93` 仍会构造未到期段，用于其他汇总。 |
| NetEffect | 反例 | **支持。** `sameDay` 实际净变化 −9 分，独立本金期望 −15 分。`SavingsAccountSummaryData.updateSummary:246–266` 将实际普通贷息减透支和税；此轨迹是金额偏差，未揭示汇总方向错误。 |
| UsesEndOfDay | 反例 | **支持。** `sameDay` 首笔 +3000 分虽有零贡献天数，仍推进普通流开余额；末笔 +6000 分跨结算边界裁剪后重加，得到 9000 分而真实日终为 3000 分。交易 DTO `toEndOfDayBalance:440–455, toEndOfDayBalanceBoundedBy:474–509, updateCumulativeBalanceAndDates:548–558`；普通应付 3 分、算出 9 分。 |
| ZeroBalanceNothing | 通过 | **支持样本。** `zero` 只有同日冲抵、无既往复利，零日终行被过滤，零金额草稿也不能触发写入。计息服务 `listForInterestPosting:375–389`、写入器 `batchUpdate:209–241`。 |
| CarryAcrossQuietPeriod | 反例 | **支持。** `gap` 前月存款的余额仍在，次月两个流按月份号选不到行，计息服务 `listForInterestPosting:375–389, appendPostingPeriodIfAny:210–212` 在 `PostingPeriod.createFromDTO:214–232` 的期初余额回退之前返回。 |
| PivotCarriesBalance | 反例 | **条件成立。** `SavingsAccountAssembler.assembleSavings:390–412` 保存已有付息行的余额并裁掉该行，计息服务 `retrieveLastTransaction:457–467, appendPostingPeriodIfAny:210–212` 支持后缀空时漏计；冻结轨迹自行生成枢轴首笔的提交缺少总账前提。另见 `SavingsAccountSummaryData.updateSummaryWithPivotConfig/updateRunningBalanceAndPivotDate:164–185,203–235`，首笔锚点同日的其余利息或税留在后缀，旧汇总再加后缀可重复计量。 |
| CalendarYears | 反例 | **支持。** `year` 的负余额在年末形成，持续到 1 月新存款前。次期按流水月号选不到这段负本金；`alias` 的隔年同月又会误入，见计息服务 `listForOverdraft/listForInterestPosting:362–389`。 |
| CalendarMonths | 反例 | **支持。** 首条是 `gap` 漏月，能反证每一贡献日准确归属，未单独证明有日期被重复计入。计息服务 `appendPostingPeriodIfAny:210–212, listForInterestPosting:375–389`。 |
| QuarterDates | 反例 | **支持。** 财年从 3 月开始，1 月末激活后的首段可到 2 月末（`SavingsHelper.determineInterestPostingPeriodEndDateFrom:105–118,139–152`）；分流使用 1 月号，遗漏 2 月流水。该探针只覆盖跨两个月的首个不完整季度，未覆盖完整三个月及其它非月度频率。 |
| ConfiguredThreshold | 反例 | **支持样本。** `threshold` 真实为 3000、−2900、3000 分，最后 +5900 分被加在同流旧开余额 3000 分上。普通多计并非比较符号错误；`EndOfDayBalance.calculateInterestOnBalance:63–85` 的比较含普通等值、排除透支等值，但其比较对象为余额加已复利额。 |
| ConfiguredDaily | 反例 | **支持样本。** `daily` 最后入账也走裁切且复用错误开余额；`DailyCompoundingPeriod.calculateInterest:76–94` 和 `CompoundInterestHelper.calculateInterestForAllPostingPeriods:41–65` 还跨流携带复利。`EndOfDayBalance.calculateInterestOnBalanceAndInterest:97–129` 用浮点幂和九位小数，模型用定点递推，反例量级支持金额偏差，探针不能单独归因于混用复利。 |
| ConfiguredYear365 | 通过 | **支持样本。** 计息服务 `calculateInterestUsing:263–264,292–332` 转交年天数和两利率给 `EndOfDayBalance.calculateInterestOnBalance:63–85`；该金额样本的普通部分用 360 或 365 舍入后都为 7 分，独立误用普通分母时探针无鉴别力。 |
| NoRateNoPosting | 通过 | **支持。** 写服务 `postInterest:688–705` 要求至少一类有效正利率。仅正余额对照未交叉验证不同符号或仅一类零利率。 |
| NoOverdraftControl | 通过 | **支持样本。** 计息服务 `calculateInterestUsing:309–342` 未启用透支走统一流；单个正余额样本及 8 分净额和正常提交相符。 |
| SeparateRounding | 通过 | **支持样本。** `rounding` 的 2.54 和 7.08 分分别成 3 和 7 分。`PostingPeriod.calculateInterest:288–319` 逐流舍入，但 `CompoundInterestHelper.calculateInterestForAllPostingPeriods:47–53` 的复利值共享。该样本未验证复利状态独立。 |
| LegacySame | 通过 | **条件成立。** 计息服务 `calculateInterestUsing:335–342` 的统一流可支持采样金额；现金制真实提交受无应收或应付时总账外键阻断，案例只对停用总账写入分支成立。 |
| ReplaySame | 反例 | **条件成立。** `legacyDebit` 在跨至次日后可读，旧透支行仅在透支标签下命中；计息服务 `postInterest:87–109, calculateInterestUsing:335–342, findInterestPostingTransactionForInterest:621–628` 的统一流标签始终普通，负金额仍新增透支行。在正常现金制总账守卫下无法提交；无会计映射时重复写有源码路径。探针首条是同日 SQL 已过滤，代表性跨日反例和首条探针不同。 |
| CreditCorrection | 通过 | **支持样本。** 计息服务 `postInterest:116–151, findInterestPostingTransactionForInterest:621–628` 使同日普通改为 11 分，原透支仍有效。`recalculateDailyBalances:529–555` 也可按透支占额变化撤销并复制原交易，原类型身份保持并无一般保证。 |
| DebitCorrection | 通过 | **支持样本。** 同一按类型查找和更正路径使同日透支改为 20 分，原普通仍有效。计息服务 `postInterest:124–149` 对旧税按同日匹配；该无税样本未检验只改透支时旧普通对应税是否保持。 |
| TaxInitially | 反例 | **支持。** `SavingsAccountReadPlatformServiceImpl.extractData:525–529,660–674` 只装载税组标识和已有交易的税细项；`TaxGroupData.lookup:38–41` 关联为空，计息服务 `createWithHoldTransaction:584–603` 因此不生成应扣税。 |
| TaxReplaced | 反例 | **支持路径，历史有配置前提。** `SavingsAccountPostInterestServiceImpl.postInterest:78–110` 的实体入口能在期末生成旧利息及税；同日可再存款，次日作业 `postInterest:124–150` 撤旧税，再因税组关联为空遗漏补记。模型旧税初态由显式历史构造，需税有效且正常实体提交。 |
| ZeroCorrection | 通过 | **条件成立。** `zeroCorrection` 通过依赖余额变化使同日 270 分取款被复制，非零复制品才触发提交。计息服务 `recalculateDailyBalances:529–555`、写入器 `batchUpdate:209–241`。若只有撤销及零金额草稿且单账户批次无其余新增，写入器直接返回，旧普通可继续生效。冻结探针未覆盖该分支。 |
| OnlyDueDates | 通过 | **日期算法支持，探针条件不足。** `PostingPeriod` 构造器 259–263 选择期末或次日；不变式只要求已有付息行日期合法，无行时也通过。`DueDatesAbsent` 首条仅命中次日模式，未提供两个模式分别带有效交易的探针。 |
| StaleWriteSkipped | 通过 | **支持限定场景。** 写入器 `batchUpdate:243–264/batchQueryForSavingsSummaryUpdate:286–290` 比较版本，`SavingsAccount.java:142–143` 的 `@Version` 及 `SavingsAccountDomainServiceJpa.handleDeposit:219–226` 支持已保存并刷新账户的存款竞争。模型的单一版本结果无法覆盖并行成功、账户外相关数据改写和 JDBC 批次更新计数返回约定。 |

尚缺利息转账执行及先前转账身份参与计算的验证。作业固定向计息入口传 `false`（写服务 `postInterest:694–704`），但仍获取真实关联交易 ID（计息服务 `calculateInterestUsing:294–296` 和 `PostingPeriod.createFromDTO:202–209`）。也未检查日均余额、其它复利频率、长期连续窗口、透支单类归零、税与透支更正组合及多账户回滚。查询按创建时间排列，计算比较器按提交日期其次 ID 排序（读服务 255–256，`SavingsAccountTransactionDataComparator.compare:28–40`）；新草稿 ID 为空，等日期返回相等。模型一律按提交日和数值 ID 排序，精确的同日多草稿和重读身份需分别约束。
