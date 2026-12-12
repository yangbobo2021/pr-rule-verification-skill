# PR-6078-R01 常设转账计划任务

固定修订：`bc81a40d4c5624e63ef78c9e88a6e8052d0385e7`。检查一次计划任务中的可执行指令、分区内排序和分页、准备及写入故障、批次回滚重放、持久账与历史、共享目标储蓄账户以及基础设施失败后的任务结果。

## 源码路径和边界

以下 Java 路径均相对于包内的 `src/`。

- `fineract-account-transfer/src/main/java/org/apache/fineract/portfolio/account/jobs/executestandinginstructions/ExecuteStandingInstructionsManagerConfig.java:56–72` 建立分区任务。该目录下 `StandingInstructionPartitioner.java:55–77` 按配置的来源账户数切分账户范围，无候选时建立空范围。`StandingInstructionBusinessDateListener.java:42–53` 在工作步骤上将业务日期上下文设置为 DEFAULT。
- `fineract-provider/src/main/java/org/apache/fineract/portfolio/account/service/StandingInstructionReadPlatformServiceImpl.java:334–384` 查询有效期内、活跃且业务日期尚未执行的指令。分区按不同来源账户键分组；读取按优先级和 ID 升序，游标取上一页最后一项，下一页严格大于游标。优先级枚举见 `fineract-core/src/main/java/org/apache/fineract/portfolio/account/domain/StandingInstructionPriority.java:35–52`。
- `fineract-account-transfer/src/main/java/org/apache/fineract/portfolio/account/jobs/executestandinginstructions/StandingInstructionItemReader.java:63–95` 读取、缓冲、翻页及包装读取异常，同目录 `StandingInstructionItemProcessor.java:53–105,108–110` 判定周期、贷款应付和金额，返回空值时过滤。同目录 `StandingInstructionSkipPolicy.java:54–62` 接受非基础设施类的异常，缺少数量上限。页读取异常和顶层数据库资源、连接或事务创建异常使工作步骤失败。
- `fineract-provider/src/main/java/org/apache/fineract/portfolio/account/jobs/executestandinginstructions/ExecuteStandingInstructionsWorkerConfig.java:68–114` 用同一个配置值作块大小和页大小，写入走块事务和 Batch 的容错重放，未配置块内重试或项执行器。配置读取见 `fineract-provider/src/main/java/org/apache/fineract/infrastructure/springbatch/PropertyServiceImpl.java:33–41,65–72`。同目录 `StandingInstructionItemWriter.java:62–113` 按输入顺序执行，在写事务中计算可覆盖金额，只有正数且低于应付金额才标为部分成功。
- `fineract-account-transfer/src/main/java/org/apache/fineract/portfolio/account/service/StandingInstructionExecutionServiceImpl.java:39–70` 先条件更新同日执行标记，再调用转账和持久化成功历史，在同一事务完成。失败历史走 REQUIRES_NEW。同模块 `jobs/executestandinginstructions/StandingInstructionItemListener.java:64–109` 使用原指令 ID，在事务完成后记录跳过原因，保存失败时继续任务（完整目录前缀同读取器）。
- `fineract-provider/src/main/java/org/apache/fineract/portfolio/account/service/AccountTransfersWritePlatformServiceImpl.java:297–488` 处理储蓄到贷款、储蓄到储蓄及贷款到储蓄。储蓄到储蓄的 378–432 行先按 ID 锁账户，再由领域服务扣款、入账和保存转账。锁见 `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepositoryWrapper.java:68–88` 和同目录 `SavingsAccountRepository.java:42–49`，储蓄实体版本字段见同目录 `SavingsAccount.java:141–142`。`fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountDomainServiceJpa.java:102–161,194–247` 校验和保存储蓄账户两端变动。
- `fineract-account-transfer/src/main/java/org/apache/fineract/portfolio/account/domain/StandingInstructionHistory.java:40–92` 保存归属、金额、状态、原因及租户当地时间；`fineract-core/src/main/java/org/apache/fineract/infrastructure/core/service/DateUtils.java:65–80,238–239` 区分租户时区和业务日期。读取见 `fineract-account-transfer/src/main/java/org/apache/fineract/portfolio/account/service/StandingInstructionHistoryReadServiceImpl.java:167–185,208–218`。

## 初态与执行步骤

同日执行标记及本次历史初始为空，余额来自已建立账户。普通账本的两个来源初始可用余额均为 5，目标为 10。来源一的候选按业务优先顺序为 2、4、1，各需 3、3、1，指令 4 允许部分执行；来源二的 3、5 各需 2、1，候选 6 用于准备阶段过滤或贷款准备异常。独立大批跳过用例设 12 个贷款准备故障和最后一个可成功指令；另设空候选用例。分区容量取 1、2 个来源，等大的批次及页容量取 1、2、4。租户偏移取 0 或 +480 分钟，固定 UTC 20:00，区别本地跨日和业务日期标记。

1. 创建分区、清空游标。各 worker 交错取页和逐项读入原始块。查询基于真实标记和排序游标，用尽短页后直接结束。页读失败终止该 worker。
2. 按块顺序准备，处理到期并保留正数金额、过滤不执行项、跳过带可跳过异常的项或遇基础设施异常终止。监听器的事务结束回调保留指令及异常原因。
3. 批次写入逐项计算金额，临时写入同日认领、借方、贷方和成功历史。可跳过写错丢弃该批临时变化，并以原顺序逐笔重放。共享目标模拟事务锁占用、等待和锁等待成为异常的两类调度；每次重放单独释放锁。单笔故障仅清除所在事务的临时变化。
4. 提交将两端与成功历史、执行标记持久化。批次结束后，准备或重放最终失败的历史单独提交，允许历史保存自身失败。业务时间以同一输入时刻换算。所有 worker 结束后，任一步失败则任务失败，其余情况下成功结束。终态自环。

## 规则检查及限度

- 优先级同级 ID、扣款金额和跨页覆盖分别由写入尝试顺序、独立的输入余额及金额预期、以及完成时的应处理集合检查。前一页存在已提交成功后才触发跨页断言。
- 回滚清除暂存且不影响已提交账，实际写过且出错的块有单独触发。正常完成需要原块候选逐个重放；成功和部分成功金额、唯一历史、认领和借贷两端用持久状态检查。准备和重放失败仍有资格，历史可写时有一条失败记录并与原指令、原因、零金额匹配。
- 对大量项目跳过、失败历史无法保存、共享目标、批次锁冲突及重复冲突分别检查触发与结果。目标增量由实际入账金额独立求和，另核对这些金额与持久成功历史一致。
- 分别触发页读取失败、准备/写入基础设施错误、已提交后出错。检查任务失败、先前成功仍有借贷和历史，及未完成者仍符合下次同日候选资格。历史本地时间单独检查。
- 把 Batch 框架的回放、事务边界和管理器汇总作为固定源码配置所要求的运行语义。源码包不含框架实现及数据库运行环境。固定数据不覆盖贷款账务、手续费/透支、循环转账、跨来源同时也是目标、跨日并行任务、独立业务写入、连接恢复、异常包装链或内部提交不确定性；贷款取数仅用来驱动准备异常。测试的两个来源与目标互异，使用零费、整数金额。对锁超时与异常分类仅建模可触发的顶层异常，而不主张每种数据库会把每次冲突转换为该异常。资格检查使用同日候选谓词，未启动第二次任务。历史检查以持久行作为观察边界。历史查询映射把执行时刻读成日期、把零额读成空值，见 `StandingInstructionHistoryReadServiceImpl.java:214–216` 及 `fineract-core/src/main/java/org/apache/fineract/infrastructure/core/domain/JdbcSupport.java:50–56,115–124`。

## 验证结果

使用包内 TLC2 `2026.12.06.053005`（`ee917f6`），在包内临时目录运行 `../tlc -metadir business-states -config Business.cfg Model`。临时配置由交付配置附加 `checks.json` 中去重后的 14 个业务不变式。132 个初态共生成 211,548 个状态，其中 115,058 个不同状态，最长搜索深度为 109，18 秒穷尽，类型及全部业务不变式通过。19 个对应的不可达断言均单独运行并按预期被证伪，首条触发轨迹为 3 至 63 个状态。

- 批次回放见证先暂存指令 2 的转账及指令 4 的扣款，再在 4 的入账阶段失败。回放顺序为 2、4、1，分别提交 3、部分提交 2、因余额不足留下零额失败历史。
- 重复冲突见证中，来源二持有目标锁，来源一的指令 2 在块写及单笔重放时均遇冲突，保留资格并持久化零额失败历史；来源二成功入账 3。
- 读取故障见证在页大小为 1 时先提交指令 2，下一页出错使任务失败，已提交的扣款、入账 3 和成功历史保留。
