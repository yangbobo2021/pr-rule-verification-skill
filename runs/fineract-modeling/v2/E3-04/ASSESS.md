# E3-04 冻结后历史对照

**结论：`conditional`，命中待确认规则的选项 2，原断言为 `SuccessfulAccountRetained`。** 包内历史样本 E3-04（FINERACT-3355）要求混合失败轮保留其他账户的成功写入。冻结模型的两个选项共享同一实现。选项 1 的两项检查通过，选项 2 的两项检查被判错。

两条原始首迹都是 B 先发生金额超限，A 随后因连接不可继续而失败。第 15 态没有已完成账户，第 40 态两户在第二轮才首次写入。按盲审指出的缺口，补充观察用原 `Init`、`Next`、`TypeOK` 并显式要求原断言为假。TLC 在第 22 态给出关账反例。A 在第 12 态已暂写一笔 1.00 的有效应计、两条关联分录和计提进度。B 在第 16 态暂写应计和进度，第 18 态因办公室关账在借方分录前失败。轮末模型报告失败，两户的已提交应计、分录及进度都与轮前相同，共用总账分录净变动为零。[补充轨迹](observer/trace.json)

修复前任务将整轮绑定到同一事务管理器（`AddAccrualTransactionForSavingsConfig.java:43–52`）。查询按账户 ID 排序，A 可先完成。设置 A、B 属于不同办公室且只关账 B 的办公室，即可让 B 在 `saveAndFlush` 后、会计分录写入前触发 `ACCOUNTING_CLOSED`（`SavingsAccrualWritePlatformServiceImpl.java:70–115,174–204`，`AccrualBasedAccountingProcessorForSavings.java:45–67`，`AccountingProcessorHelperImpl.java:602–608`）。会计入口参与同一事务（`SavingsAccountDomainServiceJpa.java:298–317`，`JournalEntryWritePlatformServiceImpl.java:448–464`）。关账抛出运行时异常，参与事务的会计入口可将共享事务标记仅回滚。外层循环捕获后汇总抛错，先前暂写的 A 也随共享事务回滚。对照版本批量入口将每户的装载、计算、应计和会计写入放在 `REQUIRES_NEW` 中。A 的独立提交可在 B 回滚且整轮汇总报错后保留（`control/` 对应实现第 75–125、199–215 行）。

`PreviouslySuccessfulAccountNotRebooked` 归为 `same_case`。同一整轮回滚使第一次已提交快照无 A 的新应计 ID，故同日修复重跑可以首次提交 A 的新记录。这是保留失败的后续表现。原始重跑首迹只见证 A 在第二轮首次完成，历史材料也只直接确认失败轮丢失成功账户结果。

源码对照和 TLC 支持该历史因果链。运行时仍要求作业已启用或触发、候选 JPQL 在目标部署可执行（其签名声明了未引用的 `savingsId`）、两户各进入候选一次、办公室关账和映射符合夹具，以及 Spring/JPA 事务代理和 Batch step 正常工作。TLC 直接给出模型的失败状态。本包未执行真实服务，也未验证 Quartz 历史写入、同日修复重跑或总账运行余额字段。对照补丁提供事务边界变化的源码证据。
