# PR-5776-R06 营运资金贷款申请修改与删除

## 范围和源码

下列路径均相对于盲包。路径前缀 **WC** 为 `src/fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/`，**DT** 为 `src/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/`，**Core** 为 `src/fineract-core/src/main/java/org/apache/fineract/`。

| 对象 | 固定源码路径和行号 | 模型对应 |
| --- | --- | --- |
| 申请修改和删除入口 | WC `api/WorkingCapitalLoanApiResource.java:148–160,200–235,300–320`，Core `commands/service/CommandWrapperBuilder.java:798–813`、`commands/service/SynchronousCommandProcessingService.java:151–170,205–222`、`commands/service/CommandSourceService.java:116–123`，WC `handler/WorkingCapitalLoanApplicationModificationCommandHandler.java:35–42`、`handler/WorkingCapitalLoanApplicationDeletionCommandHandler.java:35–42` | 两种入口汇合到内部贷款 ID。数字 ID 直接传递，外部 ID 从已提交记录查找。查找失败返回不存在。 |
| 持久化身份和状态 | WC `api/WorkingCapitalLoanApiResource.java:110–133`、`service/WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:181–206,320–323`、`repository/WorkingCapitalLoanRepository.java:44–56,90–91`、`domain/WorkingCapitalLoan.java:281–287` | 内部 ID 和外部 ID 读取同一贷款。待批是独立状态，审批后作为拒绝分支的代表。 |
| 申请和数据行初态 | WC `service/WorkingCapitalLoanAssemblerImpl.java:125–130`、`service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:81–107,178–183,195–201`，DT `service/EntityDatatableChecksWritePlatformServiceImpl.java:172–234`、`api/DatatablesApiResource.java:348–361`、`service/DatatableWriteServiceImpl.java:1097–1178` | 成功提交先分配主键，再按注册表名插入数据和完成配置检查；后续可通过数据表写入口按内部贷款 ID 增加行。 |
| 注册与物理定义 | Core `infrastructure/dataqueries/data/EntityTables.java:51–52`，DT `service/DatatableUtil.java:74–77`、`service/DatatableWriteServiceImpl.java:130–131,151–169,204–295,602–625,1361–1378`、`api/DatatablesApiResource.java:193–212` | 常规创建用 `wc_loan_id` 引用 `m_wc_loan(id)`；单行表以该列为主键，多行表另有行 ID。两种 DDL 均未指定删除动作，默认外键约束阻止被引用的贷款删除。注册兼容的现有表只校验存在并登记，可接入已有同名关联列且无物理外键的表，此处将其作为独立的初始布置。 |
| 修改服务 | WC `service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:118–150`、`serialization/WorkingCapitalLoanApplicationDataValidator.java:358–366,380–389,575–634,1169–1190`、`service/WorkingCapitalLoanAssemblerImpl.java:310–366,535–541` | 先加载、检查待批及请求，再修改持久化实体，做修改后校验，保存刷新、可选备注及发布修改事件。金额或外部 ID 的修改沿用同一内部 ID。该路径没有自定义数据表写入。校验失败时事务内变更不可见。 |
| 删除服务 | WC `service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–175` | 先检查待批，按贷款 ID 删备注和投影，最后调用贷款仓储删除。源码未在这些语句之间按注册信息遍历数据表或删除其行。数据库拒绝父行删除会使同一事务回滚。兼容无外键表时父行可删，原关联行仍留在物理表。 |
| 审批状态来源 | WC `api/WorkingCapitalLoanApiResource.java:270–297,323–335`、`service/WorkingCapitalLoanWritePlatformServiceImpl.java:145–158,195–205`、`domain/WorkingCapitalLoanLifecycleStateMachine.java:105–108` | 待批可经有效审批变成已审批，生成投影。此后两个目标入口都先拒绝改删。 |
| 数据行和定义的读侧 | DT `api/DatatablesApiResource.java:229–255,270–329`、`service/DatatableReadServiceImpl.java:102–149,255–268`、`service/DatatableUtil.java:119–137,213–217,329–351` | 定义来自登记表和物理列元数据。行读取先检查贷款和可见范围，再按 `wc_loan_id` 过滤；多行表可再按行 ID 筛选。删除后普通查询因父贷款不存在而失败，规则还独立检查物理行是否确实消失。按表列过滤的查询也直接读取数据表。 |

## 初态、事件和界限

- 两笔同租户、同可见范围内的申请分别充当被测申请与对照。注册两张表，一张单行和一张多行；目标申请的行布置遍历空、单行表、两条多行表记录和两张表同时有行。对照申请在两表都有不同的行。行 ID 是模型记号，列值用 1 到 5 代表，备注按数量表示，投影按存在性表示。初态无孤儿，外部 ID 唯一，申请主键固定，各表的外键形态可独立选取。对照一直存在，查用测试据此覆盖按贷款隔离。空布置是删除成功的对照场景。
- 修改事件使用数字 ID 或当前、旧的外部 ID，包含拟议本金或外部 ID 更新，可附备注，并抽象现有前置和组装后校验的结果。删除事件使用相同寻址方式。审批可在检查窗口开始前已完成，也可作为窗口内一次合法事件。每条行为最多接收两次操作，因此可探索修改后删除、外部 ID 变更后以旧 ID 重试、先审批再尝试修改或删除等次序。
- 分别表示解析／校验、组装／组装后校验、提交。删除在事务暂存区经历备注删除、投影删除和父行删除。业务检查在响应结果及已提交数据可观察时执行，失败保留提交前状态。普通结束有自环。只建模请求串行执行，未假定事务内未提交状态可被其他请求读到。
- 假设授权和办公室范围检查通过、命令获准执行且每次操作使用新的幂等键、业务日与产品支持合法样例、没有其他关联阻断及外部监听器更改自定义表。MySQL InnoDB 与 PostgreSQL 常规 DDL 的默认外键删除行为归并。已有表注册布置依赖租户事先提供兼容结构和合法记录。租户手工级联约束、触发器、并发或数据库故障、独立数据表改写／DDL、全部贷款字段及查询序列化格式均省略。模型不以按贷款 ID 查询数据表失败证明物理行消失。

## 规则检查

- 分别检查两个寻址方式的合格修改要求成功，并核对请求修改后的申请字段、原表原行及可读内容。预期来自进入请求时记录的状态与请求参数。
- 分别检查两个寻址方式的合格删除要求提交成功及贷款从两类查询消失。另以成功且原来有行的场景检查物理关联行全部消失，覆盖父贷款查询失败掩盖残留行的情况。
- 检查合格删除后，对照申请、它在两张表的行及表定义仍按原值可读，同时检查失败事务回滚。审批后的修改、删除均要求明确拒绝，检查申请、原数据和相关事务状态。
- `checks.json` 中每个触发探针在该检查发生时为假，用于区分找不到场景和检查通过。规则已确定，所有选项号为 0。

## TLC 验证

使用包内包装器，版本为 TLC2 2026.12.06.053005（`ee917f6`）。在临时运行目录复制两个模型文件，执行 `../tlc Model.tla`。逐项检查时仅向临时配置追加一行 `INVARIANT <算子名>`，沿用包装器的 1 个 worker、seed 0、fingerprint 0。基线和每个通过的不变式均完成搜索，生成 78,406 个状态，15,064 个不同状态，待处理 0，深度 10。单次运行用时约 2 至 7 秒。

| 结果 | 不变式和最短反例概要 |
| --- | --- |
| 通过 | `TypeOK`、`ModifyById`、`ModifyByExternal`、`DeleteIsolation`、`ModifyStatusGuard`、`DeleteStatusGuard`。`DeleteIsolation` 的有行且删除成功场景由兼容注册表布置触发。 |
| 反例 | `DeleteById` 和 `DeleteByExternal`。待批申请在标准单行表有一行。分别按内部 ID 或当前外部 ID 请求删除，状态校验通过，备注与投影清理进入暂存区。删除父行时返回外键失败，贷款、备注和自定义数据仍在。两条轨迹均为 6 个状态。 |
| 反例 | `DeleteRows`。待批申请在兼容注册的无外键多行表有两行。按当前外部 ID 删除，贷款消失，普通按贷款 ID 的数据表读取随即返回不存在，两条物理行仍在。轨迹为 6 个状态。 |
| 触发场景 | 8 个规则探针均按预期被违反，确认各检查有触发实例。模型内另有 `FkRollback` 和 `ModifyRollback` 两项诊断，均通过且探针均有触发实例。 |

依据固定源码复核，常规限制外键和注册无外键的后果分别由数据库约束与贷款服务的删除顺序决定。以上结果来自有界穷尽搜索与源码核对，范围限于上述初态、请求和配置，未运行 Fineract 服务或数据库。
