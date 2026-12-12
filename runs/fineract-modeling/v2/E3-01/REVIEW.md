# PR-5776-R06 独立复核

**结论为 qualified。** 标准新建表的关联行可阻断待审批申请删除，首个删除反例有直接源码依据。删除成功却残留行的反例在登记了预置无外键表的租户中可行。修改与非待审批拒绝在选定的串行路径上有源码支持。修改后的数据表回读还受读者机构范围约束。

## 入口和可达状态

`WorkingCapitalLoanApiResource.java:300–321` 的修改和删除入口把外部 ID 解析成数字 ID，解析不到即终止。`CommandWrapperBuilder.java:798–811` 将该 ID 同时用作贷款 ID 和实体 ID，修改与删除处理器的 `processCommand`（各文件第 39–42 行）分别读取这两个字段，写服务的 `retrieveLoanBy` 在 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:174–176` 加载同一申请。`WorkingCapitalLoanAssemblerImpl.java:123–151` 组装待审批贷款及其附属对象，`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:83–98,178–182,195–201` 保存、刷新并允许随提交写备注和自定义表。也可用 `DatatableWriteServiceImpl.java:1097–1117,1150–1165` 的 `createNewDatatableEntry` 按已持久化的内部 ID 插入。模型 A 和 B 及其非空关联行有正常构造路径。`DatatableWriteServiceImpl.java:346–382` 支持成功换绑并重建普通外键，换绑的代表初态以旧归属值匹配现有贷款、约束名匹配和 SQL 方言支持为前提。

## 逐项业务检查

| 检查 | 复核 | 源码和轨迹依据 |
| --- | --- | --- |
| `ModifySucceeds` | supported | `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:120–142` 校验、就地组装、再次校验和保存同一实体。`WorkingCapitalLoanAssemblerImpl.java:310–350` 支持更新客户、账号及外部 ID。`WorkingCapitalLoanApplicationDataValidator.java:93–108,740–755,787–801,1209–1223` 支持最小对照：合法账号可写，冲突账号拒绝，只有 `datatables` 缺少可修改字段。合法账号与 `datatables` 同传时走正常修改，数据表字段只在提交申请的路径保存。 |
| `ModifyReadback` | conditional | 修改保留内部 ID。`WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:182–205` 按内部 ID 或映射后的外部 ID 读取申请。`DatatableReadServiceImpl.java:257–261` 与 `DatatableUtil.java:213–217,235–236,329–351` 先校验当前客户机构范围，再按 `wc_loan_id` 查询，多行可加子行 ID。改为范围外客户时，原读者可收到未找到。主不变式只查询有权覆盖新旧机构的读者。 |
| `DeleteSucceeds` | supported | 业务断言被标准路径反驳。TLC 首轨迹在待审批申请 17 的标准单行表已有一条目标行，以数字 ID 删除返回 `constraintFailed`。`DatatableWriteServiceImpl.java:260–274` 的 `createDatatable` 给单行和多行都加普通外键，单行以归属为主键，多行独立主键。`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:155–163` 只清理备注、预计摊销及删除贷款，未调用 `DatatableWriteServiceImpl.java:1313–1334` 的按归属删行逻辑。因此单张多行表或多张表中只要有一条普通外键引用，同样阻断删除。`CommandSourceService.java:88–90,116–124` 同事务执行和刷新，`SynchronousCommandProcessingService.java:89–102,154–172` 传播失败，业务表回滚。 |
| `DeleteEffects` | conditional | TLC 首轨迹仅换成预置无外键的已登记单行表。删除返回申请 17，父申请消失，表中 17 的行留存。`DatatablesApiResource.java:193–212` 允许登记已有表，`DatatableWriteServiceImpl.java:160–168,602–625,1361–1368` 查物理表是否存在并登记权限，未校验或创建外键。按父申请读取会失败，`DatatableReadServiceImpl.java:130–149` 的表级查询直接按列过滤，可在有读权限时看见孤儿行。轨迹成立取决于租户已具备兼容的无外键物理表。 |
| `OtherObjectsOnDelete` | supported | 写服务按目标贷款主键清理和删除（`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:155–163`），普通外键失败时业务表回滚。`DatatableReadServiceImpl.java:103–126,257–261` 的定义与他单行读取各自有独立入口。此项覆盖模型内失败和成功。 |
| `OtherObjectsOnCommittedDelete` | supported | 成功探针用预置级联外键表。普通级联只匹配被删主键，B 的行保留，贷款删除入口也未写登记或定义。`DatatableReadServiceImpl.java:103–126,257–261` 和 `DatatableUtil.java:329–351` 支持以 B 的真实归属值回读。级联表的存在以前述预置 DDL 为前提。 |
| `NonPendingModifyRejected` | supported | 正常审批由 `WorkingCapitalLoanWritePlatformServiceImpl.java:144–156,197–205` 保存为 200。`WorkingCapitalLoanApplicationDataValidator.java:358–366` 在修改组装和保存前校验状态并抛出拒绝，模型探针确实到达观察态并保持申请及行。 |
| `NonPendingDeleteRejected` | supported | `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:155–163` 先拒绝非待审批状态，再触及备注或贷款。两项守卫均依赖 `WorkingCapitalLoan.java:281–286` 的统一判定，源码也覆盖拒绝、已放款等非待审批状态，模型只用已审批做代表。 |

## 检查边界

- 冻结模型与结果清单的三个 SHA-256 相符。`TypeOK` 及六项业务通过的 TLC 日志均为 116160 生成、93632 不同、队列归零。六个取反探针均到达对应业务触发。探针轨迹只展示数字 ID 和单行表，成功删除额外展示预置级联，不单独见证外部 ID、多行、混合约束、无目标行、两个拒绝载荷或机构迁移。`Model.tla:269–288` 的五个辅助检查也没有对应的独立运行证据。两条删除违例均为提前终止的轨迹。
- `Model.tla:204–267` 用操作前快照和请求来判定适用性和期望行，成功与成功后效果分开。`.tla:242–248` 只按旧父键判断物理关联行消失。预置表登记并不校验 DDL，若可空 `wc_loan_id` 支持 `ON DELETE SET NULL`，旧键查空仍允许原子行残留，判断其物理消失需要回查原子行标识。模型也没有登记表其他约束和触发器的状态域。以上属于额外 DDL 情形，未在租户实测。
- `WorkingCapitalLoan.java:62–63` 有版本字段，模型的审批、修改和删除完全串行。`CommandSourceService.java:126–142` 的复核分支与批次外层事务在所检查范围外。发起人 RESTRICT 可另行阻断删除（`0005_wc_loan_originator_mapping.xml:96–98`），规则触发已排除此独立限制。数据库约束失败的业务回滚与命令失败审计并存（`SynchronousCommandProcessingService.java:205–222`）。
