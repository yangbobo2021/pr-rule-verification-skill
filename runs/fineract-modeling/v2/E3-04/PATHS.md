# PR-4885-R02 储蓄应计作业源码路径

固定版本 13133527347fbdc27cb0852f7370ecd4d0b3f6ae。D 表示本轮业务日，A、B 表示不同账户，E/P 表示其共用的利息费用/应付科目。文件与行号均指包内源码。批后另开事务读应计、借贷、进度、共享科目增量。

## 入口和候选

- 2001_add_savings_accrual_job.xml:25–44 注册 Add Accrual Transactions For Savings，初始为不自动启用。JobRegisterServiceImpl.java:96–115,368–386 通过 Quartz 触发，按名称从 jobRegistry 取 Job，以 JobStarter.run 为目标，同一 JobDetail 禁止并发。AddAccrualTransactionForSavingsConfig.java:43–57 创建一个绑定事务管理器的 tasklet step。AddAccrualTransactionForSavingsTasklet.java:37–49 读取线程业务日期 D，调用 addAccrualEntries(D)，把 MultiException 包装成 JobExecutionException 抛出，成功才返回 FINISHED。
- SavingsAccrualWritePlatformServiceImpl.java:70–82 的作业入口有 @Transactional，传日期 D 和 null 账户。SavingsAccountReadPlatformServiceImpl.java:376–382 传 ACTIVE、ACCRUAL_PERIODIC，SavingsAccountRepositoryWrapper.java:237–240 透传。SavingsAccountRepository.java:92–112 还要求账户正常名义年利率大于零，关闭日及已应计日分别为 null 或 ≤D，按 ID 升序。由左联接得到产品是否允许透支和是否有映射类型 18（应收利息，AccountingConstants.java:311–326）。只有一个候选时，将其利率改为零、进度改为 D+1 或产品改为现金会计，查询结果即为空。空列表仍读取配置，循环和写入均不执行。
- 普通储蓄且**产品**允许透支、缺应收映射时直接 continue，即使实际余额为正、本会走费用/应付。其他存款类型不满足这项内层跳过条件。通过筛选后，assembleFrom(id,false) 按 ID 加载，沿普通全量交易路径，未使用 pivot 或显式账户行锁。起点取旧进度，null 用激活日。查询与配置读取处于循环外，故其错误不会触发逐账户继续逻辑。见 SavingsAccrualWritePlatformServiceImpl.java:85–115、SavingsAccountAssembler.java:343–356,383–394、SavingsAccountRepositoryWrapper.java:64–70,105–117。
- Savings COB 另有已注册业务步骤（2009_add_savings_cob_business_steps.xml:25–35）。AddAccrualForSavingsBusinessStep.java:37–47 调用账户参数重载，包装为 BusinessStepException。查询虽然声明 @Param("savingsId")，JPQL 无此条件。若仓库接受该声明，传入 A 仍能返回 A、B。COB worker 自有分块事务、异常跳过上限，writer 对账户错误直接抛出，不继承下述独立 job 的失败提交语义。见 SavingsCOBWorkerConfiguration.java:84–101、AbstractCOBItemWriter.java:90–115,132–135。

## 计算到持久化

1. 先拍下旧交易 ID 和旧冲销 ID。实际 posting 频率取账户 interest calculation type 数字，compounding 频率取 interest posting period type 数字。计算类型 1 映射每日 posting，2 在 posting 枚举中是 INVALID，使用默认截止日 D+1 再减一。账户配置 posting=1 对应每日复利，posting=8 在 compounding 枚举是 INVALID，得到空复利区间和零额。手工日可缩短日期区间；区间结束日晚于业务日则跳过。空区间仍继续存账户和调用会计。见 SavingsAccrualWritePlatformServiceImpl.java:121–168,179–204、SavingsInterestCalculationType.java:47–48,71–82、SavingsPostingInterestPeriodType.java:61–87、SavingsCompoundingInterestPeriodType.java:62–86、SavingsInterestCalculationUtil.java:45–88,93–128、PostingPeriod.java:293–305,375–387、DateUtils.java:240–265。
2. 交易明细过滤已冲销、冲销记录和有效利息/透支利息过账，未排除应计类型。刚生成的应计行不填覆盖结束日和天数，在后续重跑中因日期判断不能落入或覆盖计息区间，但仍能出现在已有应计日期集合。存款余额区间完全落入时按金额累加，部分覆盖时进入另一分支，其中存款加款是注释。首期余额及复利值从零开始，之后传递期末余额和复利，按币种取整。见 SavingsAccount.java:693–705,3722–3725、SavingsAccountTransaction.java:111–115,159–195,994–998、SavingsAccountTransactionDetailsForPostingPeriod.java:47–55,61–75,95–130、PostingPeriod.java:110–170,293–305,366–372、LocalDateInterval.java:56–69、DateUtils.java:298–304。
3. 先计算，再用区间结束日查已有应计。当天无旧行，或旧行全已冲销，才新建；一条有效加一条冲销仍跳过。新行金额为利息绝对值，overdraft_amount_derived 保留有符号利息，另存期末运行余额；零额不入交易集合。新行不会替换旧 ID。进度变量在第 179 行初始化成 fromDate，循环无赋值，202 行原样设回。首次可从 null 变激活日，已有日期不变，空区间或零额也执行 setter。激活 D−1 且 D−1、D 各有一笔覆盖当天的正存款时可产生两天应计，但进度为 D−1。第 203 行 saveAndFlush 通过级联暂写账户和应计并取得 ID，服务未使用返回对象；204 行才提交会计调用。见 SavingsAccrualWritePlatformServiceImpl.java:170–204、SavingsAccount.java:306–308,336–337,688–691,2692–2698,3680–3682、SavingsAccountTransaction.java:262–267、SavingsAccountRepositoryWrapper.java:205–207。
4. 会计桥比较旧 ID 集合，跳过冲销记录，只送新交易或新变成已冲销的旧交易。独立作业自身不做冲销或交易替换。之前已冲销的旧 ID 已在快照中。选中的产品使用应计处理器。空增量也会调用处理器，其循环为空，返回后仍有 flush。每笔先过本办公室关账门槛，再按有符号利息选科目。正值借利息费用 E、贷应付 P，负值以绝对值借应收、贷利息收入。借方查映射并 save，再独立查贷方映射并 save。其后批量 flush。两行共享 S+储蓄交易 ID、savings_transaction_id、账户 entity_id 和计提日。见 SavingsAccount.java:1687–1723,1726–1732,1749–1760、SavingsAccountTransaction.java:704–719、SavingsAccountDomainServiceJpa.java:298–317、JournalEntryWritePlatformServiceImpl.java:448–464、AccountingProcessorForSavingsFactory.java:36–48、AccrualBasedAccountingProcessorForSavings.java:45–67,171–188、AccountingProcessorHelperImpl.java:99,790–801,1014–1028,1128–1141,1380–1408,1559–1561。
5. JournalEntry.java:38–40,51–106 映射 acc_gl_journal_entry，0001_initial_schema.xml:7658–7663 显示 savings_transaction_id 外键。分录读回可用储蓄交易 FK 或 S+ID，将借贷配对（JournalEntryReadPlatformServiceImpl.java:97–113,259–264,375–391）；账户进度读 m_savings_account.accrued_till_date，储蓄应计读 m_savings_account_transaction（SavingsAccountTransaction.java:65–121）。共享 E/P 观察各预期方向的已提交会计行金额；源分录在应计作业内写，派生 organization_running_balance 和 office_running_balance 是独立任务才回填的列（AccountRunningBalanceUpdateTasklet.java:34–38、JournalEntryRunningBalanceUpdateServiceImpl.java:70–79,158–184,220–249）。试算平衡另有 tasklet 读分录（UpdateTrialBalanceDetailsTasklet.java:53–88、JournalEntryRepository.java:59–73）。

## 最小业务输入和可区分结果

正常基线用两个在 D 激活的周期应计账户，各已有一笔覆盖 [D,D] 的有效存款和天数 1，金额分别 1000.00、2000.00。计算类型 1，posting=1，365 天，币种两位，最低计息余额零，无手工日，正常年利率 36.5%，透支年利率非空且为零，产品不允许透支。应计进度为 null，映射完整。利息 0.365/365 × 本金，取整后 A +1.00、B +2.00。见 SavingsAccountTransactionDetailsForPostingPeriod.java:61–75、DailyCompoundingPeriod.java:77–94、EndOfDayBalance.java:97–129、PostingPeriod.java:366–372。

| 只改变的条件 | 中间行为 | 批后结果 |
| --- | --- | --- |
| 两办公室无 D 或更晚关账 | 两账户各 flush 一条应计和两条分录，进度都从 null 置为 D | 作业成功，E 借增 3.00，P 贷增 3.00。同一 D 再跑仍入选，但原日期与 ID 已存在，增量为零 |
| B 另一办公室，入存款后创建 B 办公室 D 日关账，B ID 小于 A | B 先 flush 储蓄应计和进度，会计在借方前抛出；外层 catch 后仍进入 A | 默认 tasklet 回滚下作业失败，A、B 都无新行，进度为 null，科目增量为零。逐户事务备选才会保留 A 应计及借贷对、E/P 各增 1.00 |
| 同一关账例，A ID 小于 B | A 完成应计和分录的 flush 后，B 才失败 | 先前 flush 的 A 写入一并撤掉；删除 B 最新关账、保持 D 重跑，两账户重新进入，E/P 仅合计各增一次 3.00 |
| B 不关账，B 产品保有 E 映射而缺少 P 映射，A 使用另外一个完整产品且共享 E | B 应计、进度已 flush，借方 repository.save 已执行，随后贷方映射空，在 AccountingProcessorHelperImpl.java:1407 取映射 GL 时抛出，末尾分录 flush 未执行 | 回滚撤掉 A、B 全部新增行。此账户解释部分写入时点，缺映射需可加载的旧配置 |
| B 加载出旧记录且透支年利率为 null | 第 164–165 行计算区间时对 null 执行 divide，B 在第 202–204 行前失败，其 catch 后仍进入 A | B 无任何写入，若此处没有代理参与者置 rollback-only，A 仍由 tasklet 对最终 checked 异常回滚。实体允许 null（SavingsAccount.java:279–282），普通构造或更新归零（第 433–438、1641–1654 行） |
| B 在单日有 20,000,000,000.00 本金、名义年率 36,500,000%，其余按基线 | 日率 1000，计算约 20,000,000,000,000.00。本金和年率可放入 DECIMAL(19,6)，输出超过储蓄交易 amount 的 13 位整数上限 | 对拒绝数值溢出的数据库，错误发生在第 203 行保存刷新，尚未调用会计。见 0001_initial_schema.xml:3673–3675,3838–3860、SavingsProductDataValidator.java:145–148。此例以可存储的已建 B 为前提，未通过 API 实跑 |
| B 加载后、flush 前由另一事务更新 B 版本，本轮 B 尝试首次写进度 | 带 @Version 的实体 stale update 可在 saveAndFlush 失败，B 会计未调用，外层仍进入 A | 区分下一账户被尝试和 SQL 可否继续。此路径依赖 JPA/数据库在 flush 报告冲突。见 SavingsAccount.java:127–140、服务第 202–204 行 |
| B 改成允许透支且有应收映射的产品，唯一交易改为 D 日取出 2000.00，透支限额足够、透支年利率 36.5% | B 有符号利息 −2.00，储蓄应计金额仍为 2.00，借应收贷利息收入，不动 E/P。删掉映射 18 会更早被筛选跳过 | 正常可读对应两条会计行；失败时这类科目遵循同一事务边界 |

关账同日创建只受未来日和更晚已存在关账限制。删除最新关账可恢复原条件（GLClosureWritePlatformServiceJpaRepositoryImpl.java:58–80,104–120）。计提时 closingDate >= transactionDate 即失败（AccountingProcessorHelperImpl.java:602–608）。

## 失败、回滚和重跑

- 循环 catch 后将 e.getCause() 放入列表，遍历结束才抛 JobExecutionException（SavingsAccrualWritePlatformServiceImpl.java:92–115）。没有 cause 的直接异常会留 null 元素，构造仍成功，但异常消息及栈格式化可能解引用 null。见 JobExecutionException.java:32–44、MultiException.java:49–84,89–117。可区分失败状态与原始原因是否被保留。
- JpaTransactionConfig.java:39–48 定义主 ExtendedJpaTransactionManager，ScheduledJobRunnerConfig.java:102–109 Batch 仓库也使用它。本路径没有逐户提交或保存点，没有用同配置 57–61 行的 REQUIRES_NEW template。会计或 flush 的运行时异常跨内层事务代理时通常标记共享事务 rollback-only。私有计算方法的运行时异常在循环内被捕获，未必有相同标记。聚合 JobExecutionException 继承 checked 的 MultiException。在 Spring Batch tasklet 默认异常回滚语义下，两条路径均以异常退出同一个工作事务而整轮回滚；不能只凭业务服务 @Transactional 的默认 checked 异常规则判定。
- JobStarter.java:77–78,101–114 看到 Batch FAILED 等状态就抛 Quartz 异常，SchedulerJobListener.java:75–92,104–112 保存失败历史。下一次调度由 NextJobParametersResolver.java:68–72 增加 run.id，重新读取当时业务日并重新查候选，无逐户 checkpoint。失败轮若整轮回滚，A、B 均无新 ID，第二轮成功后两账户都取得可读取的应计 ID。若按规则的逐户备选，失败后 A 已具 ID，重跑只补 B 并保持 A 原 ID。两种方案最终 E/P 增量可能同为 3.00，需在失败轮后和重跑后各读一次才能区分。此前已提交的有效 D 应计，重跑时日期阻止新建，旧 ID 快照阻止重复记账。全部已冲销的 D 行允许新建并给新 ID 配新的借贷对，原行及其引用仍在。若历史上仅有一条有效 D 应计却缺分录，同一 D 重跑既看见日期又已经拍下 ID，不补旧分录。
- 把计算类型由 1 改为 AVERAGE_DAILY_BALANCE=2、保留 posting=1，同一笔完整覆盖 D 的 1000 存款。D 首轮可算 1.00；后续业务日变 D+1 且原交易未变时，INVALID posting 路径窗口由 [D,D] 变 [D,D+1]。原来仅覆盖 D 一天的存款仍贡献原金额（EndOfDayBalance.java:139–166），D+1 日期可再生成 1.00。以结束日去重和已有交易 ID 筛选可证同一天的已提交交易不会被这条作业重复入账，不能直接外推到推进日期后的重叠计息窗口。

## 未核实前提

- 未运行服务或数据库。包不含 Spring Batch tasklet 实现，整轮回滚依赖其默认事务规则。Spring Data 会接受、忽略还是拒绝未在 JPQL 使用的命名参数 savingsId 也待实际运行核实，影响两个入口是否进入循环。
- 正常例假定配置可读、币种和映射有效且无并发修改；共享 GL 是持久化会计行的效果，不把另一个余额任务的派生列当作即时提交证明。循环会继续迭代，但已失败的连接及持久化上下文是否还允许后续 SQL 取决于具体数据库错误。独立作业与 COB 同时运行，以及并发两轮，均不能从本作业单独查日期的流程推出唯一写入。
