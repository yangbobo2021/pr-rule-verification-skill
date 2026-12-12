# PR-5776-R06 营运资金贷款申请与自定义数据表

固定生产源码修订 `76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795`。检查已持久化的目标申请 A（内部 ID 17、外部 ID `a`）的单次修改或删除，以及请求完成后的回读。另一申请 B（18、`b`）用于识别按父键隔离。申请按 ID 或外部 ID 请求，关联行始终按内部 ID 查询。这里的结果来自有界模型与源码推导，未连接真实租户。

## 源码依据

下列路径以前缀 `src/` 起算。`WC` 指 `fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/`，`DT` 指 `fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/`，`CMD` 指 `fineract-core/src/main/java/org/apache/fineract/commands/service/`。

| 路径和行 | 建模依据 |
| --- | --- |
| `WC/api/WorkingCapitalLoanApiResource.java:148–161,200–235,300–321`、`WC/service/WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:320–323` | 数字直接进入命令，外部 ID 先解析为内部 ID。找不到外部 ID 在入口终止。 |
| `CMD/CommandWrapperBuilder.java:798–811`、`CMD/PortfolioCommandSourceWritePlatformServiceImpl.java:61–94`、`CMD/SynchronousCommandProcessingService.java:154–195,374–378`、`WC/handler/WorkingCapitalLoanApplicationModificationCommandHandler.java:30–42`、`WC/handler/WorkingCapitalLoanApplicationDeletionCommandHandler.java:30–42` | 既有命令对同一个数字 ID 填充 `loanId` 与 `entityId`，更新和删除处理器分别取其中一个。权限、JSON 解析和动作匹配成功是所选请求的前提。 |
| `WC/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:81–107,174–176,195–201`、`WC/repository/WorkingCapitalLoanRepository.java:46–56`、`WC/service/WorkingCapitalLoanAssemblerImpl.java:123–153` | 成功提交以生成的内部 ID 持久化，初始状态待审批，表行可随提交写入或另行写入。数字 ID 未找到在写服务加载时终止。 |
| `DT/api/DatatablesApiResource.java:154–175,193–212,341–364`、`DT/service/DatatableWriteServiceImpl.java:158–169,204–295,346–382,602–625,1097–1131,1150–1165,1361–1368` | 直接创建及成功换绑都生成引用贷款的普通外键。单行用归属列作主键，多行有独立子行 ID。仅注册检查物理表存在及维护注册权限，原物理约束可以是普通外键、级联外键或无外键。选择有效 `Memo`、权限、机构范围以及成功提交或插入作为初态前提。 |
| `WC/serialization/WorkingCapitalLoanApplicationDataValidator.java:94–108,358–390,575–625,740–801,1209–1223`、`WC/service/WorkingCapitalLoanAssemblerImpl.java:275–306,310–398,535–541`、`WC/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:118–150` | 先检查待审批状态，随后校验请求、就地修改和刷新原贷款。账号冲突或单独传 `datatables` 在写前拒绝。合法账号与 `datatables` 同传，组装器只消费贷款字段。合法的新外部 ID 不替换内部 ID。客户变更影响数据表读取时的机构范围。配置、日期和摊销计算采用通过既有校验的代表输入。 |
| `WC/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–172`、`WC/domain/WorkingCapitalLoan.java:167–175,281–287`、`DT/service/DatatableWriteServiceImpl.java:1313–1358` | 删除备注明细和预计摊销模型后删除贷款，实体自身的余额、分配规则及放款明细有 ORM 级联。独立的数据表删行方法没有被申请删除调用。 |
| `CMD/CommandSourceService.java:88–90,116–142`、`CMD/SynchronousCommandProcessingService.java:89–102,154–219`、`fineract-working-capital-loan/src/main/resources/db/changelog/tenant/module/workingcapitalloan/parts/0005_alter_wc_loan_add_columns.xml:416–429` | 独立请求将执行与刷新置于同一事务边界，错误重抛。处理器构造结果与事务成功应分开看。种子任务关闭复核。普通外键阻止删除时，事务中的备注明细清理一并回滚。 |
| `WC/api/WorkingCapitalLoanApiResource.java:323–335`、`WC/service/WorkingCapitalLoanWritePlatformServiceImpl.java:144–205`、`WC/domain/WorkingCapitalLoanLifecycleStateMachine.java:36–43,100–109` | 用正常审批路径进入非待审批状态，审批后的状态作为后续请求的起点。 |
| `WC/api/WorkingCapitalLoanApiResource.java:111–133`、`WC/service/WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:182–205`、`DT/api/DatatablesApiResource.java:229–255,270–338`、`DT/service/DatatableReadServiceImpl.java:102–149,255–262`、`DT/service/DatatableUtil.java:105–127,213–217,235–236,329–351` | 按贷款读表校验父申请及客户机构范围，再按 `wc_loan_id` 查行，多行可加子行 ID。表级查询在注册表与列校验后直接按归属列过滤，父贷款删除后可识别残留行。表定义可独立读取注册、父实体及物理列。 |
| `fineract-loan-origination/src/main/resources/db/changelog/tenant/module/loanorigination/parts/0005_wc_loan_originator_mapping.xml:96–98`、`WC/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:185–191` | 提交可选择带发起人映射，删除路径未清理该映射，纳入独立 `RESTRICT` 对照。规则中数据表删除的检查固定无此独立限制。 |

## 状态、有限初态与事件

- A 和 B 初始为待审批，账号为 `A0`、`B0`。A 有非空备注及实体关联明细，预计摊销模型在审批时产生。状态保存独立的贷款、相关明细、数据行、表定义及发起人映射，以及操作前快照、请求、解析结果、暂存写入和最终响应。
- 使用一张单行表 S 与一张多行表 M。每张表可以不存在、直接创建、成功从另一父实体换绑，或仅注册已有的普通外键、级联外键或无外键的表。初始 S 含 A 的零或一条行，M 含 A 的零至两条行，每张存在的表都含 B 的一行。固定三条 A 行分别保留主键、归属和 `Memo`，以及 B 的两个独立行。预存行既可随申请提交、由独立插入写入，也可由成功换绑携带。相同的表结构和行在提交后获得相同处理，模型以已持久化状态表示这些等价历史。换绑预存行只取所有旧归属值能对应现有贷款且方言支持 DDL 的成功历史。
- 可在请求前执行一次审批，将 A 从 100 改为 200 并保存预计摊销数据。请求快照在审批之后、被测入口开始时保存。每次请求选修改或删除，端点参数为目标数字 17、目标外部 ID `a`，或相应的不存在值。修改载荷选合法账号、合法账号带额外表字段、外部 ID 更名、客户变更（同一机构范围或迁出原读者范围）、纯表字段、冲突账号。待审批修改的其余校验采用有效固定样本。
- 解析外部 ID 并绑定命令，数字 ID 在写服务加载。校验先判状态，再处理修改载荷。阶段性保存是在同一申请记录中更新字段或暂存删除贷款及自有明细。提交时，任一普通外键的目标引用或模拟的独立发起人约束触发失败，提交前视图保留。可删除时，仅数据库级联的表删除目标行，无外键表的目标行留存。成功响应在提交后可见。
- 观察包括数字及新旧外部 ID 的贷款回读、具备相应权限的读者按父键和子行键的回读、按目标键直接查询物理表、另一个贷款和表定义。原机构读者与能覆盖两个机构的读者独立。在最终观察状态自环。

## 检查内容与边界

- 合法待审批修改先检查成功提交，再单独检查成功后的原贷款内部 ID、请求字段及自定义行（含原子行 ID）。外部 ID 更名应使新键定位原申请，旧键查不到，数据表仍按 17 获得旧行。纯表字段与冲突账号作拒绝校验对照。
- 合法待审批删除分别查请求成功及在成功之后的父贷款、物理关联行清除。成功与效果分开，普通外键应暴露删除请求失败，只有无外键目标行时可提交但物理表查询仍有旧值。级联路径给出正常成功，若还有普通外键则整笔回滚。零目标行与独立发起人限制提供区分对照。
- 对其他申请的行及表定义以操作前快照作比较，包含成功删除。批准后修改和删除各自要求状态拒绝、贷款及关联行和其余业务状态保持原状。每项触发以请求类型、起点快照及观察位置为基础，只有明确检查成功提交后的效果以成功返回作为触发，成功本身另有检查。
- 涵盖两张表及其每张的行数，无需扩大行数即可区分约束、级联和无外键。两张同结构的表在删除约束合取上与上述代表等价。本模型固定有效权限、独立事务和普通数据库外键语义，未代替租户 DDL 实测。产品与放款资料、分配规则编辑在同一贷款上的其他细节、状态到 200 以外的生命周期转换、并发与乐观锁、其他批量和复核配置、其他贷款附属数据约束、定制触发器及失败 HTTP 码未纳入。查阅 `WC/domain/WorkingCapitalLoan.java:62–63` 的版本字段可见并发问题有独立前提。数据表加入后的必填检查规则和注册变更本身的错误属于构造初态的前置流程。
