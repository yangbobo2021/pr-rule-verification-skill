# FINERACT-3008 修复前后模型对照

用冻结输入比较 `76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795` 与 `3a7b5da672df019ed35de2fd079972488ea67d2e`。修复前，外部 ID 101 定位到待审批贷款 1，单行表的一条关联记录触发限制性外键，贷款删除回滚。修复后，同一请求仍到达业务断言所在的报告状态，贷款删除提交，登记表按关联 ID 查询不再返回目标行。本对照检验有限模型对该生产改动的敏感性。

## 源码与模型

| 版本 | 源码行为及模型对应 |
| --- | --- |
| 修复前 `76ce3b2` | `src/` 的 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–163` 在事务中加载申请、检查待审批状态、清理备注及预测模型，然后直接删除贷款。`DatatableWriteServiceImpl.java:225–244,260–284` 在两种数据库上为单行、多行表生成外键约束，创建时未指定删除级联。冻结模型 `CleanInternal` 暂存备注与预测清理，随后 `DeleteAtDatabase` 依据暂存中的关联行与外键提交或回滚。 |
| 修复后 `3a7b5da` | `control/` 的 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:156–168` 在相同事务和状态检查之后，新增 `deleteDatatableEntriesOfEntity(WC_LOAN, loan.getId())`，随后仍调用贷款仓库删除。`DatatableWriteServiceImpl.java:602–612` 按 `x_registered_table.application_table_name` 选择登记表，再按参数化 `wc_loan_id` 删除目标贷款的行。沿用的 `src/` 中 `EntityTables.java:52` 和 `DatatableUtil.java:74–76` 对应实体名与列名。 |
| 修复版模型 | [Model.tla](model/Model.tla#L201) 的 `CleanInternal` 在原事务暂存阶段增加一项对 `draft.rows` 的更新，保留所有者不是 `resolved` 的行，以及不属于 `draft.definitions` 的行。冻结模型中的登记表均属于营运资金贷款实体。`DeleteAtDatabase` 仍根据暂存数据检查约束、计算删除结果并提交或回滚，回读步骤仍从已提交数据计算观察。 |

新增接口声明和注入见修复版 `DatatableWriteService.java:58–63` 与 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:65–81`。模型没有服务装配、数据表必填配置或单独的行删除命令。新增清理覆盖全部已登记表，与必填配置无关，对应接口注释及实现中的查询。旧表行删除入口的必填检查见原版 `DatatableWriteServiceImpl.java:1313–1320`。固定表名使标识校验和引用转义没有额外状态。修复版 `DatatableWriteServiceImpl.java:612–616` 在每张实际删除到行的表上发送一项事件，模型没有事件流或订阅者，因此本次只表示持久数据的变化。

仅修改 `CleanInternal` 的实现表达式。以冻结文件直接复制 `Model.cfg` 和 `checks.json`，保持初态、输入、原始类型检查、业务断言、探针以及原回读定义。冻结版 `Model.tla` 的 SHA-256 为 `d96873bd9ce81abb74bbe3f595465be5fb17641bebd9a8d0594f59ca4e324094`，与 `evidence/results.json` 记录一致。修复版为 `de69cb7c3b1aff115a4f9898fdbe01f31b5921f2a1518027923209f90d338785`。

## TLC 结果

用包内 `./tlc` 2026.12.06.053005（`ee917f6`），固定单 worker、seed 0、fp 0，在包内独立临时目录为每个版本逐项运行，共 50 次。每项沿用 `TypeOK`，业务断言和探针分别追加至临时配置。通过表示穷尽搜索，违反表示相应不变式得到反例。

| 原断言 | 修复前 | 修复后 | 原 `Unreached` 探针 |
| --- | --- | --- | --- |
| `ModifyKeepsData` | 通过 | 通过 | 两版均违反，触发可达 |
| `DeleteSingle` | 违反 | 通过 | 两版均违反，触发可达 |
| `DeleteMany` | 违反 | 通过 | 两版均违反，触发可达 |
| `DeleteBoth` | 违反 | 通过 | 两版均违反，触发可达 |
| `DeleteClearsRegisteredRows` | 违反 | 通过 | 两版均违反，触发可达 |
| `DeleteCascade` | 通过 | 通过 | 两版均违反，触发可达 |
| `DeleteIsolation` | 通过 | 通过 | 两版均违反，触发可达 |
| `ModifyRejected` | 通过 | 通过 | 两版均违反，触发可达 |
| `DeleteRejected` | 通过 | 通过 | 两版均违反，触发可达 |

`TypeOK` 两版通过。修复前生成 33,392 个状态，21,390 个去重状态。修复后生成 32,928 个状态，21,056 个去重状态。两版队列均清空，搜索深度均为 17。原模型清单外的两个对照也单独检查。两版 `DeleteWithoutRows` 均通过，对应探针均可达。`NativeRollback` 在修复前通过，修复后在第 7 状态违反。其前件根据请求前的限制性外键与关联行判断，故两版都可达。修复前的回滚预期在新增清理后不再成立，这项对照保留原定义。

按 `assessment.json` 关联的历史反例，在 [Trigger.tla](focus/Trigger.tla) 中另以同一 `TriggerAbsent` 检查两版。它只判断请求结束的报告状态、外部 ID 101 的删除请求、请求前贷款与外部 ID 的对应关系、待审批状态、只有受限制性外键约束的单行表含目标行。两版均在第 7 状态违反探针，修复前为 `fkRejected` 且提交数据与请求前相同，修复后为 `ok` 且目标贷款及目标行均消失。在模型外层另检验 `TriggerAbsent \/ DeleteSingle`，修复前同样在第 7 状态违反，修复后穷尽通过。

`DeleteMany` 和 `DeleteBoth` 对应相同 FK 阻断在多行、多表的形状。`DeleteClearsRegisteredRows` 描述无 FK 兼容表中的物理孤儿，验证了同一清理改动的覆盖范围，该部署情形在历史评估中仍标为未确认。

## 适用边界

模型从两笔申请及已登记、兼容的表结构开始，串行执行至多两项请求，并预设权限与其余办理条件满足。单次暂存更新概括逐表 SQL，未模拟并发、任意自定义 DDL、故障、订阅者或贷款外的独立删除阻断。本次运行只观察模型的 `fkRejected`、事务提交与回读，真实数据库事务及历史 HTTP 403 映射均未运行验证。
