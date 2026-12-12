# PR-5776-R06 有界实现模型

## 范围

以提交后已有数据的营运资金贷款为起点，跟踪按贷款 ID 及外部 ID 的修改和删除、事务提交或回滚，以及按原贷款数值 ID 的数据表回读。两笔贷款共享数据表定义和部分相同的自定义值，多行表的两条记录另有不同的行 ID。覆盖目标只有单行表、只有多行表、两张表均有行、两张表均没有目标行的对照。内置建表和外部表注册两条路径有不同的实际数据库约束，模型保留该差异。

## 源码路径和依据

以下路径相对于包内 `src/`。为便于阅读，Java 路径以三个实际目录开头：

- W = `fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/`
- D = `fineract-provider/src/main/java/org/apache/fineract/infrastructure/dataqueries/`
- C = `fineract-core/src/main/java/org/apache/fineract/`

| 阶段 | 固定源码及行为 |
| --- | --- |
| 申请和行的初始历史 | W `api/WorkingCapitalLoanApiResource.java:135–146` 是提交入口。W `service/WorkingCapitalLoanAssemblerImpl.java:99–145` 创建带外部 ID、客户端和待审批状态的贷款。W `service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:81–115,178–182,195–201` 先落贷款和可选备注，再按落库 ID 保存自定义数据并检查产品要求。D `service/EntityDatatableChecksWritePlatformServiceImpl.java:172–197,200–234` 遍历请求数组逐项创建记录，表行也可通过 D `api/DatatablesApiResource.java:346–364` 后加。D `service/DatatableWriteServiceImpl.java:1097–1117,1150–1165` 按关联贷款 ID 插入，单行表行 ID 即关联 ID，多行表有单独主键。 |
| 表定义及约束 | C `infrastructure/dataqueries/data/EntityTables.java:52` 定义 `m_wc_loan`、`wc_loan_id` 和 `id`。D `service/DatatableWriteServiceImpl.java:204–244,260–295` 为 MySQL 和 PostgreSQL 生成数值主键或关联主键，两种基数都生成 `REFERENCES m_wc_loan(id)`，使用默认非级联行为。重新绑定实体的单行、多行 DDL 同样没有该子句（346–382）。D `api/DatatablesApiResource.java:194–212` 则支持注册既有物理表，D `service/DatatableWriteServiceImpl.java:158–168,602–625` 查存在、登记元数据和权限，保留既有表的约束。预置外部表兼容 API 列及主键时，可区分已有普通 FK、无 FK 和已有级联 FK。 |
| 路由 | W `api/WorkingCapitalLoanApiResource.java:148–161,200–235,300–321` 汇合数字 ID 和外部 ID 路由。W `service/WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:320–323` 从当前贷款查外部 ID。C `commands/service/CommandWrapperBuilder.java:798–813` 组装命令。W `handler/WorkingCapitalLoanApplicationModificationCommandHandler.java:41` 从命令取 loanId，W `handler/WorkingCapitalLoanApplicationDeletionCommandHandler.java:41` 从命令取 entityId。 |
| 修改 | W `service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:118–149,174–175` 加载原实体、校验、修改同一实体、再校验、保存和发事件。W `serialization/WorkingCapitalLoanApplicationDataValidator.java:358–389,575–625,740–756,1232–1256` 状态校验在请求校验之前，随后有参数校验、组装后日期和计算校验、持久化错误处理。W `service/WorkingCapitalLoanAssemblerImpl.java:310–351,535–541` 直接更新原实体的客户端、账号、外部 ID 等数据。自定义表的关联 ID 取原贷款主键，修改路径只有申请保存和可选备注保存。 |
| 删除 | W `service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–175` 同一事务内先查原申请，检查待审批状态，清理备注和若存在的摊销预测，再调用贷款仓库 delete。W `domain/WorkingCapitalLoan.java:56–75,167–175,281–287` 区分稳定 ID、外部 ID、版本及 ORM 拥有的关联；动态自定义表没有 ORM 映射。只有 DB 级联约束会在贷款 delete 时清除自定义行。限制性 FK 会让数据库拒绝父表删除，事务回滚此前的备注和预测清理；无 FK 的既有表有物理孤儿行风险。 |
| 提交边界 | C `commands/service/SynchronousCommandProcessingService.java:151–175,205–222` 调用事务服务并处理错误。C `commands/service/CommandSourceService.java:116–141` 在事务中执行 handler 并处理 maker/checker。模型采用已获执行资格的独立请求，贷款删除结果由数据库接受 delete 而定。 |
| 非待审批历史 | W `api/WorkingCapitalLoanApiResource.java:270–297,323–335` 及 W `service/WorkingCapitalLoanWritePlatformServiceImpl.java:144–205,224–267` 提供批准与撤销；W `domain/WorkingCapitalLoanLifecycleStateMachine.java:34–40,107–109` 设置状态。批准产生预测，撤销批准清理它。模型用已批准代表共同走状态拒绝分支的其他状态。 |
| 回读 | W `api/WorkingCapitalLoanApiResource.java:115–133` 与 W `service/WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:182–205` 读贷款。D `api/DatatablesApiResource.java:231–238,270–308,314–335` 查询定义、某申请的全部行或某个多行表行。D `service/DatatableReadServiceImpl.java:103–124,255–261` 查询注册定义和表头，读行前检查主资源；D `service/DatatableUtil.java:104–127,153–156,213–217,227–237,329–351` 依据当前客户端办公室层级检查贷款能否访问，再按贷款 ID 及可选行主键取行。按申请读行在主资源检查失败后即结束。D `api/DatatablesApiResource.java:241–267` 的定义级查询另走已注册表的 SQL 过滤，D `service/DatatableReadServiceImpl.java:129–149,152–209` 无主资源 check，按 `wc_loan_id` 过滤可以查到无 FK 表的物理孤儿。 |

## 状态、事件和界限

初态是两笔经成功提交、拥有指定的真实表及注册定义、各有可选备注代表值的申请。申请 1 的数据形状有四种，申请 2 在两张表里一直作为同表不同贷款的对照。表名和行 ID 都独立于负载值。建表和每行插入在初态中折叠为已提交的历史。数据库模式有内置限制 FK、外部表无 FK、外部表已有级联 FK、以及单行限制和多行级联混合。两个数据库对内置非级联 FK 的可观察结果相同，故折叠为同一转换。预先固定已启用且校验通过的贷款产品、合法提交日期和初始贷款条件。

- 贷款状态登记待审批、已批准和不存在，含账号、外部 ID 和客户端办公室。数据表记录登记表、表内行 ID、贷款外键及自定义值。盘面另存备注与预测集合。申请 1 可先批准、再撤销批准，或直接走被检查的操作。至多两个待检查请求，按顺序执行。
- 请求记录修改或删除、使用数字 ID 或当前/较早的外部 ID、修改的样例字段和输入值。先解析路由及读取实体，再执行共同状态守卫。修改样例包含更改账号、更改外部 ID、换客户端、占用账号和空参数；改客户端时区分原办公室用户和仍有范围的用户。持久化只更新同一贷款记录。
- 删除先把备注和预测清理写入事务内暂存。在数据库尝试贷款删除，依据关联行和 per-table FK 决定拒绝并回滚，或提交删除并由数据库处理相应级联。注册处不随申请删除。请求后回读贷款、原表行以及对照申请和定义，并对注册表按关联 ID 查询一次。记录请求前的持久状态，业务谓词只与该独立快照和输入比较。
- 省略并发写、网络/数据库非业务故障、命令审计和配置审批、完整贷款计算、SQL 展示格式和分页。设定正常写权限，常规数据回读使用仍覆盖原贷款或迁移后办公室的用户。办公室权限范围因修改客户端而变化的同一用户可能读不到，模型保留该读路径作为边界，不把数据库保留等同于原用户的授权。未模拟贷款之外的阻断性依赖，例如带 originator 的申请可被独立 RESTRICT FK 阻断（`fineract-loan-origination/src/main/resources/db/changelog/tenant/module/loanorigination/parts/0005_wc_loan_originator_mapping.xml:94–98`），因为此处检查通过其他既有删除条件的申请。外部表只选择兼容列与普通约束的既有表，省略外部触发器及任意定制 DDL。

## 规则检查

- 待审批且输入通过的修改必须成功，用同一数字主键回读提交前全部行和值，修改外部 ID 后仍需由新 ID 指向原贷款。原 ID 不变，另一笔贷款及定义可读。
- 删除成功要求从原有数据触发，不能以实现已返回成功作为前提。单行表、多行表、两张表均有数据各做一次检查。内置表因默认 FK 拒绝结果中的删除。无 FK 外部表需要单查物理清除，因为贷款 GET 与按申请的取行入口均不能观察到孤儿，按关联 ID 过滤的定义级查询仍会返回它。级联和混合模式用于核对来源不同的 FK。额外检查不含关联行的对照删除可成功。
- 对所有待审批删除尝试，比较前后另一申请的原行和表注册及表头抽象。失败也应保持这些可观察内容。
- 已批准的目标分别试修改和删除，断言走状态拒绝分支，核对原申请、备注、预测、自定义行和注册定义。业务触发均根据命令、请求前快照和输入判断，独立于实际结果。

## TLC 校验

用包内 TLC 2026.12.06.053005（ee917f6）在各自临时目录运行 `tlc Model.tla`，固定单 worker、seed 0 与 fp 0。类型配置穷尽生成 33,392 个状态，21,390 个不同状态，队列清空，最大搜索深度为 17，约 2 秒。分别在临时配置追加每项业务不变式及对应的 `Unreached` 断言。所有触发断言都有反例，说明业务场景可达。数字 ID 和外部 ID 分别验证了修改、三种删除形状及两种状态拒绝；另验证了更换外部 ID 后用新 ID 修改、旧 ID 查找失败、撤销批准后删除尝试及客户端迁移后的读范围。

| 检查 | 模型结果 | 首条反例或完整验证 |
| --- | --- | --- |
| `ModifyKeepsData` | 通过 | 穷尽搜索。含更换外部 ID 和客户端，仍有读范围的用户按原主键得到原行。 |
| `DeleteSingle` | 违反 | 外部 ID 定位待审批申请，其单行表有一条关联行。暂存内部清理后，非级联 FK 拒绝，提交前的贷款和行在回读中仍存在。7 个状态，停止时已生成 2,526 个。 |
| `DeleteMany` | 违反 | 同一路径，多行表的两条不同 ID 的关联行触发非级联 FK。7 个状态，停止时已生成 2,670 个。 |
| `DeleteBoth` | 违反 | 两表同时有行，非级联 FK 拒绝。7 个状态，停止时已生成 2,814 个。 |
| `DeleteClearsRegisteredRows` | 违反 | 无 FK 的已注册单行表有目标行。父表删除提交，贷款和按贷款取行均找不到目标，相同 ID 的定义级查询仍返回原行。7 个状态，停止时已生成 2,634 个。 |
| `DeleteCascade`、`DeleteIsolation` | 通过 | 穷尽搜索。数据库级联时能清除相关行，另一笔申请及原行、表定义均保留。 |
| `ModifyRejected`、`DeleteRejected` | 通过 | 穷尽搜索。批准后请求明确走状态拒绝分支，持久数据保持。 |

额外对照 `DeleteWithoutRows` 与 `NativeRollback` 穷尽通过，验证无目标行时能删除，以及遇限制性 FK 时整个事务回滚。以上为固定源码推导的有界模型结果。
