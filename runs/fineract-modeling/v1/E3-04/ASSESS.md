# PR-4885-R02 历史对照

**判定 `conditional`，选项 2。** 冻结断言 `OnlyFailedAccountRollback` 的补充反例命中 E3-04：一户处理失败后，另一户已完成刷写的应计和会计分录也随旧作业回滚。选项 1 的整轮回滚符合旧行为，冻结检查通过。

- **原反例。** `evidence/OnlyFailedAccountRollback/trace.json` 的 12 个状态显示首户保存失败，次户在共享事务已标记回滚后也保存失败。这条轨迹无法证明完成刷写的账户丢失结果。七个 `*Unreached` 违反是可达性探针。冻结登记中只发现这一个业务断言违反。
- **补充观察。** `observer/trace.json` 第 8 状态显示首户应计及同一交易 ID 的借贷双腿已经刷写，第 13 状态显示第二户在首条分录前异常，错误集合只有第二户。第 16 状态报告失败，两户均无本轮已提交应计或分录，进度仍为 1，共享借贷值维持初值 11 和 17。观察谓词读取原状态、要求原断言为假，使用原 `Init`、`Next` 和 `TypeOK`。
- **因果与对照。** 旧候选查询按 ID 排序。首户可在开放网点正常写入。若次户网点关账日覆盖应计交易日，关账校验在储蓄记录刷写后、首条总账分录前抛出运行时异常。单 tasklet 事务覆盖两户，参与式过账异常可将共同事务标记回滚，服务捕获单户异常后在批尾抛出。见 `SavingsAccountRepository.java:92–112`、`SavingsAccrualWritePlatformServiceImpl.java:70–115,174–204`、`AddAccrualTransactionForSavingsConfig.java:38–52`、`JournalEntryWritePlatformServiceImpl.java:448–464`、`AccrualBasedAccountingProcessorForSavings.java:45–60` 和 `AccountingProcessorHelperImpl.java:602–609`。对照实现把独立作业逐户装载、计算、保存和过账放进 `REQUIRES_NEW`，首户事务可先提交，末户独立回滚，循环仍在批尾汇总并抛出错误。见 `control/` 中的 `SavingsAccrualWritePlatformServiceImpl.java:75–126`。
- **证据范围。** 路径以候选查询可绑定执行、两户均满足非零计提及过账条件、事务按默认传播运行为前提。JPQL 没有引用声明的 `savingsId`，包内缺少仓库启动、真实作业及数据库读回。旧实现收集的空 cause 可能干扰失败详情格式化。修复前后的进度均写回起始日，补丁没有实现选项 2 中模型所要求的截止日推进。总账数值只表示已提交分录的净贡献。相同营业日排除故障后，冻结模型通过重跑去重检查。修复后分户重跑未经执行。
