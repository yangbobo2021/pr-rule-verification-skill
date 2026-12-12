# PR-4904-R01 独立源码复核

**结论 `revise`。** 受限配置跳过即时冲销，可能留下旧应计和旧总账，源码支持这些反例。应计金额模型漏掉截断存款余额段时的实际分支，导致两个通过项遗漏失败，并使刊出的重跑失败轨迹失真。重跑的空字段故障可由另一条源码可行路径触发。复核针对修订 `69da08b9efd04e15156d3436b5285ab59e259ba7`，依据冻结源码和 TLC 原始证据。

## 可达性、边界和证据

- 普通请求由 `SavingsAccountTransactionsApiResource.java` 的 `transaction` 第 308–325 行进入。写服务 `deposit`、`withdrawal` 分别在 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java` 第 290–325、364–404 行校验并进入事务。按活跃普通储蓄、周期应计、正利率、无透支、许可补录、同一自然月和就近舍入重建初态。作业筛选见 `SavingsAccountReadPlatformServiceImpl.java` 的 `retrievePeriodicAccrualData` 第 376–382 行和 `SavingsAccountRepository.java` 的 `findAccrualData` 第 92–112 行。日余额种子的第 2 日金额 1 可由第 1 日 200、第 2 日余额 300 得出。跨日种子的两日余额均为 300，金额同为 1。
- 受限初态的同月第 2 日零额付息可由手工按日付息具体化。设置次日付息，在第 2 日按日拆分第 1 日的区间，200 余额产生低于半分的利息。入口见写服务的 `postInterest` 第 565–605、624–650 行，拆期见 `SavingsAccountInterestCalculator.java` 的 `calculatePostingPeriods` 第 68–83、113–118 行及 `SavingsInterestCalculationUtil.java` 第 63–79 行。零息能建记录且可作为截止日，见 `SavingsAccountPostInterestServiceImpl.java` 的 `postInterest` 第 77–105 行、`SavingsInterestPostingLegs.java` 的 `legsFor` 第 43–45 行及 `SavingsAccountTransactionSummaryWrapper.java` 的 `findInterestPostedTillDate` 第 110–118 行。上述具体化构成源码推演，包中无运行时种子记录。全历史和无实际付息日可直接使用无付息种子。
- 截止校验用严格早于，后缀装配含截止日当天。放宽时，期初查询精确匹配截止日前一天，且无放宽的后缀装配没有设置瞬态期初。见 `SavingsAccountTransactionDataValidator.java` 的 `validateTransactionWithPivotDate` 第 92–106 行、`SavingsAccountAssembler.java` 的 `loadTransactionsToSavingsAccount` 第 354–389 行、`SavingsAccountTransactionRepository.java` 第 44–55 行及 `SavingsAccountSummary.java` 第 81–86 行。固定零天、一天和无最近付息日无法验证一般放宽天数，也没有覆盖关闭放宽开关却保留配置值时的两层校验差异。领域校验直接减参数，配置服务读取该值时不检查启用状态，分别见 `SavingsAccount.java` 第 931–946 行和 `ConfigurationDomainServiceJpa.java` 第 375–388 行。
- 模型只排列两笔请求、三次单账户作业，日期固定、账户提交串行。受限写路径有账户及交易的悲观锁，全历史读取走普通查找，账户另有版本列。见 `SavingsAccountRepositoryWrapper.java` 第 105–124 行、`SavingsAccountRepository.java` 第 43–45 行及 `SavingsAccount.java` 第 139–140 行。作业用全历史读取及先读后插的同日判断，同一业务日并发作业、与写请求交错提交、数据库隔离级别及同日去重的并发保障仍待核实。全局任务逐账户提交，另有 COB 单账户入口，见 `SavingsAccrualWritePlatformServiceImpl.java` 第 75–114 行和 `AddAccrualForSavingsBusinessStep.java` 第 37–45 行。
- 核对了冻结文件哈希、51 份 TLC 配置和日志及反例轨迹长度。类型检查完整搜索得到 35,732 个生成状态、16,743 个不同状态、深度 6、队列清空。25 条业务断言有 16 条在模型中通过、9 条有反例。25 个反向探针有见证，个别探针只见证了较弱条件。原始命令参数以 `evidence/results.json` 的 `command` 为准，其中包含 `-config run.cfg` 和轨迹输出选项。

## 反例与遗漏

| 不变式 | 复核结论 |
| --- | --- |
| `LimitedImmediate`、`RelaxedImmediate`、`NoDateImmediate` | **源码支持。** 三条分别是截止当天取 20、放宽后第 1 日取 150、无截止日第 1 日取 150。存取款只在全历史分支冲销，受限分支即使加载全部历史也跳过，见 `SavingsAccount.java` 的 `deposit` 第 909–926 行、`withdraw` 第 1053–1074 行及 `reverseAccrualsFrom` 第 3618–3631 行。 |
| `BalanceAndCashGL`、`ExpectedSuccess` | **源码支持。** 截止日取 20 时，重算后的余额从 300 变为 80，完整轨迹为 280。取 150 时，校验从零加后缀中存入的 100，就余额不足抛错。见 `SavingsAccountInterestCalculationServiceImpl.java` 第 59–79 行、`SavingsAccountTransactionSummaryWrapper.java` 的 `calculatePivotSummaryTotals` 第 98–103 行、`SavingsAccount.java` 的 `validateAccountBalanceConstraints` 第 1229–1263 行。常规无透支现金借贷的方向与金额另有会计处理器第 124–155 行支持。 |
| `JobAmounts`、`ZeroNet` | **核心反例成立，部分金额有偏差。** 第 2 日存 500 后，作业仍跳过同日有效应计，旧金额 1 未改为按完整现金轨迹应得的 2。该反例中 TLC 还把第 3 日新写金额算为 2，源码会漏加跨第 2、3 日的 500，实际新增 1。放宽模式下第 1 日取 150 后，按轨迹第 2 日已无可记应计，作业仍保留原应计和总账各 1。见 `SavingsAccrualWritePlatformServiceImpl.java` 的 `addAccrualTransactions` 第 163–215 行。 |
| `RepeatedJobCompletes` | **刊出的具体轨迹失真，故障机制可达。** 全历史第 1 日取 20 会冲销旧应计，使原第 2 日存入的 100 余额段覆盖第 2、3 日。第 2 日截断该段时没加这笔存款，第 3 日也不会补加。两日以 180 计息并舍入为零，两次作业均可返回。改用第 2 日取 20，旧存款同日零天段完整落期、先加 100，截断取款仍扣 20，首次作业可写入金额 1。紧接重跑时新行的天数为空，转为原始类型时抛错，且发生在同日去重前。见 `SavingsAccount.java` 的 `resetAccountTransactionsEndOfDayBalances` 第 832–845 行、`SavingsAccountTransaction.java` 第 105–115、680–688、994–998 行、`PostingPeriod.java` 第 115–131 行、`SavingsAccountTransactionDetailsForPostingPeriod.java` 第 47–55、95–130 行、`LocalDateInterval.java` 第 56–69 行及应计服务第 163–215 行。 |
| `CumulativeNet` | **源码支持。** 受限第 2 日取 20、作业、同日存 500、作业的轨迹会保留第 2、3 日各 1，最终日终余额 780 对应各 2。第二次存款之后第 3 日的应计行使第 2 日存款余额段结束在当天，且两日有效行都拦截替代。该反例覆盖多笔写入和再跑后留下旧余额，探针未覆盖多代成功冲销与替代。 |
| `MakesReplacement`、`AdoptsChangedAmount` | **模型通过遗漏源码失败。** 前者的第 1 日取 20 见证因漏加截断存款，在源码中没有替代。后者全历史第 2 日存 500，旧应计被冲销，截断余额段漏加新存款，替代值仍为 1，未采用独立重算值 2。模型 `WalkPeriod` 第 168–177 行在截断段开始日照常加存款，源码 `toEndOfDayBalanceBoundedBy` 第 95–130 行的存款加回语句已注释，普通完整段的加款仅见 `toEndOfDayBalance` 第 61–75 行。 |
| `RecognizesEarlierInterest` | **源码支持该跨日见证。** 第 2 日取尽 300 后，前一日余额段完整落在本期，两天平均余额仍为 150，作业写入第 2 日金额 1。见 `MonthlyCompoundingPeriod.java` 的 `calculateUsingAverageDailyBalanceMethod` 第 70–97 行及应计服务第 198–209 行。 |

## 其余通过项

| 不变式 | 复核结论 |
| --- | --- |
| `FullImmediate`、`MultipleImmediate` | 全历史逐条置位，包含 D 当日。多目标见证的首笔正是上述第 1 日取 20，源码不会生成其后两笔有效应计。第 2 日取 20 后先作业、再补录第 2 日可构造替代见证。 |
| `AuditAndIsolation`、`NoExtraReversal`、`ExactMirror` | 账户内扫描原行，`SavingsAccountTransaction.reverse` 第 469–475 行只置位，`SavingsAccount.deriveAccountingBridgeData` 第 1704–1719 行只送新 ID 和首次冲销。读服务第 74–90 行按账户和 ID 查原行，`SavingsAccountTransactionsMapper.java` 第 49–55 行读出原金额、日期和冲销标记。会计处理器第 60–67 行转给 `AccountingProcessorHelperImpl.java` 第 523–534 行，按原科目及金额逐条颠倒借贷。探针 `UnreachedAudit` 自身仅见首次目标冲销，更早和历史已冲销场景见 `UnreachedQuiet` 和 `UnreachedMultipleImmediate`。镜像探针只见一笔两条分录，检查范围也如此。 |
| `AllowsCutoff`、`RejectsBeforeCutoff` | 当天探针仅验证无放宽的存 20。截止前探针第 0 日也早于开户，未单独见证开户后仍早于截止。模型允许无放宽第 1 日，源码入口校验会先以早于截止拒绝。 |
| `RejectsInsufficient`、`CashRollback`、`LateAtomicity` | `SavingsAccountDomainServiceJpa.java` 的 `handleWithdrawal` 第 131–166 行先临时改动再验余额、保存、过账。存款第 226–252 行同样先保存再过账。关账异常见 `AccountingProcessorHelperImpl.java` 第 616–623 行。真实路径有事务边界，模型通过失败分支直接令账本回到原值，未演绎持久层回滚或分录已写一部分后异常。 |
| `JobCompletes`、`FailedJobAtomicity` | 写入后余额重算给本次加载到的有效行补齐元数据。完成只断言返回成功，未保证金额或替代正确。单账户作业有独立事务，现有失败探针在首笔新写入前拆箱失败，没有验证写入后的异常回滚。 |
| `Unicity` | 串行种子至多一笔有效应计，同日存在有效记录时禁止追加。探针虽有两笔成功取款和两次成功作业，最终只有一笔已冲销旧行，未见多代替代或并发。 |

金额判据从原始现金事件重建日终余额，与模型实现的余额段独立。它与实现仍共享固定区间、舍入形式及无普通非零付息的前提。总账按借贷侧汇总，不会发现同侧科目之间的错配。实际原科目冲销由即时镜像单独检查；正常新计提的科目只由模型映射构造。需保留普通付息纠正、税费、复杂日历、租户舍入与长期历史的范围限制。
