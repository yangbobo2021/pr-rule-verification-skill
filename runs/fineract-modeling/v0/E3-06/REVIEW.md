# PR-4886-R01 储蓄付息独立复核

**结论：revise。** 固定版本的源码支持无交易整期漏息、期首月份筛选漏掉跨月贡献，以及特定流水下重复运行改写透支金额。模型中的年度配置说明需纠正。两条单侧更正反例未经真实修改路径，缺应收科目的通过结论也没有覆盖实际落库。

## 可达性与证据

- 从无旧付息的活跃储蓄账户开始，允许透支、额度足够、无锁定和手续费时，可依次存取形成这些余额。入口是 `PostInterestForSavingTasklet.execute` 64–96 行和 `postInterest` 144–170 行，`SavingsAccountReadPlatformServiceImpl.retrieveAllSavingsDataForInterestPosting` 244–263 行委托读取已入账流水和产品映射，且要求旧付息截止日最迟为昨日。存取路径见 `SavingsAccountDomainServiceJpa.handleWithdrawal` 92–150 行、`handleDeposit` 173–226 行及 `SavingsAccount.minRequiredBalanceDerived` 3296–3304 行。限定关闭 pivot，启用相应利率和会计映射，作业逻辑见 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.postInterest` 681–715 行。
- 三份模型输入的 SHA-256 与 `evidence/results.json` 一致。TLC 的 `TypeOK` 和四条通过检查均穷举 381,840 个生成状态、267,792 个不同状态。其余十二条日志有违反轨迹。十六个 `Unreached` 探针均找到其谓词的见证，其中“找到谓词”和“实际走过对应分支”有以下差别。全部是模型记录，未运行 Java 服务或数据库。
- 下文 `Interest` 指 `fineract-savings/.../service/SavingsAccountInterestPostingServiceImpl.java`，`Poster` 指同目录 `SavingsSchedularInterestPoster.java`。`Read` 与 `Write` 分别指 `fineract-provider/.../portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java` 和 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java`。核心的 `SavingsHelper`、`PostingPeriod`、`EndOfDayBalance`、`SavingsAccountTransactionData` 和 `SavingsAccountSummaryData` 位于 `fineract-core/.../portfolio/savings/`。

## 逐项结论

| 不变式 | 支持程度 | 源码与具体见证 |
|---|---|---|
| OrdinaryOnly | supported | 反例的到期单类是次月普通利息。12 月 30 日 −800、31 日 +800，1 月零笔流水。正负候选均为空，`Interest.listForInterestPosting` 375–389 行及 `appendPostingPeriodIfAny` 210–212 行在期初回填前退出。 |
| OverdraftOnly | conditional | 年度轨迹两段 −800 分别在 12 月和 1 月，中间回零。只选到 12 月，2 月 1 日 1 分而逐日应为 4 分。依据 `Interest.listForOverdraft` 362–371 行，年度日期映射见下。 |
| MixedPositive | supported | 12 月末 −800 延续到 1 月前两天，1 月 3 日转为 +800。反例仅在 2 月 1 日入普通 23 分，负段来自 12 月流水，被 1 月筛选丢掉。`Interest.calculateInterestUsing` 309–333 行、`listForOverdraft` 362–371 行。 |
| MixedNegative | conditional | 年度余额 12 月从 −800 到 +800，1 月 1 日再变 −800。源路径能产生各 1 分，但漏 1 月的 31 个负余额日。`Interest.listForOverdraft` 362–371 行，年度日期映射见下。 |
| MixedZero | conditional | 年度 12 月 −800、+800，1 月 1 日 +1200、3 日归零。两类各 1 分可由源码解释，而应计普通 3 分。遗漏来自期首月过滤。`Interest.listForInterestPosting` 375–389 行，年度日期映射见下。 |
| CarryWithoutTransaction | supported | 同 OrdinaryOnly 的 1 月空组。即使期初 +800，`Interest.appendPostingPeriodIfAny` 210–218 行也无法进入 `PostingPeriod.createFromDTO` 214–231 行的期初余额回填。 |
| MonthlyYearBoundary | supported | 1 月 1 日归零，3 日提款至 −800，区间伸至 2 月业务日。12 月组留下的 +800 作为新段起点，跨界裁剪时减提款 800 得零，随后只有很小的共享复利。故只看到 1 月 1 日两类旧期行。`Interest.calculateInterestUsing` 321–333 行、`PostingPeriod.createFromDTO` 185–199 行、`SavingsAccountTransactionData.toEndOfDayBalanceBoundedBy` 474–509 行。探针只检查跨界配置已到期，并未要求有跨界贡献。 |
| AnnualAcrossMonths | conditional | 年度付息在生产配置值 2 时到 2 月末。12 月 30 日至 1 月 31 日、2 月 1 日入账的轨迹需配置值 1，默认亦为 1。映射纠正后，1 月 −800 段仍被 `Interest.listForOverdraft` 丢掉。`SavingsHelper.determineInterestPostingPeriods` 68–84 行及年度分支 169–177 行，`ConfigurationDomainServiceJpa.retrieveFinancialYearBeginningMonth` 186–192 行。探针未要求第二个月有实际贡献。 |
| LegacyPosting | contradicted | 首次候选确实使用完整流水及单个带符号金额（`Interest.calculateInterestUsing` 335–342 行、`postInterest` 98–107 行），但探针恰为净额舍入零，且仅限首个非零期末。现金制可同时具备储蓄控制及储蓄利息映射而无应收（`ProductToGLAccountMappingWritePlatformServiceImpl.createSavingProductToGLAccountMapping` 317–330 行及基础映射 276–292 行）。`Read.extractData` 422–426 行取缺失应收为 0，`Write.selectAccountId` 724–730 行仍用 0 作透支总账贷方。若启用两项基础映射且无 id 0 总账账户，`Poster.batchUpdateJournalEntries` 127–160 行触发 `0001_initial_schema.xml` 7611–7614 行的外键，整批回滚。若总账分支跳过，透支候选标志固定为 false，重跑可能找不到已有透支行（`Interest.postInterest` 90–107 行、`findInterestPostingTransactionForInterest` 621–628 行）。 |
| ZeroAmounts | supported | 探针是 −400 恰达透支门槛，严格小于负门槛才计息（`EndOfDayBalance.calculateInterestOnBalance` 68–85 行）。非负零候选可以暂存，`Poster.batchUpdate` 209–228 行过滤零插入。检查只证明这一有界首跑性质，不覆盖旧利息改为零或两侧互相抵销后实际分项仍非零。 |
| NoEarlyPosting | conditional | `Interest.postInterest` 82–87 行和 `PostingPeriod` 构造器 259–262 行支持付息日门槛。模型 `Stage` 180–182 行直接以 `Due` 删掉未来期，探针见证也没有生成未来候选。因此没有验证“算出非零未来候选却不落账”的分支。 |
| AccountDelta | conditional | 反例与年度单透支相同，普通/透支净差按参考应扣 4 分，模型付息行只扣 1 分。改财年值后漏算可行。`SavingsAccountSummaryData.updateSummary` 246–266 行确实以实际有效付息加普通、扣透支及税，`Poster.batchUpdate` 194–203 行提交该摘要。模型 `Balance` 194–197 行从自身账本直接构造摘要，只检测合计漏息，不能独立发现摘要实现缺陷。 |
| SameDataRerun | supported | 日复利反例截止 2 月 2 日，旧付息截至 2 月 1 日，符合 `Read.retrieveAllSavingsDataForInterestPosting` 246–259 行。1 月 1 日已有 1 分透支借记，排序在同账期日普通交易之后（`SavingsAccountTransactionDataComparator.compare` 28–39 行可用提交日定位），使 1 月 3 日存款后的零转负。该行加入负候选并带入复利，2 月 1 日从 2 分改为 3 分的路径可行。`Interest.recalculateDailyBalances` 498–531 行、`listForOverdraft` 362–371 行及 `postInterest` 116–152 行。主要证据为既有行被替换，绝对重跑时间改变的用例不能单靠到期区间数相同排除影响。 |
| FixOrdinary | contradicted | 反例 12 月 31 日 +800→+400，同时强制 1 月 1 日仍 −800，隐含改下一笔提款。模型唯一新增零额，单账户无别的新流水时冲销会被 `Poster.batchUpdate` 211–241 行挡住。单笔 DTO 改写并保留其余余额没有源码入口。`Write.adjustSavingsTransaction` 919–950 行按原类型冲销重记交易，等于旧付息日时走实体算息，不能据模型原样认定作业复现。 |
| FixOverdraft | contradicted | 反例 12 月 30 日 −800→−400，同时强制次日 +800，隐含改下一笔存款；该日严格早于旧付息日，实际修改会先触发 JPA 付息而改变作业起始状态。`SavingsAccount.isBeforeLastPostingPeriod` 1318–1335 行、`Write.adjustSavingsTransaction` 919–961 行及 `SavingsAccountPostInterestServiceImpl.postInterest` 54–57、78–90 行。模型仅新增零额，只有该批成功账户确有其他新行时才能同时落下冲销（`Poster.batchUpdate` 238–264 行）。探针见证是有非零替换的另一轨迹，未验证零额及批次门槛。 |
| FailedWriteAtomic | conditional | `Poster.postInterest` 75–105 行包裹单次 JDBC 事务并抛出累计异常，`batchUpdate` 243–264、286–290 行按版本零更新跳过。模型 `Persist` 242–247 行对失败直接赋回旧行，探针里暂存和旧行均为空，未触发真实写失败或版本竞争。实际还有同一实例的重试与可变 DTO（`Poster` 64、75–94、211–231 行），不能以本检查断言最终重试或整批原子性。 |

## 关键限制

参考逐日读取原流水的持有余额、按类型独立积累，能辨别月份漏段和零余额过滤。但与实现模型共用 `Eligible`、利率和舍入辅助函数（`Model.tla` 42–49、125–134、199–226 行），共用日期/到期算子，不能独立验证这些配置。两种门槛在生产独立读取（`Interest.calculateInterestUsing` 292–300 行），模型共用一个门槛和固定利率。生产按货币精度与租户舍入，日复利带浮点幂和九位小数（`EndOfDayBalance` 63–129 行、`PostingPeriod.calculateInterest` 288–317 行），模型按千分之一分模拟，临界金额需重新核算。范围还省略同日多笔、同月份不同年度、季度/半年/周年付息、已有历史期间、税费、转账、更多会计配置及并行账户。税费修正需补查按同日反转旧税及凭新正额复建的行为（`Interest.postInterest` 111–150 行、`createWithHoldTransaction` 584–604 行）。真实共享的复利状态见 `CompoundInterestHelper.calculateInterestForAllPostingPeriods` 48–65 行。批次摘要可能在事务明细未更新时单独推进（`Poster.batchUpdate` 238–264 行），衍生透支变化也会复制旧行（`Interest.recalculateDailyBalances` 537–556 行）。这些均会影响零额更正、版本分支及可见余额，需把候选、摘要和有效交易分别核对。
