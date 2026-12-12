# PR-4886-R01 独立复核

**范围结论：qualified。** 固定版本 d99bf9e 支持日末余额、跨期承接、共享复利、既有交易查找、税及落库方面的反例。证据是 35 条固定初始历史的有限搜索。原始 TypeOK 日志显示 164 个生成状态、129 个不同状态、队列清空。37 个检查各有触发轨迹，21 个通过、16 个违规。以下保留 Java 路径、样本前提及尚缺的义务。没有服务实跑证据。

## 初态、落库与断言

- `PostInterestForSavingTasklet.execute` 64–92 从活动账户读取。 `SavingsAccountReadPlatformServiceImpl.retrieveAllSavingsDataForInterestPosting` 244–262 和读取器 333–371、562–595 提供连接交易、已付息日期、透支配置及科目。透支样本需要足够限额、无额外余额约束，见 `SavingsAccountDomainServiceJpa.handleWithdrawal` 120–153 和 `SavingsAccount.minRequiredBalanceDerived` 3296–3304。非零期初可由早期入账产生。首轮已付息的账户切换 pivot 后，`SavingsAccountAssembler.assembleSavings` 390–414 从首笔有效利息取得运行余额后裁掉该笔。更正样本的追加交易可在原付息日入账，`SavingsAccount.isBeforeLastPostingPeriod` 1318–1337 严格比较更早日期，入账后保留次日作业的更正路径。实体既有税有生产入口，见 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.postInterest` 602–654、`SavingsAccountPostInterestServiceImpl.postInterest` 78–112。
- `SavingsSchedularInterestPoster.batchUpdate` 194–275 分别准备汇总、新增和更新，按分片判断是否有新增非零流水，使用版本条件写账户，再写交易及总账。 `SavingsAccountSummaryData.updateSummary` 246–266 和读取器 485–522 支持已提交净余额。作业读取早于批写事务，后者为 JDBC READ_UNCOMMITTED，带重试及异常回滚，见 poster 64–105、286–296 和 tasklet 76–92、144–170、186–205。版本冲突、重试时复用已修改 DTO、同批其他账户新增或出错均未探索。任务等候处会捕获工作线程异常，因此失败轨迹不能直接解读为外层作业状态。
- `Model.tla` 408–461 用原交易重建日末余额，独立于实现侧的交易筛选和裁剪。两侧共用日期、费率、阈值和舍入定义（61–121、297–307），这些参数的通用正确性需要另证。探针否定式各有可达见证，但只需命中一条历史。 `SameDay` 的首个违规是正负同日转换，个别通过的子样本不能据此推断。 `OnlyAffected` 校验观察点两类金额及旧 ID（557–572），范围限于同一付息日，对于被影响类型之外的总账和账户汇总需要额外检查。

## 逐项判断

表中“通过”和“违规”描述 TLC。金额为分。DTO 为 `SavingsAccountInterestPostingServiceImpl`，批写为 `SavingsSchedularInterestPoster`。

| 检查 | 结果与源码判断 |
| --- | --- |
| PurePositive、PureNegative | 通过。一个符号列表有输入，另一个为空。DTO `appendPostingPeriodIfAny` 201–228、`calculateInterestUsing` 303–345 与 `postInterest` 87–115 分别支持该样本的到期日、类型和金额。 |
| EndPositive、EndNegative、EndZero | 通过。DTO 309–333、362–405 会依首个同月非零运行余额选择计算顺序，两类按日期及标签查找（621–630）。三个固定历史均覆盖两类非零。零结束的样本支持期末为零时保留先前利息。 |
| SameDay、NetCustomer | 违规。同日先入 12000、再支 22000，次日入 22000。原轨迹应产生 8、6，模型产生 22、6，实际持久余额路径相应为 12016。DTO 633–645 先建立日区间，362–405 仍按流水余额分组，`SavingsAccountTransactionData.toEndOfDayBalanceBoundedBy` 474–509 对跨片入款使用该组传入余额加款。该路径有源码依据。净额失败源于计息输入，按已生成流水求和与汇总在此样本一致。 |
| RoundSeparately | 通过。360 日样本在半分边界。 `PostingPeriod.calculateInterest` 288–319 分片转换货币；`Money` 42–52 和 `MoneyHelper.getRoundingMode` 68–81 表明该具体期望以两位币种及租户 HALF_EVEN 为前提。 |
| ThresholdApplied | 通过。360 日样本覆盖普通达到门槛和透支恰等于门槛。 `EndOfDayBalance.calculateInterestOnBalance` 63–88 普通用大于等于，透支用严格比较。 |
| NoHistorySkipped | 通过。空交易历史被作业内连接排除，见读取器 352–355。 |
| MonthCarry、PivotCarry | 违规。普通历史第一期付 20，完全无新交易的下期没有结果。DTO 362–389 只选同月行，201–214 在空列表时跳过 `PostingPeriod.createFromDTO` 214–231 的余额回退。pivot 去掉首笔有效付息行且保留其余额后仍走同一路径（assembler 390–414）。 |
| PivotJournal | 违规。第二轮有新入款，模型产生候选结果但回滚。写服务 `postInterest` 706–714 只在非 pivot 时分配科目。批写 `batchUpdateJournalEntries` 125–160 在两个映射存在时仍写分录，`0001_initial_schema.xml` 112–118 的 account_id 非空约束支持该次写入失败。 |
| YearBoundary | 违规。轨迹中 1 月期间在 2 月 1 日仅付普通 4，漏计 1 月 1 日承接的正余额日，按账本应为 8。DTO 362–389 的月份筛选和 `PostingPeriod.createFromDTO` 183–231 的整段回退条件支持该缺口。 |
| CalendarMonthNumber | 通过。次年 12 月样本恰可用已有正期初和过期同月行触发回退。DTO 366、381 未检查年份。单个金额匹配无法证明旧同月行对其它余额符号与区间没有影响。 |
| Quarter、Anniversary | 违规。季度首月留下 8 普通，遗漏次月转负。周年月度保留普通 12 和透支 92，却遗漏后续月份的负余额贡献。 `SavingsHelper.determineInterestPostingPeriodEndDateFrom` 134–152、179–196 确认期间可跨月，DTO 366、381 仍只选首月。 |
| DailyCompounding | 违规。样本透支先算，两个负余额日约产生 -25.50，随后正余额日的应计由约 24.50 降至 24.44，导致普通 25 变为 24。 `CompoundInterestHelper.calculateInterestForAllPostingPeriods` 47–65 共享复利值，`PostingPeriod.calculateInterest` 295–311 资本化，`DailyCompoundingPeriod.calculateInterest` 85–91 和 `EndOfDayBalance.calculateInterestOnBalanceAndInterest` 97–129 支持该方向及数量级。金额结论以样本舍入配置为前提。 |
| MonthlyCompounding、AnnualCompounding | 违规。前期普通利息分别为 828、917，降低后期透支本金，后期透支分别变为 199、198，独立方向均应约 214。共享累积值路径同上，`PostingPeriod.determineInterestPeriodEndDateFrom` 478–497 确认月末和财年末触发；样本为一月起算的财年。 |
| AverageBalance | 通过。 `AnnualCompoundingPeriod.calculateUsingAverageDailyBalanceMethod` 70–107 支持该样本的有效天数加权、门槛及利率。仅覆盖固定余额片段及年度复利，日复利和更复杂平均片段没有对应样本。 |
| BeforeDue、NonzeroRateGuard | 通过。分别由 DTO `postInterest` 82–87 与写服务 `postInterest` 684–704 支持。后者只测两率同为零。 |
| RepeatEffective、ImmediateRepeat | 通过。DTO `findInterestPostingTransactionForInterest` 621–630 和 117–123 保留同金额旧记录。读取器 244–259 排除已在当日付息的账户。测试限于固定输入、稳定版本和现有日期门槛。 |
| CorrectOrdinary、CorrectOverdraft | 通过。原付息日新增客户流水，次日读取并按标签修正旧笔。DTO 117–151 支持只替换命中的交易，633–645 重建日区间。更复杂历史仍可能由 DTO 537–554 因逐笔透支额变化重建其它 ID。 |
| CorrectToZero | 违规。模型中普通旧笔 1 保持有效，透支旧笔 12 保持有效。DTO 123–151 会先反转并创建零额候选，但批写 209–240 不将其视为非零新增。单账户批次无其他新增时支持该反例；同批另有新非零入账会走批写 243–275 的另一条路径。 |
| LegacyPositive、LegacyNegative、LegacyMixed、NoOverdraft | 通过。DTO 335–341 以整个列表建单片，98–109 由净额选交易类型；汇总 246–266 比较入账净额。这些样本均未触发分录；混合样本的旧单片净额可由两个方向独立求和后取整，仅核对该参数组合。 |
| LegacyJournal | 违规。现金产品可配置控制及储蓄利息科目而缺少应收应付，见 `ProductToGLAccountMappingWritePlatformServiceImpl.createSavingProductToGLAccountMapping` 317–343。旧实体现金处理器 239–243 对透支付息用利息收入科目。DTO 写服务 `selectAccountId` 721–735 使用应收 ID 0，批写 125–160 与 schema 7610–7615 的外键支持该次提交失败。 |
| LegacyRepeat | 违规。退回分支固定标签为普通，结果为负时却写成透支（DTO 90–109、335–341），再读取仍按普通查同日旧笔（621–630）。原始轨迹有两笔各 17 的有效透支付息，余额重复扣减。 |
| NewTax、TaxCorrection | 违规。读取器 525–530 用 `TaxGroupData.lookup` 38–41，税组关联为空；DTO `createWithHoldTransaction` 584–602 因此跳过税。旧税先在 DTO 123–149 被反转，随后未补。旧税样本需要有效的税组和实体税生产路径（`SavingsAccount.createWithHoldTransaction` 581–598、`TaxUtils.splitTax` 39–53），重算前后金额按 10% 均为 2 分，因此覆盖应保留税效、未覆盖税金额发生变化。 |
| TransferPreserved | 通过。样本触发只验证既有入账的 ID 和金额。 `DepositAccountReadPlatformServiceImpl.AccountTransferMapper` 1653–1679 支持关联存款转入；`AccountTransfersReadPlatformServiceImpl.fetchPostInterestTransactionIds` 241–252 查询出账 ID。模型 `linked` 始终为假，`st.transfers = {}` 不能证成真实转账关联及出账行为；`PostingPeriod.createFromDTO` 202–209 与 DTO 345–346 解释该储蓄样本的作业不发起转账。 |

## 尚缺的业务义务

- 普通年利率 0 且透支率为正是合法配置（`SavingsProductDataValidator` 145–148、454–476）。读取器 532–533 把 0 转成 null（`JdbcSupport` 115–125）。写服务 688–689 仍进计算，DTO `getEffectiveInterestRateAsFraction` 447–450 直接对 null 调用 divide，可使整个分片进入异常分支。两率均零的探针无法区分这一合法历史。普通为正、透支利率为零也无独立样本。
- 缺应收但启用现金会计的正余额路径同样有独立风险。写服务 733–734 取缺失的应付 ID，随后分录外键可能使其回滚；现有 LegacyPositive 关闭分录，LegacyJournal 只检查负余额。更正到零应补跨账户批次的提交分歧、从正负转入无对应列表时的旧流水处理，以及未变更类别和影响账户汇总的独立探针。
- 月份探针尚缺带既有已付息利息的跨期对照、旧同月异年且符号冲突、全年无新客户交易的负期初余额、半年或年度付息、非一月财年，以及对每类原始贡献日计数的检查。现有舍入及复利用例共享费率、区间和中间精度简化，覆盖固定配置和少量组合。
- Pivot、分录故障及税更正的证据有源码支持，但搜索没有运行数据库约束、并发更新、补偿或重试。探针也未核对旧分录是否冲正、转账原关联两端是否保留、税组关联 ID 及按同一付息日税的唯一性。
