# 储蓄截点模式的有界实现模型

## 范围与源码

检查 PR-1933-R02 指定的普通、已激活储蓄账户。以下路径中的 P、S、C 分别指 `src/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings`、`src/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings`、`src/fineract-core/src/main/java/org/apache/fineract/portfolio/savings`。

| 路径 | 实现依据 |
|---|---|
| REST 与事务 | P/`api/SavingsAccountTransactionsApiResource.java` 308–325、369–382，`api/SavingsAccountsApiResource.java` 545–551，`api/SavingsAccountChargesApiResource.java` 218–229。P/`service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java` 279–327、352–391、507–538、550–590、609–654、739–779、1341–1401。冲正命令事务见 P/`handler/ReverseTransactionSavingsAccountCommandHandler.java` 34–45。 |
| 账户和历史装载 | P/`domain/SavingsAccountAssembler.java` 342–386。S/`domain/SavingsAccountRepositoryWrapper.java` 52–72、124–138，`domain/SavingsAccountRepository.java` 42–44，`domain/SavingsAccountTransactionRepository.java` 44–55。无结息日时全读，有限查询包含截点当天。宽限回溯只查起始日的前一日，按 ID 选最后一笔有效交易。非宽限模式不加载期初余额，实体上的余额字段为瞬态且默认零。 |
| 存取款、校验与减免 | P/`domain/SavingsAccountDomainServiceJpa.java` 90–153、163–229、274–284、296–349。P/`data/SavingsAccountTransactionDataValidator.java` 91–107。S/`domain/SavingsAccount.java` 1047–1093、1179–1319、1322–1437、1465–1516、2346–2409、2841–2892、3063–3105、3300–3330。免费额度耗尽调用的 `payCharge` 明确使用全量集合。实体映射 309–326 表明常规集合级联持久化，有限集合为瞬态并单独保存。 |
| 运行余额、利息与税 | S/`domain/SavingsAccount.java` 518–598、624–649、696–808、839–991、1114–1121。S/`service/SavingsAccountPostInterestServiceImpl.java` 46–188。C/`domain/SavingsHelper.java` 50–95，`domain/interest/PostingPeriod.java` 96–166、243–264、288–318，`SavingsAccountTransactionDetailsForPostingPeriod.java` 61–130，`EndOfDayBalance.java` 63–88，`MonthlyCompoundingPeriod.java` 114–170。保留运行余额和计息期初两个输入，计息按有效非结息交易的区间及其开闭余额计算。 |
| 摘要与会计 | S/`domain/SavingsAccountSummary.java` 39–112、115–205、210–262，`domain/SavingsAccountTransactionSummaryWrapper.java` 34–165。P/`service/SavingsAccountReadPlatformServiceImpl.java` 489–522、940–972 以持久余额减去冻结额得到可用余额。S/`domain/SavingsAccount.java` 1795–1831 使用操作前的 ID 和冲正 ID 分派会计事件。现金会计处理见 `src/fineract-provider/src/main/java/org/apache/fineract/accounting/journalentry/service/CashBasedAccountingProcessorForSavings.java` 59–251。 |
| 定时批处理 | P/`jobs/postinterestforsavings/PostInterestForSavingTasklet.java` 72–92、119–152 预读 DTO，P/`service/SavingsAccountReadPlatformServiceImpl.java` 244–263、350–358 按结息日过滤内连接。P/`domain/SavingsAccountAssembler.java` 390–414 删到首个有效结息行并用其运行余额。S/`service/SavingsAccountInterestPostingServiceImpl.java` 59–183、231–356、462–472 计算 DTO，C/`data/SavingsAccountSummaryData.java` 164–199 用当前累计量加窗口中的三类金额。P/`service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java` 681–735 只在全量路径给新交易分配会计科目。S/`service/SavingsSchedularInterestPoster.java` 68–104、116–161、178–295 执行 JDBC 版本更新、批次保存和写分录。会计科目非空约束见 `src/fineract-provider/src/main/resources/db/changelog/tenant/parts/0001_initial_schema.xml` 112–118。 |

## 状态、初态与事件

- 账户状态包括持久摘要、版本、有效及撤销交易行、行级运行余额、透支分量、逐行会计事件、提款次数和减免状态。ID 与业务日期分离，日期相同再按创建顺序与 ID，金额相同的交易位于不同的行。存量账户的历史以全量路径从零依序执行先前存款、提款、结息、税及费用形成。另保留空账户、尚未结息的既有资金、有期初日交易、期初日前有资金但该日无交易、结息后静默及纯透支账户。带结息日却没有窗口行的种子取自 JDBC 同批次其他账户有新入账时写入的结息日回退值。
- 一个场景固定产品及宽限配置、日期和金额界限，一个或两个参与者可发起相应请求。日期为非闰年 1 月 29 日起的连续日，月结在第 4、32、63 日。计息使用按日余额、月复利、365 天、固定对称或零利率，金额以分表示，计息复利的内部进位以千分之一分近似。自动发布只处理到业务日期的结息期间。税率固定为正利息的 20%。
- `Begin` 记录请求，DTO 和减免路径分别捕获预读 DTO、收费关联读取的版本。普通有限实体请求先获账户锁；减免则从费用对象进入再锁历史。在有限场景中这两类锁合并为互斥装载区间。`Load` 从事务可见状态读历史和计算期初。随后 `Finish` 执行参数校验、领域操作、计算/入账、余额校验并保存；发生拒绝或版本条件失败则候选变更不提交。最终状态自环。两个参与者可以在请求、预读、锁定/装载和提交之间交错，可检验两笔都获准、第二笔因资金不足被拒绝，以及批处理旧快照被跳过。
- 程序路径使用实际窗口、实体/DTO 摘要公式和会计候选行。判定以同一输入的全量实体路径、从全部有效行独立折叠的运行余额和摘要、以及由行的生命周期得出的会计期望为依据。并发检查在两个提交已完成后以持久交易及成功操作的独立请求记录为依据。

## 性质与边界

`checks.json` 的每项检查可单独运行。`unreached` 条件按历史和已执行操作定义，拒绝也可触发结果等价检查。

- 空账户和无结息日存量账户分别检查余额与利息。已有截点分开检查摘要、可用余额、运行余额、截点包含性、静默利息和宽限期间重新结息。检查有实际交易但无资金交易的窗口，以及结息日回退生成的空窗口。
- 普通手续费、免费额度耗尽、减免、税、透支利息、提款冲正及手续费冲正分别检查累计、行及适用分录。减免不移动现金，比较当次减免及其费用状态。会计检查以适用现金会计动作及反转的一次性为粒度，多科目拆分以单个交易事件归组。
- 并发对常规实体锁和 JDBC 版本保护建模。JPA 普通请求采用账户锁获得后可见的最新账户读取；减免读过账户时允许版本冲突，未验证特定数据库锁升级行为。批处理的 JDBC 写依赖版本，计算使用此前读入的 DTO，即使 JDBC 写事务随后选择不同隔离级别也不会刷新 DTO。未模拟数据库脏读、范围锁、死锁重试或放宽事务边界后的提交。
- 模型只选择普通非强制提款、固定冻结/最低余额及透支约束、产品的一组现金会计和税组件。没有穷举 transfer 关系、附加冻结/释放流、开户日异常、手工结息与复利选项、批次分页、银行节假日、日终期间开关、全部 GL 科目组合或一般数据库错误。透支样本选择不会触发重算时的旧交易替换，因此不覆盖这条路径对旧引用的处理。TLC 结果只适用于所列输入边界。


TLC 使用随包的包装器运行 `tlc Model`，版本为 2026.12.06.053005。基础配置检查类型与正常终点，逐项验证时向临时配置追加业务不变式或场景不可达断言。基础搜索包含 29 个初态，共生成 553 个状态，345 个互异状态，完整图深度为 8。
31 项业务检查的前提均有可达见证。逐项运行得到 16 项通过、15 项有反例。通过表示所列有界状态内未发现违反，反例以固定源码抽象下的执行路径为证。
