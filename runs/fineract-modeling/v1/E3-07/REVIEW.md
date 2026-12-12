# PR-4904-R01 独立源码复核

**结论为 revise。** 受限补录的四条交易/作业性质及重跑性质中，TLC 共报出五个反例，均有同一条源码因果链。全量补录的即时冲销成立，但模型漏掉全量日型重算丢失跨日存款的路径，不能采信该项通过。这里的反例和回滚均为静态源码判断，未运行服务。

## 初态和执行路径

- 普通入口为 `SavingsAccountTransactionsApiResource.transaction` 第 283–325 行，进入 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.deposit/withdrawal` 第 290–325、364–404 行的事务。全局补录许可先检查，之后按最近付息日和启用的放宽天数验证，严格早于才拒绝。见 `BackdatedTransactionValidationService.validateTransactionDate` 第 40–50 行和 `SavingsAccountTransactionDataValidator.validateTransactionWithPivotDate` 第 92–108 行。受限初态可在日 3 先手工付零额利息再同日存入 200 分，依据 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.postInterest` 第 564–605、641–651 行、`SavingsAccountPostInterestServiceImpl.postInterest` 第 77–110 行及 `SavingsAccountTransactionSummaryWrapper.findInterestPostedTillDate` 第 110–118 行。日型种子的存款须在各自生效业务日入账，使第一次作业能从单日存款记录开始计算。选择两位小数、正利率、无透支及有效会计映射。会计关账可在种子作业后创建，见 `GLClosureWritePlatformServiceJpaRepositoryImpl.createGLClosure` 第 64–78 行。
- `SavingsAccountAssembler.loadTransactionsToSavingsAccount` 第 354–389 行加载截点及以后的交易，无付息截点则加载全部；后者仍使用受限写分支。配置禁用放宽时，应用层不减天数，实体层仍会接收 `ConfigurationDomainServiceJpa.retrieveRelaxingDaysConfigForPivotDate` 第 381–389 行读出的存储值，见 `SavingsAccount.validatePivotDateTransaction` 第 931–946 行。冻结样例的关闭放宽且值为零，与明确启用一日放宽均可解释，不能推及所有配置状态。
- `SavingsAccount.deposit/withdraw` 第 902–917、1040–1065 行只在全量分支调用 `reverseAccrualsFrom`（第 3611–3631 行），将本账户日期大于等于 D 的原应计置为已冲销。原交易 ID 保留，`SavingsAccountTransactionReadServiceImpl.retrieveSavingsTransaction` 第 82–93 行按账户与交易 ID 返回，`service/SavingsAccountTransactionsMapper.buildSelect` 第 50–55 行投影冲销标志。域服务先采集旧交易及已冲销 ID，再保存并调用同事务会计，对应 `SavingsAccountDomainServiceJpa.handleWithdrawal/handleDeposit/postJournalEntries` 第 117–166、213–252、277–307 行。桥只提交新交易与新反转，见 `SavingsAccount.deriveAccountingBridgeData` 第 1700–1722 行。会计处理器先检查关账，再按原凭证交换借贷，见 `AccrualBasedAccountingProcessorForSavings.createJournalEntriesForSavings` 第 45–67、171–189 行、`AccountingProcessorHelperImpl.createJournalEntriesForReversedSavingsTransaction/checkForBranchClosures` 第 523–534、616–623 行和 `JournalEntryWritePlatformServiceImpl.createJournalEntriesForSavings` 第 448–464 行。
- 批量以业务日为截止日，逐账户新事务，见 `AddAccrualTransactionForSavingsTasklet.execute` 第 38–48 行及 `SavingsAccrualWritePlatformServiceImpl.addAccrualEntries/processAccrualData/addAccrualEntriesFor` 第 75–126 行。作业从 `accruedTillDate` 或激活日读全历史，沿用起始日写回；已有仍有效的同日应计时不替换；旧记录全部已冲销且重算非零时保存并记账。见其 `addAccrualTransactions` 第 138–173、185–215 行。批量可有部分账户成功，单账户 COB 参数在 `SavingsAccountRepository.findAccrualData` 第 92–112 行的 JPQL 无账户过滤，框架如何处理未使用的命名参数未核实。

## 反例及漏检

- **LimitedDepositOK、LimitedWithdrawalOK。** 日 3 为截点，入账 +100／−100 分，日 3 和 4 的旧应计各 2 分均未冲销。截点当天允许，取款后本金 100 分，且受限分支无冲销调用。无付息截点但仍启用受限分支的账户同样受该遗漏影响。
- **LimitedDailyOK、ZeroOK、RepeatOK。** 日 3 先取 100 分；作业无法替换日 3、4 活跃的各 2 分记录。再同日取 100 分时本金为零，既有应计仍有效，即使作业算出零也不会清除。穿插一次作业还可先在日 5 生成 1 分，后续补录和两次作业均不会替换该日有效记录。该组反例依赖成功的种子作业、正确的业务日与账户会计设置。旧分录未进入反向记账这一结果直接来自写路径。
- **FullDailyOK 的通过遗漏实际分支。** 日 1 存 200 分，日 4 已有应计，日 5 全量补存生效日为日 1 的 100 分。补录成功后原应计被冲销，而且利息服务将末笔现金交易的余额区间更新为日 1 至日 5，见 `SavingsAccountInterestCalculationServiceImpl.calculateInterestUsing` 第 49–70 行、`SavingsAccount.resetAccountTransactionsEndOfDayBalances` 第 832–844 行。作业的单日区间走 `PostingPeriod.createFrom` 第 115–131 行的裁剪路径，而 `SavingsAccountTransactionDetailsForPostingPeriod.toEndOfDayBalanceBoundedBy` 第 95–130 行跨日存款的加款逻辑被注释。次日起只接续未计入这 100 分的余额，预期的每日 3 分不能由该路径保证。`Model.tla` 第 22–35、100–108 行用现金前缀和直接计算，抹去了这一差异；`FullDailyUnreached` 和 `ReplacementUnreached` 的首个触发均为取款，未见这条补存路径。

## 判据和边界

| 检查 | 源码结论 |
|---|---|
| FullDepositOK、FullWithdrawalOK | 支持普通全量入账时同日及以后原应计冲销并可读回。 |
| LimitedDepositOK、LimitedWithdrawalOK | 支持反例。截点当天和有余额时可成功，未触发冲销。 |
| EarlierOK、PeerOK | 支持普通单笔交易。Earlier 只验原凭证保留，未直接验早期无新增镜像；Peer 只观察现金事件，未覆盖批量作业。 |
| NoDueOK、AlreadyOK | 支持。类型及日期守卫限制冲销范围，已冲销 ID 在入账前采集。 |
| MirrorOK、MovedOK | 支持串行且原凭证存在的按 ID 逐笔镜像，历史科目来自原分录。探针仅覆盖全量；受限失败由即时断言揭示。 |
| BalanceOK | 部分支持。应计类型没有客户余额借贷方向，但现金账簿在 `Model.tla` 第 89–93 行直接复制现金流水，且断言仅验成功事件，未建模付息修正、税费和透支。 |
| EarlyPivotOK、UnrelaxedOK、RelaxedOK | 前者有直接守卫，后两者以其他验证通过且配置值与启用状态一致为前提；两个当天接受探针均为存款。 |
| FundsOK、ClosureOK | 支持所取场景。余额校验在持久化前，关账拒绝可发生于账户与交易 flush 后；回滚依赖统一事务。Closure 探针只覆盖全量存款，不能推出所有故障路径已验证。 |
| ReplacementOK | 有条件支持按日期重建的守卫，精确金额仍取决于作业输入分段，尤其是补存路径。 |
| ZeroCloseOK | 支持月型探针。期末余额只用于写入流水属性，生成由期间利息非零决定；日 1 有 200 分、日 2 全取的例子仍产生 2 分。 |
| ZeroOK、LimitedDailyOK、RepeatOK | 支持上述受限反例。累计净额把费用科目、应付科目分别汇总，不能独立辨别不同历史科目之间互抵而留下单一科目余额。 |
| UniqueOK | 有条件支持串行同日跳过与重跑。探针条件只是作业结束，不能说明已覆盖碰撞写入。 |
| FullDailyOK | 与源码矛盾，见补存的裁剪路径。 |
| TypeOK | 状态域支持冻结金额和事件边界。直接预置有效种子、无作业失败和有限日期属于模型约束。 |

并发未覆盖。受限加载使用账户与交易的悲观锁，作业沿全量普通读取路径。账户存在版本字段，但同日应计按读到的历史计数而生成，模型的单原子 Job 不能验证重叠作业、锁的快照可见性或唯一性。见 `SavingsAccountRepositoryWrapper.findSavingsWithNotFoundDetection/findOneWithNotFoundDetection` 第 64–69、105–117 行、`SavingsAccountRepository.findOneLocked` 第 43–45 行、`SavingsAccountTransactionRepository` 第 44–55 行及 `SavingsAccount` 第 139 行。

包内模型、配置、检查清单哈希吻合。TypeOK 与 18 个通过项队列清空，各 375,267 个生成状态、124,784 个不同状态、深度 6；5 个业务反例及 23 个触发探针均有原始路径。探针只证实相应条件在冻结模型中可达。
