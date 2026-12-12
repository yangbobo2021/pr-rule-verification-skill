# PR-5776-R06 修复后模型对照

在同一历史布置下，修复前模型按内部 ID 删除待审批申请时返回 `fk`。修复后模型先清理该申请在已登记数据表中的行，再提交贷款删除。两个版本都能到达该业务场景。对外部 ID 入口和兼容无外键表的关联行检查也观察到由反例转为通过。 [历史评估](../../../v0/E3-01/ASSESS.md) · [历史轨迹](../../../v0/E3-01/evidence/DeleteById/trace.json)

## 源码和模型对应

| 版本 | 对应的生产行为 |
| --- | --- |
| 修复前 `76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795` | 删除事务先检查是否待审批，再删备注及投影，随后调用贷款仓储删除。常规单行和多行建表均声明默认限制的外键。模型在父行删除时检查暂存区中的关联行。匹配限制外键时返回 `fk`，已提交数据保持原状。 [旧事务 153–171 行](https://github.com/apache/fineract/blob/76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795/fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java#L153-L171) · [旧建表逻辑 260–275 行](https://github.com/apache/fineract/blob/76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteServiceImpl.java#L260-L275) · [冻结模型 149–161 行](../../../v0/E3-01/model/Model.tla#L149-L161) |
| 修复后 `3a7b5da672df019ed35de2fd079972488ea67d2e` | 删除投影以后、删除贷款以前，调用 `deleteDatatableEntriesOfEntity(WC_LOAN, loan.getId())`。实现按 `m_wc_loan` 枚举已登记的数据表，获取 `wc_loan_id` 列名并按该列删除目标贷款的数据行，涵盖单行、多行及同时有行的多张表。 [变更差异](https://github.com/apache/fineract/commit/3a7b5da672df019ed35de2fd079972488ea67d2e) · [删除事务 156–168 行](https://github.com/apache/fineract/blob/3a7b5da672df019ed35de2fd079972488ea67d2e/fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java#L156-L168) · [清理实现 602–617 行](https://github.com/apache/fineract/blob/3a7b5da672df019ed35de2fd079972488ea67d2e/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteServiceImpl.java#L602-L617) · [外键取值 74–76 行](https://github.com/apache/fineract/blob/76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableUtil.java#L74-L76) · [实体定义 52 行](https://github.com/apache/fineract/blob/76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795/fineract-core/src/main/java/org/apache/fineract/infrastructure/dataqueries/data/EntityTables.java#L52) |

模型把投影清理与按登记表、内部贷款 ID 筛选行合并在同一个暂存步骤。后续父行删除仍依据暂存行检查外键，正常走原有提交或回滚分支。冻结的初态、状态域、请求、分支及所有断言和探针照原样使用，配置与检查清单逐字节相同。 [修复模型 153–163 行](model/Model.tla#L153-L163) · [冻结证据清单](../../../v0/E3-01/evidence/results.json)

## TLC 复核

使用包内 `./tlc`（TLC2 2026.12.06.053005，`ee917f6`，1 worker、seed 0、fingerprint 0），在包内临时运行目录分别复制两个版本的模型和配置。逐次在临时配置追加一条 `INVARIANT <算子名>`，保留原 `TypeOK`。运行历史探针时复制原探针（现存于 `Earlier.tla`），并使用同一初态和下一步定义。两版本的 `TypeOK` 均在 32 个不同初态上开始并完成搜索，深度均为 10，队列均清空。修复前生成 78,406 个状态，其中 15,064 个不同；修复后生成 77,952 个状态，其中 14,624 个不同。

| 冻结检查 | 修复前 | 修复后 | 原触发探针 |
| --- | --- | --- | --- |
| `DeleteById`、`DeleteByExternal` | 六状态反例，限制外键使删除回滚 | 通过 | 两版均命中 |
| `DeleteRows` | 六状态反例，兼容无外键多行表的两个物理行残留 | 通过 | 两版均命中 |
| `ModifyById`、`ModifyByExternal`、`DeleteIsolation`、`ModifyStatusGuard`、`DeleteStatusGuard` | 通过 | 通过 | 两版均命中 |

历史探针 `TriggerAbsent` 只取请求、进入事务时的快照和到达父行删除阶段的事实。它要求按内部 ID 删除待审批申请，且进入时目标恰有一条标准单行表记录。两版都在第 5 个状态使它为假。另导出两个 `DeleteByIdUnreached` 轨迹，核实初态和请求相同。修复前第 5 个状态的暂存区仍含目标行，第 6 个状态返回 `fk`，原申请、备注和数据行都在。修复后第 5 个状态的暂存区仅含对照贷款的两行，第 6 个状态返回 `ok`，申请、备注和目标数据行已删除。原包没有独立的只读观察器。 [历史触发探针](focus/Earlier.tla#L6-L15)

补充诊断 `ModifyRollback` 在两版通过，原探针均命中。`FkRollback` 在修复前通过且有触发实例，修复后其探针 `FkRollbackUnreached` 通过，表明模型中的该外键失败分支已不可达，修复后的回滚断言因前件未触发而成立。

## 同一场景的完成状态

`Earlier.tla` 保存原探针，只把模块名改为 `Earlier`。第 5 个状态的阶段为 `deleteLoan`，而 `DeleteById` 的前件要求阶段为 `done`。因此两个版本使用原探针时，`TriggerAbsent \/ DeleteById` 都通过。

新的 `Trigger.tla` 在第 6 个状态检查相同请求和进入事务时的布置。它以 `DeleteTrigger("id")` 限定完成时点、原内部 ID、待审批状态和有效请求，继续限定解析到贷款 1，且该贷款进入事务时恰有一条标准限制外键单行表记录。谓词仅使用请求、阶段、解析 ID 和进入事务时的快照。两版的完成触发轨迹从相同初态发出相同请求。 [完成状态探针](focus/Trigger.tla#L5-L9) · [冻结断言](../../../v0/E3-01/model/Model.tla#L176-L185)

包内 `./tlc` 分别运行每种探针和组合。每次保留 `TypeOK`，在临时模块中将析取式命名为 `FocusedDeleteById`，并在临时配置中逐项追加相应不变式。

| 探针入口 | TLC 检查 | 修复前 | 修复后 |
| --- | --- | --- | --- |
| `Earlier.tla` | `TriggerAbsent` | 第 5 个状态为假 | 第 5 个状态为假 |
| `Earlier.tla` | `TriggerAbsent \/ DeleteById` | 穷尽搜索通过 | 穷尽搜索通过 |
| `Trigger.tla` | `TriggerAbsent` | 第 6 个状态为假 | 第 6 个状态为假 |
| `Trigger.tla` | `TriggerAbsent \/ DeleteById` | 第 6 个状态反例，返回 `fk` | 穷尽搜索通过，触发轨迹返回 `ok` |

## 检查边界

模型用一次暂存转换表示每张已登记表的行清理。它没有登记查询、表名校验和转义、逐表执行、JDBC 异常、业务事件和监听器状态，也没有对必填表单独建模。接口及构造注入、删除后按受影响表发布事件只做源码核对。结论限于原有两张表、两笔贷款及最多两次串行请求的有界搜索。保留既有授权和审批放行、兼容表及无其他约束阻断的假设。并发、重试、租户触发器、其他约束、真实数据库事务和 HTTP 状态未执行验证。 [新接口 58–63 行](https://github.com/apache/fineract/blob/3a7b5da672df019ed35de2fd079972488ea67d2e/fineract-core/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteService.java#L58-L63) · [注入 65–81 行](https://github.com/apache/fineract/blob/3a7b5da672df019ed35de2fd079972488ea67d2e/fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java#L65-L81) · [事件 609–616 行](https://github.com/apache/fineract/blob/3a7b5da672df019ed35de2fd079972488ea67d2e/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteServiceImpl.java#L609-L616) · [冻结边界](../../../v0/E3-01/model/MODEL.md)
