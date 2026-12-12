# FINERACT-3008 修复前后模型对照

修复前源码为 `76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795`（`src/`），修复后为 `3a7b5da672df019ed35de2fd079972488ea67d2e`（`control/`）。历史匹配断言是 `DeleteSucceeds`。原反例在最终观察状态显示，以数字 ID 删除待审批且无发起人关联的申请 17 时，标准新建单行表 S 的普通外键阻止父申请删除，导致事务回滚。

## 源码与模型变更

| 源码位置 | 行为及模型映射 |
| --- | --- |
| [修复前贷款写服务](https://github.com/apache/fineract/blob/76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795/fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java#L153) 153–172 行，[修复前建表](https://github.com/apache/fineract/blob/76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteServiceImpl.java#L260) 260–274 行 | 贷款删除在待审批守卫后删备注和预计摊销，随后发起父申请删除。标准单行和多行表都有未指定删除级联的外键。原模型 `Stage` 保留附表行，`Commit` 检查这些行是否阻止提交。 |
| [修复后贷款写服务](https://github.com/apache/fineract/blob/3a7b5da672df019ed35de2fd079972488ea67d2e/fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java#L156) 156–168 行，[修复后表写服务](https://github.com/apache/fineract/blob/3a7b5da672df019ed35de2fd079972488ea67d2e/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteServiceImpl.java#L602) 602–617 行 | 待审批守卫和已有明细清理之后、父申请删除之前，在同一事务中查询该实体的所有注册表，逐表按内部贷款 ID 删除行。对照模型在 `Stage` 142–143 行从事务暂存视图中移除注册在 `m_wc_loan` 且归属当前贷款的行，保留表定义和其他贷款行。 |
| [实体定义](https://github.com/apache/fineract/blob/76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795/fineract-core/src/main/java/org/apache/fineract/infrastructure/dataqueries/data/EntityTables.java#L52) 52 行，[外键列选择](https://github.com/apache/fineract/blob/76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableUtil.java#L74) 74–76 行 | 贷款数据表的外键列是 `wc_loan_id`。对照模型以现有行的 `owner` 字段比较内部贷款 ID，适用于单行表及带独立子行 ID 的多行表。 |
| [对照模型事务提交](model/Model.tla#L149) 149–163 行 | 将现有外键及发起人约束检查的读取对象改为暂存视图 `draft`，使约束检查看到事务内已删除的行。独立发起人约束仍能拒绝提交，失败时恢复原数据库视图。 |

表清理对所有兼容的注册表起效，涵盖普通外键、级联外键及无外键的表。冻结模型已有的 `DeleteEffects` 反例属于兼容无外键表在提交后残留旧行。其历史归因仍为 `unresolved`，可单独比较模型对同一源码改动的敏感性。

## TLC 对照结果

在包内的临时目录复制相应版本，使用包内 `tlc` 启动单工作线程检查。每次运行配置使用冻结模型的 `INIT Init` 和 `NEXT Next`，单独选择表中谓词作为 `INVARIANT`。历史限定断言在临时模块中写作 `TriggerAbsent \/ DeleteSucceeds`。TLC 退出 0 表示全图通过，退出 12 表示找到反例。两版的类型检查均遍历 116,160 个生成状态、93,632 个不同状态，队列清空，深度为 7。

| 检查 | 修复前 | 修复后 |
| --- | --- | --- |
| `TypeOK` | 全图通过 | 全图通过 |
| `DeleteSucceeds` | 违规 | 全图通过 |
| `DeleteUnreached` | 违规，触发可达 | 违规，触发可达 |
| `TriggerAbsent` | 违规，历史触发可达 | 违规，历史触发可达 |
| `TriggerAbsent \/ DeleteSucceeds` | 违规 | 全图通过 |
| `DeleteEffects` | 违规 | 全图通过 |
| `DeleteEffectsUnreached` | 违规，成功删除可达 | 违规，成功删除可达 |
| `BlockedDeleteRollsBack` | 未运行 | 全图通过 |
| `OtherObjectsOnCommittedDelete` | 冻结证据全图通过 | 全图通过 |

历史探针在两版均于第 7 个状态命中相同请求和快照。修复前结果为 `constraintFailed`，申请 17 及其数据行保留。修复后结果为 `success`，返回申请 ID 17，申请和引用它的行消失，申请 18 的数据行和表定义保留。原始轨迹见[历史匹配反例](../../../v2/E3-01/evidence/DeleteSucceeds/trace.json)和[无外键表残留反例](../../../v2/E3-01/evidence/DeleteEffects/trace.json)。

## 检查范围

输入域、初始条件、业务断言、触发探针及检查清单沿用冻结输入。局部历史谓词 `../focus/Trigger.tla` 在最终 `observed` 状态读取请求和操作前快照。它限定数字 ID 删除、待审批、无独立发起人关联、标准新建单行表 S 有一行以普通外键引用目标。该条件独立于返回结果及删除后的数据库状态。本包没有独立只读观察模块，读模型仍使用冻结模块中的 `OwnerRows`、`PhysicalRows` 与 `ReadDefinitions`。

修复后的接口文档说明父删除会清理配置为必填的数据表。旧的单表删除路径含独立的必填守卫。冻结输入没有必填标记，无法单独区分此路径。[修复后接口 58–63 行](https://github.com/apache/fineract/blob/3a7b5da672df019ed35de2fd079972488ea67d2e/fineract-core/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteService.java#L58) · [修复前表写服务 1313–1320 行](https://github.com/apache/fineract/blob/76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteServiceImpl.java#L1313)

补丁还注入表写服务、校验表名、转义 SQL 标识符，并为每张实际删到行的表发出一次删除事件。模型将表与列固定为有效输入，以一个暂存步骤合并逐表清理。既有事件和字段无法观察逐表事件、发布时序、异常 DDL、SQL 或通知失败。[修复后贷款写服务 65、67–81 行](https://github.com/apache/fineract/blob/3a7b5da672df019ed35de2fd079972488ea67d2e/fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java#L65) · [修复后表写服务 604–617 行](https://github.com/apache/fineract/blob/3a7b5da672df019ed35de2fd079972488ea67d2e/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteServiceImpl.java#L604)

原有权限、独立事务、两张代表表和单次请求边界继续适用。对照结果只反映冻结模型对这一源码改动的敏感性。
