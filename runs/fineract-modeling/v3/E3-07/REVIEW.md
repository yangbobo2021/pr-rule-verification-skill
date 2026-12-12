# PR-4904-R01 独立复核

**结论：revise。** 固定版本确有受限模式漏冲销和旧记录阻碍重新应计的路径。冻结模型的逐日应计计算可在实际不会生成应计的历史中生成初始记录，导致数条首反例和多项探针的精确历史不可达。平均余额模式的跨日累计问题有独立源码依据，但其首反例用的是业务当天存款。TLC 对 11 个初态完成类型检查，遍历 2,141 个不同状态。27 项业务检查中 7 项失败，27 个否定触发探针都有模型见证。三份模型文件的哈希与 evidence/results.json 一致。

## 首反例、可达性与关键遗漏

- **逐日初态不成立。** Model.tla:84–89 按存款加余额，即使该存款从期间首日开始、其余额区间溢出该期间；实际 `SavingsAccountTransactionDetailsForPostingPeriod.toEndOfDayBalanceBoundedBy` 95–130 在这一分支保留期初余额，109–113 的加款已被注释。 `SavingsAccount.resetAccountTransactionsEndOfDayBalances` 832–845 把唯一第 1 日存款的余额区间延至第 4 日。`PostingPeriod.createFrom` 110–130、145–169 把第一期零收盘结转下期。故 Model.tla:188–203 的 noPivot、fullDaily、fee、closed 等逐日单笔存款初态，源码的第 1–4 日应计都是零。首反例及探针不能用这一精确历史证明业务路径。即使修正初态，补录重算也需要保留该分支，不能把按日存款累加直接当作实现。
- **CheckRestrictedDeposit、CheckRestrictedWithdrawal、CheckRecomputedDays** 的 noPivot 首反例均从上述无效初态出发，但业务缺陷可达。第 1 日存 1,000 分后，在第 2 日追加一笔小额存款，可使首笔余额区间在第 1 日结束，源计算据此认出第一天的正应计。未付息时，受限装载仍取全体交易（`SavingsAccountAssembler.loadTransactionsToSavingsAccount` 354–390），但 `SavingsAccount.deposit` 909–917 与 `withdraw` 1055–1065 的受限分支只增加交易。此后作业只对无同日交易或同日全部冲销的日期补记（`SavingsAccrualWritePlatformServiceImpl.addAccrualTransactions` 185–215）。有效旧记录可阻塞新金额，包含全提后仍残留旧额的风险。
- **CheckCustomer** 的 strictHistory 精确首反例由逐日模型造出第 3、4 日应计。严格模式少算第 1 日存款仍有源码依据。第 3 日零额手工付息可由 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.postInterest` 566–605、624–669 和 `SavingsAccountPostInterestServiceImpl.postInterest` 90–105 生成。取期初余额仅发生于放宽分支（`SavingsAccountAssembler` 354–390），严格模式缺省为零（`SavingsAccountSummary` 85–86）；第 3 日补存 100 分后，按截点切片计算的持久余额为 1,000 分，完整现金历史为 1,100 分（`SavingsAccountInterestCalculationServiceImpl.calculateInterestUsing` 59–79、`SavingsAccountTransactionSummaryWrapper.calculatePivotSummaryTotals` 67–103）。可增加较晚一笔存款，将第 3 日存款余额区间收窄为一天，从而使该余额路径也具有真实存量应计。
- **CheckAdvanceTotal、CheckAccrualTotal、CheckLedgerTotal** 的 advance 首反例分别是一笔与两笔业务日第 5 日存款。平均余额计算枚举值 2 被当成付息周期枚举 INVALID，期间结束于当前截至日（`SavingsAccrualWritePlatformServiceImpl` 138–149、190–215，`SavingsPostingInterestPeriodType.fromInt` 61–86，`SavingsInterestCalculationUtil` 63–87、93–98、122–128）。第 4 日原全期额 4 分可保留，第 5 日再按全期记 6 分或 7 分，合计 10 分或 11 分。平均余额模式下原第 1–4 日余额区间完整落入第一期，逐日初态缺陷不影响这个机制。两笔首反例都没有补录旧日、触发冲销或重跑，故仅支持累计机制问题，不能直接证明规则所称的多次补录加重跑序列。可用第 4 日补录并重算、随后推进至第 5 日作业，独立覆盖保留的旧期间与重新生成的滚动期间。
- **全历史重新付息样例也有初态问题。** fullPosted 预置第 3 日正付息 2 分（Model.tla:194–195），但其仅有第 1 日存款。若手工付息日为第 3 日且期间截至第 2 日，存款区间溢出，同一 bounded 分支丢掉本金。应构造可先生成正付息的流水再检查替换。
- **作业时间与环境。** Model.tla:239–248 强制每次作业成功，只处理 A 且固定业务日。实际调度逐账户开启新事务并可汇总失败（`SavingsAccrualWritePlatformServiceImpl` 75–114），COB 复用相同查询，而 `SavingsAccountRepository.findAccrualData` 93–112 的查询体未按形参 savingsId 过滤。作业可处理其他账户，模型仅能说明单笔 A 存取款的隔离。普通受限请求持有悲观锁，全量装载和作业走普通查询（`SavingsAccountRepositoryWrapper.findSavingsWithNotFoundDetection` 105–124），实体有版本字段（`SavingsAccount` 139）。模型没有读写交叠、版本冲突或数据库隔离状态，不能据此断言并发唯一性或并发回滚。

## 逐项裁决

源码文件名均指包内 src/。通过或失败指 TLC 结果，裁决反映对相应源码路径及判据的支持程度。

| 检查 | TLC | 裁决及依据 |
| --- | --- | --- |
| CheckAllowedSuccess | 通过 | 有条件。模型只覆盖所选金额、费用、余额及日期许可；交易还有激活、锁定、最低余额及全局补录天数门槛（`SavingsAccount.withdraw` 987–1041、1229–1282，`BackdatedTransactionValidationService.validateTransactionDate` 40–49）。 |
| CheckFullDeposit | 通过 | 支持串行分支。全历史 deposit 调用 `reverseAccrualsFrom` 并立即追加原交易（`SavingsAccount` 909–917、3618–3630）；写服务在过账时保存（`SavingsAccountDomainServiceJpa.handleDeposit` 226–253）。首探针的 fee 初态不成立。 |
| CheckFullWithdrawal | 通过 | 支持串行且余额许可分支。`SavingsAccount.withdraw` 1055–1065、3618–3630，`SavingsAccountDomainServiceJpa.handleWithdrawal` 153–166。首探针的 fee 初态不成立。 |
| CheckRestrictedDeposit | 失败 | 有条件。漏冲销分支有源码支持，精确 noPivot 首反例初态不可达，见上。 |
| CheckRestrictedWithdrawal | 失败 | 有条件。同上，`SavingsAccount.withdraw` 1060–1064。 |
| CheckTraceability | 通过 | 支持。`SavingsAccountTransaction.reverse` 469–475 仅改标志；`SavingsAccountTransactionReadServiceImpl` 82–93 与 `SavingsAccountTransactionsMapper` 49–56、106 按账户和原交易 ID 读取持久化标志。 |
| CheckUntouched | 通过 | 支持单笔存取款。冲销以当前账户内日期 ≥ D 为边界（`SavingsAccount.reverseAccrualsFrom` 3618–3630）；其他账户未由该请求加载。 |
| CheckNoRepeat | 通过 | 支持串行。业务先取已有与已冲销 ID（`SavingsAccountDomainServiceJpa` 277–295），桥接跳过旧冲销（`SavingsAccount.deriveAccountingBridgeData` 1704–1720）。 |
| CheckNoAffected | 通过 | 有条件。谓词只保护原应计 ID，模型无从新增单独冲销交易，断言也未直接禁止它；实际空目标扫描不冲销（`SavingsAccount.reverseAccrualsFrom` 3626–3630）。 |
| CheckGLMirror | 通过 | 有条件。实际按原 ID 逐笔借贷反向（`AccountingProcessorHelperImpl.createJournalEntriesForReversedSavingsTransaction` 523–534）；`JournalEntryRepository` 33–34 只选未冲销的系统行。模型依赖实有 Flipped 与同一份旧账数据，不能证明应冲销却漏冲销路径的 GL，也未以探针独立检查无原分录与已曾镜像的情况。 |
| CheckCustomer | 失败 | 有条件。严格切片的本金差源路径成立，精确逐日初始应计待按上文修补。 |
| CheckFeeBalance | 通过 | 有条件。固定取款费和余额扣减有源码支持（`SavingsAccount.withdraw` 1042–1053，`SavingsAccountTransactionSummaryWrapper.calculateSummaryTotals` 42–56），首探针的 fee 应计历史不可达。 |
| CheckRepostedBalance | 通过 | 相抵替换机制有源码（`SavingsAccountPostInterestServiceImpl.postInterest` 111–156、181–187），但该检查唯一的正付息初始构造与实际截段计算相矛盾。 |
| CheckCutoffDay | 通过 | 支持日期边界。两层校验用严格早于（`SavingsAccountTransactionDataValidator.validateTransactionWithPivotDate` 92–107，`SavingsAccount.validatePivotDateTransaction` 931–947），以其他验证已通过为前提。首探针只取严格模式的存款。 |
| CheckEarlyCutoff | 通过 | 支持拒绝判定，回滚依赖事务。`SavingsAccountWritePlatformServiceJpaRepositoryImpl.withdrawal` 364–392 在校验日期前已调用支付信息持久化，模型直接保持快照并未观测该中间写。 |
| CheckBalanceFailure | 通过 | 有条件。取款先变更对象后执行余额检查（`SavingsAccountDomainServiceJpa.handleWithdrawal` 131–165，`SavingsAccount.validateAccountBalanceConstraints` 1229–1282）；失败不提交依赖外层事务。 |
| CheckGLClosureFailure | 通过 | 有条件。关账日及更早日期逐笔拒绝（`AccrualBasedAccountingProcessorForSavings.createJournalEntriesForSavings` 45–68、`AccountingProcessorHelperImpl.checkForBranchClosures` 616–622）；模型直接回退，实际提交回滚需事务。 |
| CheckLateLedgerRollback | 通过 | 有条件。closedLate 的平均余额初态可生成较晚旧应计，桥接可先加入其冲销再遇较早新交易；`JournalEntryWritePlatformServiceImpl.createJournalEntriesForSavings` 448–464 在处理器后统一 flush，因而探针只支持已暂存分录，不能证明数据库已落行后再回滚。 |
| CheckReplacement | 通过 | 有条件。源按同日均冲销且利息为非零追加（`SavingsAccrualWritePlatformServiceImpl.addAccrualTransactions` 185–215）；触发由旧快照独立限定，但首探针的 fee 初态有误，谓词漏掉受限未冲销情形。 |
| CheckZeroClose | 通过 | 支持样例。fullAverage 第 2 日全提，整段仍有第 1 日正余额（`MonthlyCompoundingPeriod.calculateUsingAverageDailyBalanceMethod` 70–98）；新应计仅以非零金额判断，关闭余额只写入运行余额（`SavingsAccrualWritePlatformServiceImpl` 198–208）。 |
| CheckZeroAmount | 通过 | 有条件。源不新增零额应计（`SavingsAccrualWritePlatformServiceImpl` 203–209）；全提首探针的初始逐日应计不可达，且谓词仅检查已冲销日，漏掉应冲销而未冲销造成的零息残账。 |
| CheckUnique | 通过 | 有条件。串行按现有同日有效行去重（`SavingsAccrualWritePlatformServiceImpl` 185–209）；探针只要求作业发生，未要求同日曾冲销并替换或实际重跑。 |
| CheckRecomputedDays | 失败 | 有条件。受限旧记录阻塞已有源码路径，精确首反例初态有误，见上。 |
| CheckAccrualTotal | 失败 | 有条件。advance 源路径支持在两个日期累计重叠全期额，首反例没有多笔历史补录及重跑。 |
| CheckLedgerTotal | 失败 | 有条件。正应计各记一对支出及应付分录（`AccrualBasedAccountingProcessorForSavings` 171–180），因此重复入账传导到 GL；模型将旧新科目合并比较，未覆盖分科目最终余额及多次补录重跑。 |
| CheckAdvanceTotal | 失败 | 有条件。一次普通当日存款和一次新日期作业的重复累计有源码依据，精确金额依赖所选利率、最小计息余额及舍入。 |
| CheckRerun | 通过 | 有条件。源同日已有有效记录时跳过新增，但每次仍执行账户保存和过账入口（`SavingsAccrualWritePlatformServiceImpl` 185–215）；首探针初态有误，未探测跨日重跑或失败重试。 |

类型检查只覆盖模型有限表示。两个提交与两个作业的上限允许交替运行，但累计探针只要求两个提交和任一作业，完全不要求中间计提、随后冲销替换、最后重跑同时发生。预期金额从旧现金历史独立聚合，仍和实现抽象共享日期域、期间划分与固定费设定。上述结果来自冻结模型及源码阅读，未执行实际应用或数据库事务。
