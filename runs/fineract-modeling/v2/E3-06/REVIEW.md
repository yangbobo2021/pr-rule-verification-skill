# PR-4886-R01 独立复核

**结论 `revise`。** 源码支持跨期漏计、跨年误用旧月份、月底裁剪重复加款、共用复利导致错类型及重复付息等机制。模型对产品科目可达性的抽象改变了多条轨迹的提交结果，两条 pivot 回放证据尤其需要重建。固定修订为 `d99bf9eb6b6a78625c4e432536221dced36647a2`。输入哈希与证据索引一致。包内 TLC 记录 245 个不同状态、31 项检查中 12 通过和 19 个首反例。触达反例证明对应场景析取式至少一支抵达模型读回态，业务路径及其成功条件仍需从源码确认。

## 初态与提交边界

- `PostInterestForSavingTasklet.java:64–95,144–170` 的 `execute/postInterest` 派发 ACTIVE 账户。 `SavingsAccountReadPlatformServiceImpl.java:244–263,352–371` 的 `retrieveAllSavingsDataForInterestPosting` 以内连接排除无流水账户，并跳过截止日已到本业务日的账户。足额透支限额、未锁定且余额正常的普通储蓄账户可构造正负流水，见 `SavingsAccount.java:1340–1393` 的 `validateAccountBalanceConstraints`。
- `Model.tla:127–139` 大量使用有应收映射且关闭分录门槛的组合。常规产品的 `createSavingProductToGLAccountMapping` 在定期权责制写应收映射，并先写基础利息费用和储蓄控制科目，现金制只写基础科目（`ProductToGLAccountMappingWritePlatformServiceImpl.java:278–292,310–344`）。产品创建调用 `SavingsProductAccountingDataValidator.java:41–71` 强制校验两项基础科目（`SavingsProductDataValidator.java:256–264`）。样本需给出非标准历史配置，或用所需科目均有效的产品重走。读取应收、透支组合及应付映射的连接缺少产品类型条件（`SavingsAccountReadPlatformServiceImpl.java:365–371`），还应核对同 ID 其他产品类型的映射。
- `SavingsSchedularInterestPoster.batchUpdate` 仅在批内有非零新增行时写汇总，条件更新计数 0 时跳过对应账户，其余批写交易和分录（`SavingsSchedularInterestPoster.java:190–275,286–296`）。DTO 读取发生在 worker 外，worker 使用 JDBC `READ_UNCOMMITTED`（`SavingsSchedularInterestPoster.java:75–105`，`JdbcTransactionConfig.java:39–48`）。任务等待捕获执行异常后只记日志（`PostInterestForSavingTasklet.java:186–206`），所以模型失败对应 worker 状态，调度器可显示完成。模型原子性靠 `Model.tla:463–474` 直接规定，缺多户事务、同户两个成功轮次、非单纯版本变化的并发写及实际重试证据。

## 逐项结论

| 检查 | 支持程度 | 复核依据 |
| --- | --- | --- |
| SingleInterest | conditional | 单笔正负采用各自利率和按符号建账，见 `EndOfDayBalance.calculateInterestOnBalance:63–88` 和 `SavingsAccountInterestPostingServiceImpl.postInterest:82–115`。拆流负样本需闭合 GL 配置，断言只看选定付息日。 |
| MixedInterest | supported | `contamination` 的正利息先结转至共享复利，-100 的日余额被加成正本金，在四舍五入前约为 2.75 分。负桶仍以透支类型查找，却按正金额新建普通利息。`CompoundInterestHelper.calculateInterestForAllPostingPeriods:41–65`、`PostingPeriod.calculateInterest:288–317`、`EndOfDayBalance.calculateInterestOnBalance:63–85`、`SavingsAccountInterestPostingServiceImpl.postInterest:82–109`。有效非 pivot 会计映射可支持两笔普通利息落库。 |
| BalancedNet | supported | `SavingsAccountSummaryData.updateSummary:249–266` 普通入账相加、透支和税相减。通过仅覆盖五个控制样本，公式本身不保证错类型场景符合净额规则。 |
| ZeroExcluded | supported | `oldSameMonth` 当年余额已由 2 月取款归零，下一年 1 月仍按月份匹配旧正余额行，制造全月的补段。`SavingsAccountInterestPostingServiceImpl.listForInterestPosting:375–389`、`PostingPeriod.createFromDTO:183–240`。零利率、零余额及透支恰达门槛需分别解读。 |
| OpeningDays | supported | `carryPos` 上月余额延续且本月为空，但 `appendPostingPeriodIfAny:201–214` 直接返回，未进入 `PostingPeriod.createFromDTO:214–231` 补段。 |
| OpeningAmounts | supported | 同一空桶使 2 月无计算结果和到期付息调用，已有的 1 月正利息可以提交。`SavingsAccountInterestPostingServiceImpl.calculateInterestUsing:303–341` 和 `postInterest:82–109`。 |
| ActualEod | supported | `bounded` 的次日执行使末笔余额段越过期间末日，裁剪分支以 360000 加当日存入 720000，得到 1080000 而实账 360000。`SavingsAccountTransactionData.toEndOfDayBalanceBoundedBy:474–509`。同日排序以交易日、提交日及两笔均有 ID 时的 ID 决定（`SavingsAccountTransactionDataComparator.compare:28–40`）。 |
| CalendarOwnership | conditional | `yearCarry` 漏掉 1 月有源码依据，非月度期间也只能看到起始月交易（`SavingsAccountInterestPostingServiceImpl.listForOverdraft/listForInterestPosting:362–389`）。`Model.tla:545–556` 只核目标期间内部的原始段，未检查越界日、复利窗口或多个期间的唯一归属。 |
| CalendarInterest | conditional | 跨年遗漏有依据，季度等可因起始月为空漏计。断言只核目标日而未比较各期合计，见 `Model.tla:539–543,577–580`。`SavingsHelper.determineInterestPostingPeriodEndDateFrom:127–190` 还有未覆盖的周年模式。 |
| OnDueDate | conditional | 次日日期及未来日期不写入有源码支持，见 `PostingPeriod.java:259–263` 和 `SavingsAccountInterestPostingServiceImpl.postInterest:82–87`。探针只核目标日，未断言期末作业的整份交易集或下一日有无其他新增。 |
| LeapCompletes | supported | `fiscalLeap` 2024 闰年回算历史时可构造 2023-02-29，异常发生在裁剪前，见 `PostingPeriod.compoundingPeriodsInPostingPeriod:369–385`、`getPeriodEndDate:508–537`。worker 计算异常后不执行批写。 |
| ConfigAmounts | conditional | `EndOfDayBalance.java:63–129` 和 `MonthlyCompoundingPeriod.java:70–107` 支持样本的部分计算。模型独立轨迹和实现共用 `InterestUnits/Rate`，正门槛、负门槛和利率换算共同错误可漏检。平均余额期望固定为零，无正产息对照（`Model.tla:273–298,523–536,588–591`）。舍入依租户配置（`MoneyHelper.getRoundingMode:74–81`）。 |
| Idempotent | supported | `contamination` 同日可能由读选择跳过，下一业务日仍以负桶查找透支行，找不到上轮误插的普通行，故可以再插（`SavingsAccountReadPlatformServiceImpl.java:244–259`、`SavingsAccountInterestPostingServiceImpl.java:87–109,621–630`）。缺映射的负利息也仍按普通桶查找。 |
| CorrectAmounts | conditional | `cloneUnaffected` 同付息日补记通过严格早于判断，可能只执行实体算息，见 `SavingsAccount.isBeforeLastPostingPeriod:1318–1337`、`SavingsAccountDomainServiceJpa.handleDeposit:199–228`。普通 300 与轨迹预期 200 的差异符合裁剪分支。完整补记、有效科目及后续工作日读回需落实。 |
| UnaffectedRetained | conditional | 更正普通利息后旧透支衍生额可变，DTO 会撤销并复制原行，即使票面金额稳定。首反例中的透支仍为 100 分，ID 从 5 变成 8（`SavingsAccountInterestPostingServiceImpl.recalculateDailyBalances:498–565`）。新 DTO 的空 ID 排序与 TLA 合成 ID 不同，且落库将替代行提交日置当前业务日（`SavingsSchedularInterestPoster.batchUpdate:215–222`），不能外推下一轮身份。 |
| UnchangedJournal | conditional | 同上。写入器只为本轮新增行插入分录，旧引用可能仍指向一笔已撤销交易（`SavingsSchedularInterestPoster.batchUpdateJournalEntries:116–161`）。`Model.tla:610–613` 只验 ID 集和旧有效交易，探针不要求原分录存在或未变透支确实存在。 |
| LegacySingle | conditional | 当前无应收映射走单流，纯正及纯负首次写入类型和净额受源码支持（`SavingsAccountInterestPostingServiceImpl.java:335–341,98–109`）。参照以两个独立期望相减，不能确认混合日余额时的旧单流复利或历史兼容性。 |
| LegacyWithAccounting | supported | 现金制缺应收映射可正常配置；DTO 选科目将其作为透支贷方 ID 0。标准无 ID 0 的总账由外键拒绝。`SavingsAccountWritePlatformServiceJpaRepositoryImpl.selectAccountId:721–735`、`SavingsAccountReadPlatformServiceImpl.java:422–428`、`0001_initial_schema.xml:112–118,7611–7615`。 |
| PivotRetainsAndPays | conditional | `SavingsAccountAssembler.assembleSavings:390–414` 截取首笔有效付息及之前的行。只持旧付息、没有后续客户交易时，新期空桶确会漏计。需用非 pivot 成功付息后再启用 pivot 的历史，固定 pivot 且有完整映射无法重现模型首轮成功。 |
| PivotWithAccounting | supported | 作业在 pivot 不选借贷科目（`SavingsAccountWritePlatformServiceJpaRepositoryImpl.postInterest:702–714`）。DTO 的借贷引用为空（`SavingsAccountTransactionData.java:112–113`），分录写入触发账户列非空约束（`SavingsSchedularInterestPoster.batchUpdateJournalEntries:127–160`、`0001_initial_schema.xml:112–118`）。 |
| AtomicOnJournalError | conditional | 同一 JDBC 事务和抛出的 `JobExecutionException` 支持整 worker 回滚（`SavingsSchedularInterestPoster.postInterest:75–105`）。TLA 把失败不更新定义为转移，探针未校验同一批实际发生分录异常及账户、交易和分录全部回滚。 |
| AtomicOnVersionChange | conditional | `SavingsSchedularInterestPoster.batchUpdate:243–259,286–290` 支持版本条件和 0 行过滤。样本强制冲突，只更改版本，依赖驱动可靠返回匹配行计数。 |
| LaterRunPays | conditional | 后续 tasklet 会重新取数（`PostInterestForSavingTasklet.execute:76–92`）。`Model.tla:468–479,635–640` 预安排第二轮，无实际调度、重试、其他写入或截止日变化证据。 |
| TaxTreatment | supported | 批读取 `TaxGroupData.lookup` 的税组关联为空（`SavingsAccountReadPlatformServiceImpl.java:525–530`、`TaxGroupData.lookup:38–41`），`createWithHoldTransaction` 因此前置条件不满足（`SavingsAccountInterestPostingServiceImpl.java:584–604`）。完整科目配置下可出现普通利息到账而未计税。 |
| PreserveTransfer | contradicted | 模型初态只有普通存款及标为转账的支取（`Model.tla:116,327–336`）。已知生产者要求定期或定存账户条款、已生效的普通付息交易和关联账户（`DepositAccountReadPlatformServiceImpl.retrieveDataForInterestTransfer:473–485`、同文件的 `AccountTransferMapper:1653–1678`）。普通储蓄账户的该历史没有已核实生产路径。即使预置此行，单纯匹配 ID 和金额也未检验转账关系及后续写入。 |
| MixedControl | conditional | 源码允许两桶各自按符号写入，选定样本上共享复利的扰动未越过舍入边界。需补足大多数样本的有效科目配置，见 `SavingsAccountInterestPostingServiceImpl.java:309–333,98–109`。 |
| CorrectionControl | conditional | `SavingsAccountInterestPostingServiceImpl.postInterest:116–151` 同金额保留，且 `recalculateDailyBalances:537–554` 只复制衍生额变化的旧行。场景名触发未单独要求两旧记录已经生效，以及期望只改变普通利息。 |
| RemoveZero | conditional | `correctionEmpty` 撤销同日支取可进入实体纯计算，见 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.undoTransaction:827–858`。负桶为空便不访问旧透支。首反例撤销支取后已有 100 分的透支替代行 ID 6，作业提交普通 200 分时仍保留 ID 6。负桶仍存在而舍入为零时，还须考虑无其他非零新增则 JDBC 跳过撤销（`SavingsSchedularInterestPoster.batchUpdate:209–240`），两种路径不能合并作同一证据。 |
| PivotSummaryCorrect | contradicted | `SavingsAccountSummaryData.updateSummaryWithPivotConfig:165–185,203–241` 确有把剩余旧交易重复加到累计额的内存路径，首反例储蓄交易表的有效透支金额合计为 100 分，账户派生累计为 300 分，但标准应收映射产品在 pivot 新增时因无科目回滚。证据中固定 pivot 两轮的旧成对交易及更后一次错额提交依赖未经证实的科目组合。 |
| TaxCorrectionTreatment | conditional | 实体 `SavingsAccountPostInterestServiceImpl.postInterest:78–109` 与 `SavingsAccount.createWithHoldTransaction:581–596` 可产生历史普通利息及税；DTO 有明示反转旧税、尝试替代税而税组关联为空的路径（`SavingsAccountInterestPostingServiceImpl.java:123–151,584–604`）。需用可达产品科目和已持久化税组历史验证整条轨迹。 |
| NoUnfundedPosting | supported | `SavingsAccountReadPlatformServiceImpl.java:352–355` 交易内连使完全无行的账户未被派工。该通过仅适用完全无流水。 |

## 仍需覆盖的义务

模型应区分可提交的有效科目组合、历史数据特例及计算阶段的中间异常。应按输入构造分别触发每一日历模式和期间边界，验证每个贡献日只归一期间。另需核对租户舍入、异号利率与门槛、两类金额在同一轮共同变化、仅撤销的一户在多户批中得到或得不到写入、已归零类型是否推进付息截止、税及转账明细。旧日期顺序应分别覆盖 SQL 读顺序、DTO 稳定排序、同日新增的空 ID 和持久后提交日（`SavingsAccountReadPlatformServiceImpl.java:254–256`、`SavingsAccountTransactionDataComparator.java:28–40`、`SavingsSchedularInterestPoster.java:215–222`）。
