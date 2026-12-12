# PR-5776-R06 独立源码复核

**结论：范围有条件成立（qualified）。** 固定修订 `76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795` 的源码支持三个内置表删除失败反例。无外键的既有兼容表在成功登记、无其他阻断依赖时会留下物理孤儿。串行、已获执行资格且读者有相应权限时，源码支持原地修改保留数据、基于状态拒绝以及通常的删除隔离行为。外部 DDL 和并发环境另有边界。

## 可达性和提交路径

- 内置表由 `DatatableWriteServiceImpl.createDatatable:225–244,260–295` 建立单行或多行主键及非级联外键，`EntityTables.java:52` 将该实体映射到 `m_wc_loan(id)`、关联列为 `wc_loan_id`。`WorkingCapitalLoanAssemblerImpl.assembleFrom:106–129` 写入外部 ID、客户端和待审批状态，`WorkingCapitalLoanApplicationWritePlatformServiceImpl.submitApplication:81–98` 先落申请，`saveDatatablesIfProvided:195–201` 按数值 ID 写行并检查产品要求。`EntityDatatableChecksWritePlatformServiceImpl.saveDatatables:200–234` 遍历数组支持多次插入，`DatatableWriteServiceImpl.createNewDatatableEntry:1097–1117,1150–1169` 写入所属贷款 ID，且多行表从插入取独立行 ID。因此在权限、产品及其他校验满足时，两贷款共享表定义且具有相同字段值、不同关联和行身份的初态可达。外部表初态另需预建兼容列及主键。
- 两类写入口在 `WorkingCapitalLoanApiResource.java:148–160,200–235` 汇入 `modifyLoanApplication/deleteLoanApplication:300–320`。外部 ID 由 `WorkingCapitalLoanApplicationReadPlatformServiceImpl.getResolvedLoanId:320–323` 查当前贷款并取数值主键。`CommandWrapperBuilder.java:798–811` 填实体 ID，`WorkingCapitalLoanApplicationModificationCommandHandler.processCommand:37–42` 用 loanId，`WorkingCapitalLoanApplicationDeletionCommandHandler.processCommand:37–42` 用 entityId。服务均按主键重新加载原贷款（`WorkingCapitalLoanApplicationWritePlatformServiceImpl.retrieveLoanBy:174–175`）。
- `CommandSourceService.processCommandAndSaveResult:116–141` 在事务内调用处理器并处理执行资格，`SynchronousCommandProcessingService.executeCommandInTransaction:154–175` 在事务调用返回后取结果。删除服务自身也有事务（`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–163`），因此即使已构造服务返回值，数据库父表删除在 flush 或提交时报错仍使贷款、备注等业务写入回滚。模型的 `fkRejected` 表示该数据库结果，源码不足以推出固定 HTTP 错误码。

## 各项检查

| 检查 | 复核结论及依据 |
| --- | --- |
| `ModifyKeepsData` | 有条件支持通过。`WorkingCapitalLoanApplicationWritePlatformServiceImpl.modifyApplication:118–149` 先校验、在同一实体组装、执行组装后校验、保存并可追加备注。`WorkingCapitalLoanAssemblerImpl.updateFrom:310–351,535–542` 更新客户端、账号、外部 ID 等原实体字段。`DatatableReadServiceImpl.retrieveDataTableGenericResultSet:255–261` 先检查主资源，`DatatableUtil.retrieveDataTableGenericResultSet:329–351` 再用原贷款数值 ID 及可选多行行 ID 查询。因此持久行可保留并由仍有权限的读者取回。更换到另一办公室的客户端后，旧办公室读者可能失去可见性，见 `DatatableUtil.dataScopedSQL:151–156,213–217` 和 `getClientOfficeJoinCondition:227–237`。模型只以全范围读者断言通过（`Model.tla:92–98,273–297`）。 |
| `DeleteSingle` | 反例受源码支持。轨迹末步一条单行表目标记录，FK 实际由 `DatatableWriteServiceImpl.createDatatable:270–274` 生成。服务只清理备注、预测并删申请（`WorkingCapitalLoanApplicationWritePlatformServiceImpl.deleteApplication:153–171`）。FK 拒绝删除，目标申请和原行仍在。 |
| `DeleteMany` | 反例受源码支持。首条轨迹以两个不同的多行 ID 承载相同自定义值，`DatatableWriteServiceImpl.createDatatable:234–244,260–269` 创建独立 ID 与关联 FK。删除路径同上，任一目标行足以阻断父表删除。 |
| `DeleteBoth` | 反例受源码支持。首条轨迹为一条单行记录及两条多行记录，两表的 FK 各自阻断父表删除（`DatatableWriteServiceImpl.createDatatable:260–274`）。同一事务回滚后目标和两表原行均保留。 |
| `DeleteClearsRegisteredRows` | 在预建兼容普通无 FK 表时，反例受源码支持。`DatatablesApiResource.registerDatatable:193–212` 可登记既有表，`DatatableWriteServiceImpl.registerDataTable:602–625` 和 `validateDataTableExists:1361–1368` 校验存在、登记元数据及权限，保留物理约束。删除服务无自定义行清理。首条轨迹父表提交、按贷款回读失败、物理行仍在。按贷款回读先查主资源（`DatatableReadServiceImpl.java:255–261`、`DatatableUtil.checkMainResourceExistsWithinScope:119–127`），授权后的定义级查询直接按列过滤数据表，能观察孤儿（`DatatablesApiResource.queryValues:241–255`、`DatatableReadServiceImpl.queryDataTable:129–149`）。 |
| `DeleteCascade` | 有条件支持通过。预建并登记的所有含目标行的表均以 `wc_loan_id` 对贷款 ID 作普通数据库级联、其他依赖不阻断且无额外副作用时，父表删除才带走相关行。登记保留 DDL（`DatatableWriteServiceImpl.java:602–625`），业务删除仅调用父表删除（`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–163`）。TLC 路径的 cascade 来自初态选择。 |
| `DeleteIsolation` | 有条件支持通过。父表删除以实体主键限定，普通级联只处理同一贷款键，限制性 FK 让事务回滚，登记定义与其他申请的行可继续查询。`WorkingCapitalLoanApplicationWritePlatformServiceImpl.deleteApplication:155–163` 无全表操作，`DatatableReadServiceImpl.retrieveDatatable:103–124` 单独读登记及表头，`DatatableUtil.java:329–351` 按其他申请主键读行。自定义外部触发器、跨表级联链及并发变更在模型外。 |
| `ModifyRejected` | 支持通过。`WorkingCapitalLoanApplicationDataValidator.validateForUpdate:358–366` 在组装前拒绝非待审批申请，`WorkingCapitalLoan.java:281–287` 按待审批布尔条件区分所有状态。轨迹的已批准历史可经 `WorkingCapitalLoanWritePlatformServiceImpl.approveApplication:144–201` 和 `WorkingCapitalLoanLifecycleStateMachine.getNextStatus:100–110` 达到，之后修改守卫退出，原贷款和关联行不变。 |
| `DeleteRejected` | 支持通过。相同的实体状态判断在 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.deleteApplication:153–163` 的备注、预测和贷款删除前。轨迹中获批申请及原数据保持。拒绝、激活等状态虽未逐个建模，也进入同一个非待审批分支。 |

## 证据和遗漏

- 输入的三个 SHA-256 与 `evidence/results.json` 相符。`evidence/TypeOK/tlc.log` 完成 33,392 个生成状态、21,390 个不同状态的有界搜索，队列为 0。九个正式检查都有各自配置、TLC 日志及 `Unreached` 首条轨迹。模型于请求开始保留 `before`（`Model.tla:141–153`），以命令、前态、数据形状或预设 FK 触发（253–263、299–345），不依赖成功才触发；行按表、关联键及行 ID 从前态比较。模型回读由同一盘面推导，定义结构固定，事务回滚和级联效果也直接编码（75–98、209–218）；各通过证明这些抽象下的结果。
- 包内九条首条触发探针都走外部 ID。修改探针是单行形状下更改账号；隔离探针是限制性 FK 回滚，成功级联另由 `DeleteCascadeUnreached` 探针展示。三种删除形状、无 FK 及两种状态拒绝与声称触发相符。数值路由、改外部 ID 后用新旧 ID、跨办公室读范围以及撤销批准由模型动作表达，但包内没有独立触发证据。`MODEL.md:56` 提到的 `DeleteWithoutRows`、`NativeRollback` 未见对应运行配置和日志，不能从 TypeOK 核实其穷尽通过。四个失败轨迹均是深度 7 停止的首条见证。
- `Model.tla:14–18,29,174–218` 固定两表、两个顺序请求及四种 FK 组合，更新只采样少数参数，保留目标 ID 和行身份。待审批删除的预测清理没有非空代表，批准创建预测、撤销批准删除预测后才可删（`WorkingCapitalLoanWritePlatformServiceImpl.java:197–201,225–259`）。无其他阻断依赖是成功前提，如已绑定贷款发起方的申请可由 `0005_wc_loan_originator_mapping.xml:94–98` 独立阻断。非 FK 注册反例以其特定物理表为前提；注册也未排除可空的多行外键配 `ON DELETE SET NULL`，这种情况下原行可失去关联但按行 ID 仍存在，模型的 `owner : Loans` 和按旧外键清空谓词未覆盖。
- 串行结论不外推到并发：外部 ID 在命令调用之前解析（`WorkingCapitalLoanApiResource.java:300–320`），事务内按数值主键加载，无共同锁或重新匹配原外部 ID（`WorkingCapitalLoanRepository.findByIdWithFullDetails:46–56`）。贷款有 `@Version`（`WorkingCapitalLoan.java:56–63`），模型未分析与状态变化、外部 ID 重用或数据表新增的交错、隔离级别及提交冲突。修改也只用空输入和重复账号代表失败，省略组装后日期、计算、保存及审批回滚分支（`WorkingCapitalLoanApplicationDataValidator.validateForModify:380–389`、`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:126–149`）。本复核依据固定源码及保存的 TLC 证据。
