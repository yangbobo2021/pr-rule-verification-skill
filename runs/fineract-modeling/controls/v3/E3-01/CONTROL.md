# E3-01 贷款申请删除修复对照

基线为 `76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795`，对照为 `3a7b5da672df019ed35de2fd079972488ea67d2e`。唯一模型改动位于 `Model.tla:199–205` 的 `DeleteLoan`。

## 实现与源码

以下路径以前缀 `src/` 指基线源码，以 `control/` 指修复源码。WC 和 DT 分别指 `fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/` 和 `fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/`。

| 版本 | 源码行为 | 模型事务 |
| --- | --- | --- |
| 基线 | `src/WC/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–163` 加载申请、校验待审批状态、清理备注和投影，随后删除贷款主行。`src/DT/service/DatatableWriteServiceImpl.java:260–275` 为多行和单行表声明指向贷款主键的外键，均无级联删除。 | `model/Model.tla:199–212` 将待提交贷款标为缺失，关联行继续引用它。提交时发现受限引用则保留原提交状态，给出 `foreignKey`。 |
| 修复 | `control/WC/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:156–168` 在相同状态校验后、删除贷款主行前调用清理。事务方法 `control/DT/service/DatatableWriteServiceImpl.java:602–617` 查询该实体的所有已注册表，并按目标贷款键删除行。`src/DT/service/DatatableUtil.java:74–76` 取实体定义的外键列，`src/fineract-core/src/main/java/org/apache/fineract/infrastructure/dataqueries/data/EntityTables.java:52` 将该实体映射为 `m_wc_loan` 并指定 `wc_loan_id`。 | `out/Model.tla:199–205` 从事务快照过滤归属于已解析贷款且表仍登记的行，再将同一笔贷款标为缺失。冻结模型的两张表均为该实体，行的 `owner` 对应 `wc_loan_id`。由原引用检查和事务提交动作计算结果。 |

## TLC 对照

使用包内 `./tlc` 在包内临时目录串行运行。配置沿用 `INIT Init`、`NEXT Next` 与 `INVARIANT TypeOK`。逐项检查时只向临时配置追加相应不变量。`Model.cfg` 和 `checks.json` 逐字节相同，输入域、初始条件、断言和探针沿用冻结模型。

| 检查 | 基线 | 修复 |
| --- | --- | --- |
| `TypeOK` | 通过。83,664 个生成状态，49,104 个不同状态，队列清空。 | 通过。84,672 个生成状态，50,112 个不同状态，队列清空。 |
| `DeleteCommits` | 第 11 个状态违反。通过数字 ID 删除在已注册常规单行表中有关联行的贷款，受限外键使结果成为 `foreignKey`。 | 完整遍历通过。 |
| `UnreachedDelete` | 违反，删除前提可达。 | 违反，删除前提仍可达。 |
| `TriggerAbsent` | 违反，历史触发在观察状态可达。 | 违反，该触发在观察状态仍可达。 |
| `TriggerAbsent \/ DeleteCommits` | 同样在第 11 个状态违反。 | 完整遍历通过。 |
| `DeletedRowsGone` | 第 11 个状态违反。兼容的无外键预建单行表允许父行删除提交，但保留目标行。 | 完整遍历通过。 |
| `UnreachedCommittedDelete` | 违反，成功删除观察点可达。 | 违反，成功删除观察点可达。 |
| `UnreachedBlockedDelete` | 违反，受外键阻断的观察点可达。 | 完整遍历通过，受外键阻断的观察点在既定输入内不可达。 |
| 清单中其余 16 个业务不变量 | 一并完整遍历通过。 | 一并完整遍历通过。 |

`focus/Trigger.tla` 对两个模型使用同一谓词。它在删除操作的观察状态检查请求是否指向待审批目标，并从请求前快照读取已注册、具有限删外键的目标行。基线与修复各自在第 11 个状态触发。前者结果为 `foreignKey`，后者为 `ok`。谓词只用请求和历史快照识别条件，无需读取结果或业务断言。包内无独立观察模块。

## 范围

- 源码还在 `control/WC/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:65–81` 接入服务依赖，在 `control/DT/service/DatatableWriteServiceImpl.java:609–614` 校验并转义表名、转义列名，并在有行删除时按表发送业务事件。冻结模型没有依赖注入、SQL 标识符或事件记录。
- `control/fineract-core/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteService.java:58–63` 声明主实体删除时也清理实体检查要求的表。普通数据表删除路径在 `src/DT/service/DatatableWriteServiceImpl.java:1313–1320` 拒绝删除必需数据。冻结模型没有必需表状态，只能表达按登记范围清理。
- 模型只在已重新注册后处理贷款删除，因此没有覆盖注销中的表仍持有限删引用、并发写入、事务基础设施失败或真实 HTTP 响应。修复使 `DeleteRollbackIntact` 在给定模型中的触发条件消失，不能用其通过结果推断其他失败的回滚。无外键预建表的读回差异是冻结模型原有边界，历史评估没有证实该前提。
- 本次对照确认冻结模型对注册数据行清理这一源码改动敏感。验证仅执行 TLA+ 模型。
