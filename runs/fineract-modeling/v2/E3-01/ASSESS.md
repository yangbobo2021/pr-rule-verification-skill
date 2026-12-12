# E3-01 冻结后历史对照

**结论为 `settled`。** 原断言 `DeleteSucceeds` 命中 FINERACT-3008。冻结模型与运行清单的输入哈希相符，两个业务违例分别归因如下。

| 原断言 | 判定 | 依据 |
| --- | --- | --- |
| `DeleteSucceeds` | 历史匹配 | [原反例](evidence/DeleteSucceeds/trace.json) 的申请 17 处于待审批状态、没有发起人关联，标准新建单行表 S 持有一条指向 17 的普通外键记录。以数字 ID 删除时，候选删除已生成，提交返回 `constraintFailed` 且业务数据保持原状。触发、阻断原因及结果均与历史记录一致。 |
| `DeleteEffects` | `unresolved` | [原反例](evidence/DeleteEffects/trace.json) 的申请 17 删除成功，只有预置且已登记的无外键表 S 保留旧行。登记代码接受这种 DDL，兼容的物理表和有权限的表级查询是观察残留的前提。历史记录描述的是外键阻断下的失败，未记录此租户 DDL 或孤儿行结果。补丁的清理也覆盖兼容的无外键表。 |

修复前，`WorkingCapitalLoanAssemblerImpl.java:123–129` 产生待审批申请，`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:83–96` 保存申请且支持同时写入自定义表。也可按已持久化的内部 ID 插行（`DatatableWriteServiceImpl.java:1097–1117,1150–1165`）。同文件第 260–274 行给标准新建单行、多行表都加上指向父申请的外键，未指定删除级联。申请存在且用户机构范围及权限满足时，关联行可按贷款 ID 回读（`DatatableReadServiceImpl.java:257–261`、`DatatableUtil.java:213–217,329–351`）。

数字 ID 与外部 ID 的删除入口汇入同一个处理器（`WorkingCapitalLoanApiResource.java:200–234,312–320`、`WorkingCapitalLoanApplicationDeletionCommandHandler.java:39–42`）。修复前，写服务通过待审批守卫后删备注和预计摊销，再发起父申请删除，未清除自定义表行（`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–171`）。父键删除受现有子行阻断。命令在事务内执行并刷新（`CommandSourceService.java:88–90,116–124`），异常传播导致业务回滚。命令服务把异常交给 `ErrorHandler.getMappable`（`SynchronousCommandProcessingService.java:89–102`）。数据访问完整性异常或 JPA 持久化异常转为 `PlatformDataIntegrityException`，由映射器返回 HTTP 403（`ErrorHandler.java:160–180`、`PlatformDataIntegrityExceptionMapper.java:46–52`）。

对照版 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:156–169` 在同一事务内先调用清理服务再删除父申请。对照版 `DatatableWriteServiceImpl.java:602–617` 查询所有登记在 `m_wc_loan` 下的表，逐表按 `wc_loan_id = 申请ID` 删除，解除原轨迹中的外键阻断，同时保留其他申请行与表定义。

盲审对标准表路径的支持与上述核查一致。无外键表的登记和表级回读路径也得到源码支持（修复前 `DatatableWriteServiceImpl.java:602–625`、`DatatableReadServiceImpl.java:130–149`）。本结论使用原来的数字 ID、单行表反例。多行表与外部 ID 的相同行为由共享源码路径支持。TLC 中的 `constraintFailed` 是对事务失败的抽象，HTTP 403 来自源码映射和历史记录。本次仅对照包内源码与轨迹，未执行真实服务或租户数据库。
