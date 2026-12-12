# 储蓄补录与应计的有限模型

模型针对 PR-4904-R01 和固定修订 69da08b9efd04e15156d3436b5285ab59e259ba7。观察点是一次存取款返回后，以及目标账户一次应计作业结束后。两个普通储蓄账户串行提交，主账户的日期 1 至 3 表示同月内相邻业务日，日 0 是激活前。金额用整数分，年息 36.5%、365 天制、最低计息余额零，同月月复利，正负利率相同。业务日由脚本推进，与交易生效日和创建顺序分别记录。受限或会计关账等条件来自操作和配置，失败可由源码中的业务守卫解释。

## 已核对的实现

以下为包内 `src/` 下模块及 Java 文件名，可在该模块内按文件名定位。

| 模块与文件 | 模型采用的实现 |
| --- | --- |
| fineract-provider · SavingsAccountTransactionsApiResource.java 308–325、SavingsAccountWritePlatformServiceJpaRepositoryImpl.java 290–325、364–404 | 存取款分派、有效日和金额、账户装载、界限验证、领域调用及事务边界。 |
| fineract-core · SavingsAccountTransactionDataValidator.java 92–108、BackdatedTransactionValidationService.java 40–50、ConfigurationDomainServiceJpa.java 367–388 | 全局补录限制与截止日校验独立。受限且有 P 时，放宽开关决定 API 的截止日 P−N 或 P，早于才拒绝。 |
| fineract-provider · SavingsAccountAssembler.java 344–393；fineract-savings · SavingsAccountTransactionRepository.java 44–55、SavingsAccountSummary.java 81–86 | 受限加载从 C 开始，包含已冲销记录。放宽时仅取恰好 C−1 的有效行中最大 ID 的运行余额，找不到则为重载后的初始零。关闭放宽时也用该初始余额。P 为空加载全部主账户交易。 |
| fineract-savings · SavingsAccount.java 861–948、987–1080、1207–1283、3611–3637；fineract-provider · SavingsAccountDomainServiceJpa.java 117–173、213–254、277–307 | 全历史模式冲销主集合日期 ≥ D 的应计，再加入存取款。受限模式加入临时集合并保存，跳过应计冲销。最近有效付息日后走计算，之前走重付息。取款可能在内存已经修改后因余额失败。 |
| fineract-savings · SavingsAccount.java 740–844、1687–1722；fineract-savings · SavingsAccountTransaction.java 469–475、673–688 | 应计不增加客户余额，但有效行能分隔余额段。最后一行余额段截止交易执行业务日。已冲销行清除派生余额字段。桥接仅发送新增行和首次变为已冲销的旧行。 |
| fineract-provider · AccrualBasedAccountingProcessorForSavings.java 45–68、171–189、AccountingProcessorHelperImpl.java 523–534、616–623；fineract-accounting · JournalEntryRepository.java 30–34 | 先验关账，再写会计；从原交易 ID 取原系统分录，对原科目交换借贷，保留原分录。应计按符号选科目。模型用同 ID 下的原分录及其追加镜像表示可见回读。 |
| fineract-provider · SavingsAccrualWritePlatformServiceImpl.java 75–125、129–215；fineract-savings · SavingsAccountRepository.java 92–112 | 作业每账户独立提交，透支储蓄缺映射时跳过；按主集合处理。游标为空用激活日，保存起日而非区间末日。区间结束日是应计日期，作业快照统计同日全部及已冲销记录；同日有有效行时跳过，金额为零不写。 |
| fineract-core · SavingsInterestCalculationUtil.java 45–90、93–128、PostingPeriod.java 110–171、293–305、348–411、503–529、MonthlyCompoundingPeriod.java 46–97、114–165 | 作业以计算方法选过账区间，日余额生成每日区间，平均法落入 INVALID 并以本次运行日结束。产品过账 MONTHLY 被用作月复利，ANNIVERSARY_MONTHLY 被转换成 INVALID，因而没有复利区间。 |
| fineract-core · SavingsAccountTransactionDetailsForPostingPeriod.java 47–75、95–130、LocalDateInterval.java 56–69、DateUtils.java 298–304 | 完整包含的交易余额段正常加减，重叠后裁剪的余额段对存款不执行已注释的加法。裁剪起点晚于交易日时不重复应用本金。缺余额段的应计行不参与；无任何余额段时从前区间收盘余额补齐。 |
| fineract-savings · SavingsAccountInterestCalculator.java 55–143；fineract-provider · SavingsAccountPostInterestServiceImpl.java 48–169、SavingsAccountWritePlatformServiceJpaRepositoryImpl.java 566–605、624–669 | 受限截止日历史包含一笔同月手工付息 P，模型代表一段正常正息付息及其重报。普通付息用真正的过账与复利配置，与作业枚举来源不同。 |
| fineract-provider · SavingsAccountTransactionReadServiceImpl.java 73–93、JournalEntryReadPlatformServiceImpl.java 246–264 | 成功提交后旧交易按账户及 ID 可读，保留日期、类型、原金额及冲销标志；原分录和镜像按相同会计交易号可追溯。 |

原路径图的跨日例需附加余额段条件。假设唯一一笔存款在日期 1 生效、在业务日 2 保存，余额段为 [1,2]。日余额作业处理日期 1 时用裁剪分支，存款增量不进入期初零余额；日期 2 延续零。若存款在业务日 1 保存，同一区间 [1,1] 则完整包含，先计出该日利息，随后空期间沿用上期收盘。使用平均法时，同一 [1,2] 段可被大区间完整包含。模型保留完整包含、裁剪、无段与零日余额段的差别。

## 状态、初始历史与操作

两账户状态分别保存按创建顺序产生的交易 ID、日期、类型、符号金额、冲销状态、运行余额与余额段，以及按同一 ID 追溯的原始和追加分录。日期排序用交易日期再用创建 ID。账户另存摘要余额和应计游标。模型记录最后一个操作的输入、提交前状态与结果，性质在外层事务结束后读取持久状态。初态没有交易、分录或游标。脚本从实际存取款和作业生成旧应计，并按需切换全历史/受限、放宽和当前科目映射；有 P 的脚本通过先前付息生成 P 及分录。其他账户用自己的存款、作业和余额生成同日期的应计。

每个脚本一步是推进业务日、设置配置、存取款、作业或手工付息。存取款先验证日期，再加载范围并记录快照，构造冲销标记及新行，重算余额段并验证取款，检查所有消息日期的会计关账后提交预备状态。失败保留旧状态。作业筛选后读全量，按区间顺序计算带符号金额，再用操作前的同日日期快照进行非零写入，刷新游标并桥接分录。各脚本有限，末尾自环。

## 规则检查

属性从命令前的持久行推导受影响 ID 和日期，再从保留原交易及其原分录计算期望净额；规则的重跑金额从生效日及实际存取款独立聚合。成功和成功后效果分别检查。覆盖全历史及受限存取款、截止日早于/等于/晚于、P 缺失、空受影响集合、旧行只镜像一次、区间末余额零而期内应计非零、重算为零、原 GL 映射与新映射、负转正应计、余额失败与已关账回滚、串行补录/替换/重跑，以及不同日期的替换合计；每个检查均有单独的触发观察算子。

本模型限于指定普通储蓄产品及具体日期范围。手续费、冻结款、有税付息、转账、非普通储蓄品类、GSIM、引擎复核挂起、非测试利率与舍入模式、跨月复利和数据库故障没有展开。会计镜像模型限于作业产生且有系统分录的记录；当前无记账、人工分录及无原始账的迁移旧行没有实例。透支本金会计覆盖初次转负、后续正存款偿还透支的分账。持续负余额的多次取款及由此触发的普通交易替换未展开。未来游标的来源未证实，模型从正常空游标生成日期 1。批作业账户固定有效、正名义利率、无关闭日期且当前使用定期应计，单独覆盖透支应收科目缺失的筛选。模型仅检查普通批作业。COB JPQL 参数未用于谓词及其运行时校验结果未验证。未假设并发替换去重，隔离、乐观版本、锁和调度没有在包内形成可验证的交错提交保证。模型和源码推导不代表服务上的实测。


GL 映射更换可通过储蓄产品更新命令触发，见 fineract-provider 中 SavingsProductWritePlatformServiceJpaRepositoryImpl.java 168–176、ProductToGLAccountMappingWritePlatformServiceImpl.java 432–454。缺少类型 18 的场景将两次产品会计配置修改合并为一个无交易的配置事件。切换会计规则会重建映射，切回定期应计可省略应收利息映射，见 fineract-accounting 中 ProductToGLAccountMappingFromApiJsonDeserializer.java 232–246、ProductToGLAccountMappingHelper.java 77–86。原应计和原分录已在此事件前由正常作业提交。

## TLC 结果

包内包装器使用 TLC2 2026.12.06.053005（ee917f6）。从临时复制目录以 `../tlc Model.tla` 执行，先检查原配置，再为每次运行另加一个 `INVARIANT`。30 个初态，285 个生成状态，255 个不同状态，队列清空，深度 14。类型检查通过。33 个触发断言均找到观察状态，23 项性质穷尽通过，10 项有反例。周年月参数是生产者诊断，其场景处于第一笔有效应计生成前。

| 首次反例 | 可复现步骤与观察值（金额为分） |
| --- | --- |
| RestrictedReversal、ExactMirror | 日期 1 存 100000，作业生成有效应计 100。切为受限且无 P，同日再存 50000。客户余额 150000，旧应计仍有效，其借贷原分录保持。 |
| CustomerBalance | 日期 1 存 100000、日期 2 存 10000，期间分别应计；日期 3 手工付息 210、再存 100000，余额为 210210。切为不放宽的受限模式，在日期 3 再存 50000。读回余额为 150210，按余额变动应为 260210。该范围装载从日期 3 开始且期初余额未设，见 SavingsAccountSummary.java 85–86、SavingsAccountAssembler.java 378–381、SavingsAccountTransactionSummaryWrapper.java 98–103。 |
| RestrictedRecomputed | 无 P 的受限存款反例再运行作业，旧应计 100 已占日期，修正后的日应计 150 没有写入。 |
| RestrictedRecomputedPivot | 日期 2 存 100000 并应计；日期 3 付息、存 100000 并应计，随后开启放宽至日期 2，再补存 50000、重付息并运行作业。日期 3 旧有效应计仍为 200，历史余额应计为 250。 |
| TotalInterest、TotalGL | 平均法下日期 1 存 100000 当日生成应计 100，日期 2 全取后重新运行。日期 1 与日期 2 各有有效应计 100，同一区间覆盖累计结果和科目净额为 200，独立轨迹结果为 100。 |
| CropInterest | 日期 1 存 100000 并应计。日期 2 补存 50000 至日期 1 后重算，原日期 1 应计已冲销；新日期 1 和 2 各写 100，规则期望各 150。跨日裁剪分支忽略本次 50000 存款增量。 |
| SpanInterest | 平均法在业务日 2 补录日期 1 存 100000、作业应计 200。日期 2 存 50000 冲销旧行，推进业务日 3 后首次重跑。日期 3 应计写 250，仅计入保存过的日期 1 和 2 余额段，独立重算应为 400。 |
| EnumInterest | 日余额法的周年月过账产品，日期 1 存 100000 后应计未写。产品过账值被当作复利枚举解码为 INVALID。期望日金额 100。 |
