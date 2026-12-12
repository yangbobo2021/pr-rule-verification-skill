# PR-5776-R06 业务模型

固定生产版本为 `76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795`。检查已有自定义数据的营运资金贷款申请由数字 ID 或外部 ID 修改、删除后的提交结果。同期 `feature/PR-5776.diff` 第 799–1074 行用于选择单行键、多行独立行键、转换后的注册可见性以及贷款提交后插入数据等输入。行为取自固定版本源码。

## 源码到提交

以下 WC 指 `src/fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/`，DT 指 `src/fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/`，CMD 指 `src/fineract-core/src/main/java/org/apache/fineract/commands/`。

| 阶段 | 生产路径 |
|---|---|
| 定义与注册 | `src/fineract-core/src/main/java/org/apache/fineract/infrastructure/dataqueries/data/EntityTables.java:51–52` 映射贷款表与 `wc_loan_id`。`DT/service/DatatableWriteServiceImpl.java:202–295` 创建并注册数据表。单行以 `wc_loan_id` 为主键，多行有独立 `id`。MySQL 与 PostgreSQL 创建分支均声明指向 `m_wc_loan(id)` 的外键，两段定义均未声明级联删除。 |
| 注销后重新注册 | `DT/api/DatatablesApiResource.java:194–225` 提供注册和注销入口。写服务 `DatatableWriteServiceImpl.java:158–199,602–619,1361–1368` 的注销移除注册、权限与配置，重新注册检查名称、实体和物理表存在并重建注册。物理表、行和外键保持原样。已有物理表的注册路径也可以保留外部预置的兼容结构，包括无父键约束的结构。此额外边界使用显式前提。 |
| 形成既有行 | `WC/service/WorkingCapitalLoanAssemblerImpl.java:125–130` 将新申请设为待审批。`WC/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:81–107,178–182,195–201` 先保存贷款、生成账号和备注，再处理提交载荷中的 `datatables` 并检查提交所需数据。`DT/service/EntityDatatableChecksWritePlatformServiceImpl.java:174–234` 对内联条目逐项校验后调用插入服务。贷款创建后也能经 `DT/api/DatatablesApiResource.java:341–364` 和 `DT/handler/CreateDatatableEntryCommandHandler.java:31–40` 直接插入。两个路径最终由 `DT/service/DatatableWriteServiceImpl.java:557–566,1097–1117,1150–1171` 校验已注册表和范围内主记录，将数字贷款 ID 写入数据行。 |
| 状态 | `WC/api/WorkingCapitalLoanApiResource.java:273–297,323–349` 分派审批、拒绝与撤销审批。`WC/domain/WorkingCapitalLoanLifecycleStateMachine.java:100–112` 定义状态转换。写服务 `WC/service/WorkingCapitalLoanWritePlatformServiceImpl.java:143–220,224–277,281–309` 保存状态，审批生成投影，撤销审批移除投影。模型以已审批和已拒绝代表非待审批状态。其他状态命中同一状态校验。 |
| 两种申请入口 | `WC/api/WorkingCapitalLoanApiResource.java:148–160,200–234,300–320` 在数字 ID 入口直接传参，外部 ID 入口先查询当前映射，缺失立即拒绝。映射见 `WC/service/WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:320–323`，申请查找见 `WC/repository/WorkingCapitalLoanRepository.java:46–56`。批次策略 `src/fineract-working-capital-loan/src/main/java/org/apache/fineract/batch/command/internal/` 下的四个 Modify/Delete 策略经同一 API 方法。 |
| 命令和事务 | `CMD/service/PortfolioCommandSourceWritePlatformServiceImpl.java:61–95` 执行权限检查并将包装参数传给同步命令。`CMD/service/SynchronousCommandProcessingService.java:154–177,371–378` 选 handler 并调用事务方法。`CMD/service/CommandSourceService.java:116–141` 在事务内执行 handler 并保存结果。两种写操作的 handler 位于 `WC/handler/WorkingCapitalLoanApplicationModificationCommandHandler.java:31–42` 与 `WC/handler/WorkingCapitalLoanApplicationDeletionCommandHandler.java:31–42`。 |
| 修改 | `WC/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:118–150,174–182` 按内部 ID 加载，执行先验校验、装配、实体校验、原对象 flush 和可选备注写入。`WC/serialization/WorkingCapitalLoanApplicationDataValidator.java:358–389,609–625,740–755,787–796,1172–1223` 先检查待审批，再检查请求和装配状态。`WC/service/WorkingCapitalLoanAssemblerImpl.java:310–350` 由原对象写客户、账号或外部 ID。修改不更换数字 ID，未调用提交时的数据表写入。 |
| 删除与回滚 | `WC/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–175` 从同一内部 ID 加载，首先检查待审批，随后删除备注、投影、贷款。贷款本身管理的余额、分配规则和拨款明细见 `WC/domain/WorkingCapitalLoan.java:167–175`。自定义表外键约束在父行 SQL 删除时检查。存在引用的常规数据表阻断父行删除并回滚本次业务事务，已安排的备注、投影等删除不进入提交状态。 |
| 读回 | 贷款查询见 `WC/api/WorkingCapitalLoanApiResource.java:111–132` 和 `WC/service/WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:181–205`。数据行按贷款 ID 读取或按贷款 ID 和多行表的行 ID 读取，见 `DT/api/DatatablesApiResource.java:293–338`、`DT/service/DatatableReadServiceImpl.java:255–262`。其中 `DT/service/DatatableUtil.java:105–127,213–217,235–236,329–351` 先验证注册与主行的客户机构范围，再筛选表行。简单列过滤查询入口 `DT/api/DatatablesApiResource.java:241–255` 和 `DT/service/DatatableReadServiceImpl.java:130–149` 直接筛注册表，仍能观测无外键场景中的物理孤儿。定义与注册读回及实体过滤见 `DT/service/DatatableReadServiceImpl.java:69–126`。 |

## 状态、初态与事件

- 两笔贷款，目标和其他申请。两张表和两个真实主键策略。目标行输入包括仅单行表、仅多行表、两表均有行，以及无行对照。多行表对目标保留两个独立键、不同值，另一申请在两表中都有行。贷款、备注、投影、表结构、注册和实际行存储于提交状态。
- 初始申请来自成功提交。常规表和注销重注册场景由生产式 DDL 建表，可进一步模拟兼容物理表注册。注销及重新注册在存在实际关联数据后执行。准备过程支持已有贷款在建表后单独插入、建表后提交时内联插入以及两种插入组合。可保留提交备注。审批、拒绝或审批后撤销通过各自事件产生，允许既有行随合法状态转换保留。
- 已有申请请求参数为操作、入口、原贷款键、修改载荷。修改至少覆盖新账号、新外部 ID、客户变更和重复外部 ID，另可有提交备注。外部查找与内部查找分开。事务内先作状态/前置校验，再组装更新和后验判定，或安排删除备注、投影、贷款。成功提交和外键失败回滚分别进入读回，跟踪每次请求开始时已提交的原状态。读回从提交数据求值，保留原外部 ID 与更改后的外部 ID 的差别。
- 每个准备场景串行执行两次请求后自环。第一步有完整业务覆盖。第二步保留修改后再修改、修改后删除、重复删除、使用替换前后的外部 ID 等历史差异。数据库方言的参考完整性在当前 DDL 下等价，合并同一分支。

## 规则对应与边界

- 对既有数据的有效待审批修改，分别检查是否提交并持久化请求资料，以及原表的全部行、键和值能否由按贷款 ID 或多行表的按行 ID 读取。
- 对既有数据的待审批删除，从请求资格单独检查成功。从已提交的删除结果分别检查原贷款读回、物理行与无主行读回。仅查常规数据表端点未找到主行不足以证明物理行已经删除。另查尝试后兄弟贷款行和定义仍可读用，并检查外键阻断发生时没有部分业务提交。
- 对非待审批，修改、删除各自检查业务拒绝及全部原状态保留。每项检查的触发器只反映其适用的前置状态或观察点。零行负对照用于检验提交路径。
- 模型固定有权限的执行和读回用户、有效产品、活跃客户、正常日历和期限。办公室有限制的读者在客户转属后可能失去普通读回范围，对应的补充性质验证普通端点如何使用新客户所属机构。有权限访问新旧客户机构的读者用于规则读回。排除并发数据表写入、DDL 失败、批次跨命令回滚、maker-checker 管理流程、一般鉴权和非业务基础设施故障。只模拟与规则有关的申请字段和支持状态。源内建表与外部预建表注册结论需要按各自前提解读。模型未调用实际服务。
