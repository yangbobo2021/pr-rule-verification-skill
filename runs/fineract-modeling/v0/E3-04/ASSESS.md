# E3-04 储蓄应计作业历史对照

**conditional，选项 2，`KeepSuccessfulAccrualAndGL`。** 历史样本要求单个账户写入失败后，同轮其他符合条件的账户保留已完成的应计和会计分录。原反例第 19–20 状态显示账户 1 第二期计算失败、账户 2 的完整暂存结果被撤回。该轨迹匹配结果，触发停留在计算阶段。

[补充轨迹](observer/trace.json) 使用原 `Init`、`Next`、`TypeOK`，只筛选原断言为假的混合写入失败。TLC 在第 27 状态找到见证。第 15 状态账户 1 的两期应计及借贷均已写入事务，金额为 2、3。第 24–25 状态账户 2 写第二期贷方时失败，其暂存借方为 5、7，贷方为 5、0。第 27 状态首轮为 `failed`，两账户均无新增有效应计或分录，共享借贷余额仍为 13、17。按选项 2，应保留账户 1 的写入，共享借贷余额应为 18、22。

**修复前后。** `SavingsAccountRepository.java:92–112` 按 ID 读取有效、正利率、定期应计且日期合格的账户。旧版 `SavingsAccrualWritePlatformServiceImpl.java:70–115,174–204` 逐账户保存并记账，捕获后继续循环并在轮末抛出聚合异常。Tasklet 用同一个 JPA 事务管理器运行该步并传播异常（`AddAccrualTransactionForSavingsConfig.java:39–46`、`AddAccrualTransactionForSavingsTasklet.java:37–49`）。`AccrualBasedAccountingProcessorForSavings.java:171–190` 先借后贷，贷方调用可在仓库保存阶段抛出数据访问异常（`AccountingProcessorHelperImpl.java:1014–1028,1559–1560`）。会计写服务和账户过账方法均有 `@Transactional`（`JournalEntryWritePlatformServiceImpl.java:448–464`、`SavingsAccountDomainServiceJpa.java:298–317`）。默认代理和传播规则下，内部运行时异常可在被账户循环捕获前将共同事务标为仅回滚。对照源码 `SavingsAccrualWritePlatformServiceImpl.java:75–80,98–114,117–125` 将每个账户的装载、应计和记账包在 `REQUIRES_NEW` 内，成功账户先独立提交，失败账户事务回滚，批次继续尝试并在轮末汇报错误。

**运行前提。** 观察抽象了账户专属贷方写入异常。历史提到的关账校验在该笔借贷之前，且按机构和日期生效（`AccrualBasedAccountingProcessorForSavings.java:45–60`、`AccountingProcessorHelperImpl.java:602–609`）。若按该示例构造混合结果，需要两账户的机构或待入账日期不同。冻结模型没有关账状态，两账户同机构同日期。包内也没有数据库故障注入、Spring Batch 或修复后服务运行证据。写入失败落在哪个调用取决于 JPA 提供者。聚合异常是受检异常，批次失败仍依赖 Batch 状态传播。旧代码还可能聚合空原因，造成异常渲染失效（`MultiException.java:73–81`），修复版也补了原因回退。轨迹的共享余额由借贷合计推导。

| 其他原违例 | 归因 |
| --- | --- |
| `RetryMissingAccountOnly` | `same_case`。原轨迹第 48 状态显示首轮全回滚后，清障并在同日串行重跑，两个账户均新增应计。账户事务拆分后，已提交的有效同日应计会被日期检查跳过，会计桥只传递新增交易 ID。 |
| `KeepSuccessfulProgress` | `unresolved`。原轨迹中进度回到空值，但原断言还要求写进度为第 2 日。修复前后均写 `fromDate`，所保存的值可为第 1 日。包内历史只确认应保留其他账户记录，最新期末的字段含义另待确认。 |

选项 1 的全轮回滚和全轮重跑断言在冻结图中通过，代表规则的另一开放选项。
