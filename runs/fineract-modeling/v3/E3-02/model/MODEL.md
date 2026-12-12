# PR-6078-R01 常设转账执行模型

固定源码版本：`bc81a40d4c5624e63ef78c9e88a6e8052d0385e7`。从一次计划任务的分区查询开始，到各分区终止、汇总任务状态以及读出已提交的交易和历史行为为止。使用 `feature/` 中 PR 的用例来选取数据。常设指令在开始时已存在，包含较早业务日曾执行和本业务日先前已执行的指令。

## 生产路径

以下文件前缀均相对于包内 `src/`。记 `AT` 为 `fineract-account-transfer/src/main/java/org/apache/fineract/portfolio/account/`，`P` 为 `fineract-provider/src/main/java/org/apache/fineract/portfolio/`。

| 环节 | 源码及模型对应 |
| --- | --- |
| 入口与配置 | `AT/jobs/executestandinginstructions/ExecuteStandingInstructionsManagerConfig.java:56–72` 创建远端分区步骤和任务。 `AT/jobs/executestandinginstructions/StandingInstructionPartitioner.java:53–77` 使用配置的分区大小、各键范围，无候选时用空范围。 `P/account/jobs/executestandinginstructions/ExecuteStandingInstructionsWorkerConfig.java:68–95,98–120` 绑定 chunk 与读页大小、按同一线程执行、配置 skip policy、监听器和事务管理器。 |
| 资格与页 | `P/account/service/StandingInstructionReadPlatformServiceImpl.java:334–384` 以来源储蓄或贷款 ID 合并成分区键，先按不同键的序号分组。SQL 条件为 ACTIVE、有效期下界包含、上界排除、今日尚未成功。按 (priority,id) 升序并以严格大于上一页末元组继续。 `AT/jobs/executestandinginstructions/StandingInstructionItemReader.java:63–95` 在页空时取下一页，短页标记末页，异常包装为不可跳过的页面读取异常。优先级定义见 `fineract-core/src/main/java/org/apache/fineract/portfolio/account/domain/StandingInstructionPriority.java:24–31`。 |
| 准备 | `AT/jobs/executestandinginstructions/StandingInstructionBusinessDateListener.java:44–53` 把工作线程切到默认业务日期上下文。 `AT/jobs/executestandinginstructions/StandingInstructionItemProcessor.java:54–110` 用业务日来算固定周期和转账日期，月、年周期把不存在的日截到月末。仅在适用时查询贷款，按指令类型取固定金额或未付应付款，并在应付款周期下按租户今日判断到期。金额为空、非正或不应执行时过滤。 `P/account/service/StandingInstructionReadPlatformServiceImpl.java:399–404,566–629` 聚合业务日及以前、未结清的计划项。聚合空集的日期为空、金额为零。 |
| 金额、认领 | `P/account/jobs/executestandinginstructions/StandingInstructionItemWriter.java:62–113` 仅为允许部分支付的储蓄来源预读可支取额，足额时走全款，部分额为可支取额减在该额上的提款费并向下舍入，无正可覆盖额时仍尝试原款。提款费和可支取额见 `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java:1120–1129,3277–3280`。 `AT/service/StandingInstructionExecutionServiceImpl.java:39–65` 更新 last_run_date，认领为零直接返回，认领成功才进入同事务转账及成功历史。 |
| 转账、共享账户 | `P/account/service/AccountTransfersWritePlatformServiceImpl.java:297–377` 储蓄到贷款，先加载再扣款、还款、保存转账。储蓄到储蓄在 378–433 先执行按 ID 的悲观锁查询，再加载账户，依次提款、存入、保存。允许部分额时来源实例可能已经在 writer 中读到。贷款到储蓄在 435–477 组装、退款、入账、保存。 `P/savings/domain/SavingsAccountAssembler.java:342–348`、`fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepositoryWrapper.java:55–88` 和 `SavingsAccountRepository.java:42–49` 区分普通加载与显式排序锁。 `P/savings/domain/SavingsAccountDomainServiceJpa.java:102–169,194–250` 验证提款和存款并写入，目标产品禁止存入时可能已执行当前事务的提款。贷款普通读取见 `P/loanaccount/service/LoanAssemblerImpl.java:144–152` 和 `fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/domain/LoanRepositoryWrapper.java:78–85`。贷款还款及退款 flush 见 `P/loanaccount/domain/LoanAccountDomainServiceJpa.java:216–279,475–505`。储蓄、贷款根实体有版本字段，见 `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java:140–143` 和 `fineract-loan/src/main/java/org/apache/fineract/portfolio/loanaccount/domain/Loan.java:112–116`。 |
| 跳过、回滚、历史 | `AT/jobs/executestandinginstructions/StandingInstructionSkipPolicy.java:54–61` 忽略跳过计数，页面读取异常和列举的资源或连接异常不允许跳过。worker 配置 78–86 声明无 chunk 内重试，按 Spring Batch 单条回放。默认 JPA 事务管理器、继承连接池隔离和 checkpoint 同事务见 `fineract-provider/src/main/java/org/apache/fineract/infrastructure/core/config/jpa/JpaTransactionConfig.java:39–48`、`fineract-provider/src/main/java/org/apache/fineract/infrastructure/jobs/ScheduledJobRunnerConfig.java:102–140` 与 `fineract-core/src/main/java/org/apache/fineract/infrastructure/core/persistence/ExtendedJpaTransactionManager.java:60–76,99–113`。 `AT/jobs/executestandinginstructions/StandingInstructionItemListener.java:64–109` 对准备和写入的跳过用原指令 ID，事务同步回调在完成后记录，记录失败仅日志。 `AT/service/StandingInstructionExecutionServiceImpl.java:67–71` 新事务写失败历史。 `AT/domain/StandingInstructionHistory.java:44–92` 金额、状态、错误原因、租户钟。 `fineract-core/src/main/java/org/apache/fineract/infrastructure/core/service/DateUtils.java:65–80,238–240` 区分租户时间和业务日。 `AT/service/StandingInstructionHistoryReadServiceImpl.java:165–180,208–218,273–276` 从历史表连接指令读回。现有 API 映射取日期且把零转成空，本规则的金额和时间检查以持久化列为观察点。 |

## 初态和输入

- 用有限命名数据集参数化初态：同源优先级及分页、写入回放、很多失败、共享贷款、共享储蓄、储蓄账户串接、贷款应付款、百分比费用、同日重复认领、无候选、致命故障。保存正常转账前余额、指令类型、来源/目标身份、状态和有效期、原指令金额、可选部分、频率和开始日。初始已执行状态和旧历史来自抽象的已提交交易。业务日为四月三十日，包含不存在的月日。当应付款样本的租户日期落后于业务日时，按应付款周期及按固定周期的指令分别执行各自的时间判断。用不同区时输入独立于服务器时间验证历史。分区与页/批使用 1、2、3 和一个大于样本集的代表上界；原配置可大得多。
- 普通余额以整数货币最小单位表示，贷款目标余额用累计入账表示。可支取额度的抽象输入为这些账户余额，可选百分比或固定提款费。冻结额、最低余额和透支的组成被约化进可支取额，样本中没有额外约束。用一笔业务日到期和一笔未来到期的简化本金档表达计划查询。准备阶段查询超时作为可跳过异常输入，用指令的贷款应付款查询触发。定期存款目标的 `allowDeposit()` 返回 false，用于转账第二端失败（`fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/FixedDepositAccount.java:845–846`）。可执行的对照样本源自储蓄到储蓄、储蓄到贷款的创建路径。贷款来源虽有读取和退款分支，但样本未纳入无生产前史支持的贷款来源行。创建储蓄目标指令必须使用固定非空金额，贷款到储蓄的详情却没有来源储蓄对象，而组装器从该对象取金额币种。见 `AT/data/StandingInstructionDataValidator.java:180–189`、`AT/domain/AccountTransferDetails.java:98–101`、`P/account/domain/StandingInstructionAssembler.java:60–79,89–92`。还款自动指令的另一生产入口使用绑定储蓄作来源，见 `P/loanaccount/service/LoanWritePlatformServiceJpaRepositoryImpl.java:676–705`。基础设施故障选择在管理查询、后续页面、建事务、准备、暂存写入、提交或逐笔回放。另有失败历史独立事务无法保存后继续的输入。
- 持久状态区分账户余额、版本、当日认领、逐指令转账记录与逐指令历史。工作状态含范围、严格续页键、读入行、候选准备和待回放项、事务开始的读版本、当前加载版本、锁、暂存账户/转账/认领以及事务后的待记录失败。独立审计保留首次写入顺序、各原因的跳过、版本冲突和回放机会。

## 事件

1. 管理步骤按候选来源键生成范围，空集合提供空 worker。工作步骤的每次取页使用最新提交的资格以及已有元组游标。每页消费后同一工作者准备每条原指令。准备选择过滤、产生原始应转金额或可跳过异常。
2. 批次按准备顺序写入。对储蓄部分额的早读与后续转账账户加载保留为不同阶段。认领等待同指令未提交事务并复查日期。储蓄到储蓄先锁定两账户，随后加载，参与者间没有全局贷款锁。三种读法分别代表读已提交、MySQL/MariaDB 的普通一致读加锁读当前行，以及 PostgreSQL 的可重复读快照加序列化失败。源码记录默认池为可重复读。后两种读法都保留早期普通读的数据，PostgreSQL 路径中锁查询、条件认领和更新可能因快照旧而失效。单条回放重新读账户和版本。持锁的一方先完成，旧已加载版本的另一方在更新时失效。第三个贷款写者允许重放再次冲突。
3. 写入成功先暂存提款、入账、账面转账与相应成功或部分成功历史，整个交易提交后才持久可见。失败后批次清空暂存内容，原成功/失败成员按序逐笔重新写入。回放失败释放锁后新事务记录一条失败历史；准备异常也在事务完成后记录。故障若仅使失败历史不能写入，监听器继续。读页或步骤基础设施故障结束该分区，管理步骤汇总终态，已经提交的其它账面交易仍可见。终态自环。

## 检查与边界

- 顺序用样本固定的优先级与 ID 预期和原余额验证。另以十个单位余额和两笔各七个单位的同优先级指令，观察批回滚后较小 ID 取得付款。页覆盖以独立列出的应尝试 ID 检查，并要求能观察到提交已缩减候选集后再取页。余额、两端记录和历史记录逐项比对。
- 批次暂存后的失败、回放成功、准备失败、回放失败、不可记历史、许多跳过后续项、租户时间分别有对应触发。共享目标检查用实际已提交入账累计数与目标余额交叉核对，另记录旧版本首次冲突、单条重放及再次冲突。致命场景用终态和故障阶段判定可达，再按该场景检查既有提交与未处理资格。规则是已定项，各检查 option 为 0。
- 按源码配置和功能材料抽象 Spring Batch 的回放、事务边界和监听器时机。回放携带已准备的项目，转账金额在写入时依所加载的余额重新计算。给定输入的数据库及连接故障以 worker skip policy 能识别的资源异常表示。未执行真实框架、JPA 或数据库。事务在提交确认前失败且数据库回滚是基础设施故障样本的条件。提交结果不明、远端消息重复与调度服务重启、底层实现导致异常包装变化、循环跨账户锁的死锁、数据库超时细节、日历和贷款产品逐项重算、跨租户、本金以外的会计科目、GSIM 汇总、历史 API 的检索筛选和用户修改指令并发不在模型范围。版本冲突对比代表提交/flush 时的可观察结果，版本号的绝对增量、SQL 锁细粒度和不同 JPA 锁升级实现不作穷举验证。覆盖所列有限工作集与参数，不外推完整数据库行为。
