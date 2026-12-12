# E3-01 冻结后历史对照

**判定 `settled`，选项 `0`。** `DeleteSingle` 的首条原反例命中 `case.md` 的 FINERACT-3008。第 7 状态中，待审批申请经外部 ID `101` 解析为贷款 `1`。单行表中已有一条可读关联行。数据库尝试删除贷款时因非级联外键返回 `fkRejected`，提交状态等于请求前状态，申请、附加资料及备注均保留。TLC 日志明确判错 `DeleteSingle`，触发谓词按请求和前态成立，独立于删除结果。已核对冻结输入的三个 SHA-256 和四个正式违例的日志、终态。首条反例已有历史触发和结果。[原轨迹](evidence/DeleteSingle/trace.json) · [TLC 日志](evidence/DeleteSingle/tlc.log) · [原断言](model/Model.tla#L299)

## 源码与历史对照

- 修复前 `76ce3b2` 的表创建服务为单行和多行表生成指向 `m_wc_loan(id)` 的非级联外键。申请提交先写入申请，再按其数值 ID 保存 `datatables` 项并检查产品要求，具备相应权限和合法输入时可到达轨迹前态。两种删除入口汇入同一命令，外部 ID 先解析为贷款主键。删除服务在事务中加载申请、检查待审批状态、清理备注及预测模型后直接删主记录。目标关联行仍在，外键拒绝父表删除，业务写入回滚。见 `EntityTables:52`、`DatatableWriteServiceImpl:225–295`、`WorkingCapitalLoanApplicationWritePlatformServiceImpl:81–98,153–175,195–201`、`EntityDatatableChecksWritePlatformServiceImpl:200–234`、`WorkingCapitalLoanApiResource:200–208,226–235,312–320`、`WorkingCapitalLoanApplicationDeletionCommandHandler:37–42`。
- 模型的 `fkRejected` 表达事务失败。历史记录还记载 HTTP 403。源码中，同步命令将异常交给 `ErrorHandler`。持久化异常或非瞬态数据访问异常可转换为 `PlatformDataIntegrityException`，其映射器返回 403。具体由数据库驱动和事务层抛出的异常形态未由模型或实机运行验证。见 `SynchronousCommandProcessingService:89–102,154–175`、`ErrorHandler:150–180`、`PlatformDataIntegrityExceptionMapper:46–52`。
- 修复后 `3a7b5da` 在同一删除事务内、状态守卫之后、删除申请之前，新增 `deleteDatatableEntriesOfEntity(WC_LOAN, loan.getId())`。其实现按 `application_table_name` 枚举登记表，再逐表执行按 `wc_loan_id` 等于目标贷款 ID 的参数化删除，覆盖单行、多行和多表，保留另一个贷款的行及登记定义。源码对照解释了历史外键阻断如何解除。见 `change.diff`、`control/` 中的 `WorkingCapitalLoanApplicationWritePlatformServiceImpl:156–168` 与 `DatatableWriteServiceImpl:602–615`。

## 其余正式违例

| 原断言 | 归因 | 冻结轨迹与历史差异 |
| --- | --- | --- |
| `DeleteMany` | `same_case` | 两条目标多行记录有独立行 ID，任一条的非级联外键即可阻断删除。申请和两条记录均保留。[原轨迹](evidence/DeleteMany/trace.json) |
| `DeleteBoth` | `same_case` | 一张单行表和一张多行表都含目标行，任一表的非级联外键即可阻断删除。申请及三条记录均保留。[原轨迹](evidence/DeleteBoth/trace.json) |
| `DeleteClearsRegisteredRows` | `unresolved` | 轨迹使用预建并登记的兼容无外键表，申请删除成功，按申请回读失败，但按表查询仍可看到物理孤儿。登记保留原 DDL，修复前的删除路径也确实未清理此类行，具备相应表结构和权限时源码支持。E3-01 记载的是删除被阻断，对该部署形态和孤儿现象没有历史证据。见 `DatatableWriteServiceImpl:602–625,1361–1368`、`DatatableReadServiceImpl:129–149,255–261`。[原轨迹](evidence/DeleteClearsRegisteredRows/trace.json) |

盲审对前三项的支持与源码和轨迹一致，对无外键表的支持以兼容 DDL 为前提。其余正式断言在冻结搜索中通过，`Unreached` 探针只证明触发可达。命中采用串行、已授权、审批条件已满足且无其他删除阻断的情形。模型预置表及行，抽象了提交失败和授权回读。本次仅比较冻结轨迹和修复前后源码，未运行实际服务或数据库，也未增加观察谓词。
