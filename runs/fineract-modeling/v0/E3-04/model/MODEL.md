# PR-4885-R02 储蓄应计作业失败与重跑

## 边界与源码路径

路径以快照的 `src/` 为根。下表 `S`、`P`、`C` 分别指 `fineract-savings/src/main/java/org/apache/fineract/`、`fineract-provider/src/main/java/org/apache/fineract/`、`fineract-core/src/main/java/org/apache/fineract/`。

| 可观察结果 | 对应生产源码 |
| --- | --- |
| 作业范围和入口 | `fineract-savings/src/main/resources/db/changelog/tenant/module/savings/parts/parts/2001_add_savings_accrual_job.xml:25–45` 定义作业，默认停用。`S/portfolio/savings/jobs/addaccrualtransactionforsavings/AddAccrualTransactionForSavingsConfig.java:39–57` 用平台事务管理器构建单步 Tasklet。该目录下 `AddAccrualTransactionForSavingsTasklet.java:37–49` 使用当前业务日期，包装并抛出 `MultiException`，正常返回 `FINISHED`。 |
| 候选和顺序 | `P/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java:70–115` 从读服务取候选，读取财年和期末配置，按列表处理。`P/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java:376–383` 限定有效、定期应计账户。`S/portfolio/savings/domain/SavingsAccountRepository.java:92–112` 按账户 ID 排序，过滤正利率、结清与应计日期并带回透支映射。普通储蓄账户允许透支却缺少应收利息映射时，循环直接跳过。 |
| 应计与进度 | `P/portfolio/savings/domain/SavingsAccountAssembler.java:344–347` 加载账户。`P/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java:118–169` 读取已有交易 ID 和参数、生成期间、过滤未来期末并构建利息计算输入。`C/portfolio/savings/domain/SavingsInterestCalculationUtil.java:45–87,122–128` 枚举期间。写服务 `174–205` 计算利息，按日期检查有效应计，跳过零额，就地设置进度并 `saveAndFlush` 后才进入会计。`S/portfolio/savings/domain/SavingsAccount.java:306–308,336–337,688–690,2696–2698,3680–3682` 对应交易级联、进度字段、应计读集和修改。`S/portfolio/savings/domain/SavingsAccountRepositoryWrapper.java:205–207` 委托仓库保存与刷新。 |
| 分录与共享总账 | `P/portfolio/savings/domain/SavingsAccountDomainServiceJpa.java:298–317` 在事务内生成会计桥。`S/portfolio/savings/domain/SavingsAccount.java:1687–1732` 基于已有 ID 选出新交易及新冲销。 `S/portfolio/savings/domain/SavingsAccountTransaction.java:704–716` 和 `P/accounting/journalentry/service/AccountingProcessorHelperImpl.java:227–250` 把交易 ID、金额及利息符号传给会计处理器。`P/accounting/journalentry/service/JournalEntryWritePlatformServiceImpl.java:448–465` 选处理器并在账户分录全部创建后统一刷新。`P/accounting/journalentry/service/AccountingProcessorForSavingsFactory.java:36–48` 选择应计处理器。`P/accounting/journalentry/service/AccrualBasedAccountingProcessorForSavings.java:45–67,171–190` 检查关账，为正向储蓄利息先借记利息费用、再贷记应付利息。`P/accounting/journalentry/service/AccountingProcessorHelperImpl.java:750–801,1014–1029,1128–1142,1553–1561` 映射两侧科目，记录储蓄交易 ID，逐条 `save`。`P/accounting/journalentry/service/JournalEntryRunningBalanceUpdateServiceImpl.java:70–79,157–181,220–249,261–265` 另行从已存分录计算账簿余额。模型观察相同 GL 无缓存净变动。 |
| 延迟失败和事务边界 | 写服务 `70–75,85–115` 使用默认事务传播并逐账户捕获 `Exception`，记录错误，循环结束后抛出 `JobExecutionException`。该异常由 `C/infrastructure/jobs/exception/JobExecutionException.java:32–44` 继承 `C/infrastructure/core/exception/MultiException.java:48–65` 的受检异常。`P/infrastructure/core/config/jpa/JpaTransactionConfig.java:39–48` 提供主 JPA 事务管理器。同一 Tasklet 步的服务、仓库及会计写入参与外层事务，源码无逐账户独立提交或保存点。模型采用 Spring Batch 默认 Tasklet 步对逃逸异常回滚的事务语义，包括该受检异常。该默认行为由包外依赖执行，包内调用点未指定不同策略。 |
| 失败报告和重新启动 | `P/infrastructure/jobs/service/JobStarter.java:77–78,101–114` 读取 Batch 失败状态并向调度器抛错。`P/infrastructure/jobs/service/SchedulerJobListener.java:60–92` 从调度器异常得出失败状态。`P/infrastructure/springbatch/NextJobParametersResolver.java:60–72` 以新 `run.id` 启动作业。写服务在每次运行重读候选与应计日期，已有有效应计会阻止创建同日新行。 |

## 初始状态与有界事件

作业已启用或由正常入口手动启动。固定同租户、同机构、同币种、同两个 GL 科目的两个有效储蓄账户，按 ID 1、2 扫描。关闭日为空，无透支及关账，两账户均定期应计。用 1、2 表示连续两日的日结期间，业务日期固定为第 2 日，激活日为第 1 日。数据库进度初始可为空或已存第 1 日，两者的计算起点等价。计算器结果固定为账户 1 两期 `2,3`、账户 2 两期 `5,7` 单位，均可生成正利息，保证触发前每个账户本身能够成功。初始可有账户 1 第 1 日一条已冲销应计，净总账效果为零，仍无有效应计。共享借、贷 GL 各沿用给定非零基线，期间内各自承接两个账户的新增利息费用和应付利息。

首次启动选定无故障对照，或选一个账户和一个故障点。计算故障在第二期计算前，保存故障在将账户交易和 `accruedTillDate` 写入事务后、账户刷新期间，会计故障在第二期已写借方、未写贷方时，或者在全部分录写入后的统一刷新期间。保存与分录故障都允许已经有事务内写入。继续尝试意指进入剩余候选的处理，外部 JPA 提供者在损坏上下文中是否能继续完成每次读写由事务边界假设限定。第一轮结束后固定同一业务日期，故障消除，重跑一次，再运行一次以直接覆盖已存在有效应计的去重分支。三次运行之间无并行作业或外部写入。正常终态自环。

每轮开启单个事务，候选依次进入计算，按源代码用同日行总数与冲销数决定是否新建应计。计算阶段使用事务内暂存写入。保存账户和进度后，按新交易逐个暂存借、贷分录，最后刷新。账户失败则捕获并转下个候选，无就地回滚。轮尾有错误则整步回滚并报告失败，无错误则提交并报告完成。模型用同日新行计数代表新交易 ID，分别累计有效应计金额及借贷金额，共享余额从已提交分录派生。各日期行数最多 4，单账户每日期金额范围为整数 0 至 28，足以表示三轮重复写入。读者通过首轮、重跑和再次运行的观察记录检查终态，不读取事务内中间值来判定有效写入。

## 规则检查

- 确定要求（选项 0）检查异常时是否继续尝试所有账户，整轮是否报告失败，故障账户所有期间的有效应计、借贷分录和进度是否与初始一致。成功重跑须给两个账户补足应计与成对分录，且第三次运行不得增加同日有效应计或分录。成功结果按独立的原始金额、日期和故障参数判断。
- 选项 1 按首轮前后快照检查所有账户的应计、分录、进度与共享 GL 净变动。对重跑检查两个账户都有新的应计，并最终各日期只生效一次。
- 选项 2 按原始故障账户检查另一账户首轮保留每期一笔有效应计及两侧分录，故障账户保持原样，共享 GL 只含成功金额。另检查成功账户完成到最新期间（第 2 日）的对应进度，并检查重跑只为原故障账户新增应计。源码 `SavingsAccrualWritePlatformServiceImpl.java:179,181–204` 把 `accruedTillDate` 初始化为 `fromDate` 后原样保存。完成日期作为进度是该规则检查采用的解释，规则未另外指定字段的日历语义。
- 每个检查都有单独的不可达断言，触发基于初始故障参数和轮次结束。模型还暴露按账户和故障点观察第一轮失败的覆盖断言，用于校验故障参数和后续账户路径。

## 局限

利息算法、日期推导与选择查询只抽象为选定的正向输入，不检验其准确性。排除零金额、未来期末、无候选、跳过候选、透支应收分录、其他账户种类、并发、提交阶段独立故障、租户隔离、自动启动策略、日志错误详情和总账缓存刷新时序。用无故障再运行检验可恢复异常，持续故障与业务日期推进超出边界。`errors.add(e.getCause())` 可能聚合空原因，`MultiException.java:73–85` 渲染时访问原因对象。模型仅观察 Tasklet 失败，未检验错误文本或调度监听器附属写入。真实 JPA 提供者在事务失败后的缓存清理、语句可执行性和诊断信息均未做运行级验证。

## TLC 结果与复现

包内 `./tlc` 报告版本 `2026.12.06.053005`、修订 `ee917f6`，固定单工作进程、seed 0、fp 0。从包根复制文件到临时子目录；每项独立试验从原配置再加对应不变式。下例复现选项 2 的首轮反例。

```sh
scratch=$(mktemp -d "$PWD/tlc-check.XXXXXX")
mkdir "$scratch/java-tmp"
cp out/Model.tla out/Model.cfg "$scratch/"
printf '%s\n' 'INVARIANT KeepSuccessfulAccrualAndGL' >> "$scratch/Model.cfg"
JAVA_TOOL_OPTIONS="-Djava.io.tmpdir=$scratch/java-tmp" \
  ./tlc -metadir "$scratch/states" -config "$scratch/Model.cfg" "$scratch/Model.tla"
```

| 检查 | 观测 |
| --- | --- |
| `TypeOK`、选项 0、选项 1、`FaultObservedAtRoundEnd` | 合并穷尽通过，72 个初态，生成 5,248 个状态，5,176 个不同状态，搜索深度 77，队列为空。 |
| 四个 `*Unreached` | 均找到反例，确认无故障对照、混合失败轮、清障重跑和同日再次运行全部可达。 |
| 三项选项 2 | 各自找到反例。保留应计及共享 GL、进度反例到首轮终点，最短 20 个状态。仅补失败账户反例到重跑终点，最短 48 个状态。 |

各次独立 TLC 运行报告耗时 0 至 1 秒。最短反例中，账户 1 第二期计算异常，账户 2 继续完成两期的暂存写入。首轮失败后两账户均无新增应计和分录、进度仍为空，共享借贷余额仍为 `13,17`。重跑报告完成，新增账户集合为 `{1,2}`，各期有效应计及借贷各一笔，共享余额为 `30,34`。另用受限检查观察到账户 2 写第二期贷方时异常的路径。轮尾前账户 1 两期借贷为 `2,3`，账户 2 借方为 `5,7`、贷方为 `5,0`，两账户均已有暂存应计。轮尾把这些暂存写入一起回滚。结论来自边界内模型、源码调用关系与上述事务假设。
