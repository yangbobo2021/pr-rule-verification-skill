# PR-5776-R06 实现路径

修订 `76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795`。以下为包内源码推导。正常贷款修改保留数据表原行。应用创建的单行、多行数据表都使用无级联删除条款的贷款外键，目标申请只要还有一行引用，贷款删除就无法提交。已有表仅注册时，实际结果取决于其物理约束。

## 请求如何找到和操作同一申请

- `WorkingCapitalLoanApiResource.java:148–161,200–235,300–321`：`PUT/DELETE /workingcapitalloans/{loanId}` 直接用路径数值；`PUT/DELETE /workingcapitalloans/external-id/{loanExternalId}` 先调用 `ExternalIdFactory.produce`（`ExternalIdFactory.java:36–38`）和 `getResolvedLoanId`（`WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:320–323`），读取贷款匹配的内部 ID。找不到外部 ID 时入口抛 `WorkingCapitalLoanNotFoundException`；内部 ID 查无记录时同名异常在写服务第 174–176 行抛出。两个修改入口接受的查询参数 `command` 都未转发。
- `CommandWrapperBuilder.java:798–811` 把同一个内部 ID 放在 `loanId` 及 `entityId`，命令分别为 `WORKINGCAPITALLOAN/UPDATE`、`WORKINGCAPITALLOAN/DELETE`。`PortfolioCommandSourceWritePlatformServiceImpl.java:61–94` 校验权限、解析 JSON，构造含两个 ID 的 `JsonCommand`。`SynchronousCommandProcessingService.java:154–160,374–378` 按实体和动作查找处理器。`WorkingCapitalLoanApplicationModificationCommandHandler.java:30–42` 传 `command.getLoanId()`，`WorkingCapitalLoanApplicationDeletionCommandHandler.java:30–42` 传 `command.entityId()`。
- 写服务的两个入口都读取 `WorkingCapitalLoanRepository.findByIdWithFullDetails`（`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:122–124,155–159,174–176`；`WorkingCapitalLoanRepository.java:46–56`）。查询按内部 ID，关联获取客户、资金、产品、分配规则与放款明细。状态卫语句判断是否 `SUBMITTED_AND_PENDING_APPROVAL`（`WorkingCapitalLoan.java:281–287`；`LoanStatus.java:29–30,82–87`），修改先在数据校验器第 358–366 行抛专用状态异常，删除在写服务第 155–159 行抛专用状态异常，后续修改、删除均未到达。
- `CommandSourceService.java:116–124` 在事务内调用处理器，处理器的结果交给成功更新器并 `saveAndFlush` 命令记录。贷款服务及处理器也声明 `@Transactional`。正常独立请求由 `SynchronousCommandProcessingService.java:154–195` 在事务调用成功返回后向上返回结果。运行时异常由该类第 89–102、205–219 行映射、记录并重抛，命令审计记录与贷款或自定义行状态分别观察。种子对两项任务的 `can_maker_checker` 均为 false（`0005_alter_wc_loan_add_columns.xml:416–429`）；命令层的通用复核及待审批回滚在 `CommandSourceService.java:126–142`。

## 建立状态与记录身份

`EntityTables.java:51–52,89–91` 把 `m_wc_loan` 映射为营运资金贷款，数据表的归属列为 `wc_loan_id`，父列为 `id`。贷款模型映射 `m_wc_loan`，`account_no` 与 `external_id` 为不同列（`WorkingCapitalLoan.java:56–75`），内部 ID 按 `AbstractPersistableCustom.java:55–68` 生成。以贷款 A 为 `(id=17, externalId="a", accountNo="A0", status=100)`，另有可正常读回的贷款 B，ID 为 18。可以从提交入口取得两笔贷款及实际 ID。

- `WorkingCapitalLoanApiResource.java:135–146` 提交申请。组装器设置待审批状态（`WorkingCapitalLoanAssemblerImpl.java:123–153`）；写服务第 81–107 行先保存、刷新贷款，取得实际 ID，再保存备注及可选 `datatables`。构造已经持久化的申请时，第二条路径是通过独立的数据表新增行入口 `POST /datatables/{T}/17`（`DatatablesApiResource.java:341–364`；`SynchronousCommandProcessingService.java:316–335`；`CreateDatatableEntryCommandHandler.java:35–38`）。
- 申请提交中的 `datatables` 使用形如 `[{"registeredTableName":"WcSingle","data":{"Memo":"s"}}]`。写服务第 195–201 行有字段才调用 `saveDatatables`，随后始终执行 CREATE 阶段的要求检查。检查实现第 174–198 行先取产品配置，空时退到通用配置，逐表数目标 ID 的行，有缺项才抛异常。第 202–235 行逐个校验条目结构与创建权限，调用同一个数据表行插入器；其布尔返回值未被此贷款调用方使用。独立插入和提交内插入同存量表的物理约束。
- 行插入用注册表查询父实体并检查父记录在当前用户机构范围（`DatatableWriteServiceImpl.java:1097–1103`；`DatatableUtil.java:105–127,213–217,235–236`）。`DatatableWriteServiceImpl.java:1114–1131,1150–1165` 把传入的内部贷款 ID 作为 `wc_loan_id` 绑定到实际 JDBC 插入。单行表行标识为 17，多行表用生成的独立子行 ID（例如 101、102），它们仍可同时属于 17。注册记录存表名、父实体、子类型、类别，不按贷款保存（同文件第 602–625 行）。
- 公共建表 `POST /datatables` 转发给建表命令（`DatatablesApiResource.java:154–159`；`SynchronousCommandProcessingService.java:316–318`）。`DatatableWriteServiceImpl.java:204–244,260–295` 中 `multiRow` 缺省为 false。单行以 `wc_loan_id` 为主键，多行按数据库类型生成独立主键 `id`，`wc_loan_id` 非空。两者都拼接 `FOREIGN KEY (wc_loan_id) REFERENCES m_wc_loan (id)`（第 130–131、261–274 行），随后在第 284 行执行。第 227、252–255、277 行的“约束方式”配置传给自定义列生成器，第 671–690 行显示它选择代码值列的表示，贷款外键照常生成。预先存在的标准表沿用已持久化的表结构，删除时没有重建表或修改约束。
- 换绑已有表通过 `PUT /datatables/{T}`（`DatatablesApiResource.java:162–175`）。当新、旧父实体不同，`DatatableWriteServiceImpl.java:346–382` 按是否有 `id` 分别重建单行、多行关系，改原归属列名，添加无级联条款的外键，实际执行后重新注册。可选择原绑 `m_client` 且已有 `client_id=17` 的表，在目标贷款 17 存在、数据库接受该 DDL 的前提下用 `{"apptableName":"m_wc_loan"}` 换绑（输入校验见 `DatatableCommandFromApiJsonDeserializer.java:173–201`），原值 17 变成 `wc_loan_id` 的值，原行内容及多行表的子行 ID 保留。若旧有归属值在新父表无匹配，重建约束不能作为成功初始历史。换绑的 `DROP KEY/DROP FOREIGN KEY/CHANGE COLUMN` 语法有方言前提。
- 仅注册物理表走 `POST /datatables/register/{T}/m_wc_loan`（`DatatablesApiResource.java:193–212`；`RegisterDatatableCommandHandler.java:38–45`）。`DatatableWriteServiceImpl.java:158–169,602–625,1361–1368` 解析 URL、检查表存在、插入注册、配置权限，未验证或添加物理贷款外键。因此预先存在的表可带普通外键、级联外键或没有物理外键。无外键或级联表的前提是租户已从本应用建表路径之外备有兼容表，单行、多行均可；注册这个动作本身不会创建这两种约束。兼容表至少要支持实际插入使用的 `wc_loan_id`、审计列和业务列，多行需有生成的 `id`。

## 修改、删除与读回

- 以 `{"accountNo":"A1"}` 修改 A，其中 A1 非空、长度不超过 20、未使用，贷款本身和其它既有校验通过。只有此字段也满足更新参数条件（`WorkingCapitalLoanApplicationDataValidator.java:740–746,787–801,1209–1223`）。`WorkingCapitalLoanAssemblerImpl.java:310–312,335–338` 就地设置 A 的账号并写入 `changes`；写服务第 118–142 行校验组装后的实体，调用 `saveAndFlush`、可选创建备注、通知事件，返回原贷款 ID、新内容变更。数据表保持原贷款归属、子行 ID 和内容。可把 payload 换成未使用的新 `externalId` 检验身份：路径仍凭旧值 `a` 解析为 17，组装器第 340–350 行只更新外部 ID，之后新外部 ID 能解析到 17，旧值不能，读数据表仍传 17。若同时改客户，应使用两个都在读者权限范围内的客户，避免机构范围影响读回（组装器第 314–319 行、`DatatableUtil.java:213–217,235–236`）。
- 有效产品或放款资料变更也更新同一个贷款实体（`WorkingCapitalLoanAssemblerImpl.java:321–327,352–398`）。显式 `paymentAllocation` 可按交易类型保留、更新、删除或创建贷款自身的分配规则（同文件第 275–306、535–541 行），关系是 ORM 管理的 `wcLoan`（`WorkingCapitalLoan.java:167–175`），自定义表行仍以未变的贷款 ID 存在。单独传 `{"datatables":[{"registeredTableName":"WcSingle","data":{"Memo":"changed"}}]}` 虽通过共享字段白名单，但没有可用于更新的参数，走第 787–789 行参数错误；与合法 `accountNo` 一起传时，修改流程只消费贷款字段，原自定义行仍为 `s`（数据校验器第 94–108、575–801 行；写服务第 118–142、195–201 行）。
- 删除先按 ID 查并删除备注，再按 ID 尝试删除预计摊销模型，再调用 `repository.delete(loan)`，构造返回 ID、外部 ID 等字段（`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–172`）。贷款余额、分配规则、放款明细有实体级级联（`WorkingCapitalLoan.java:167–175`）。该调用链没有枚举自定义表、按 `wc_loan_id` 删除或触发更改表结构的步骤。数据表服务本身有独立行删除功能（`DatatableWriteServiceImpl.java:1313–1358`），按表名、父 ID 及可选子 ID 删行且受必填表检查约束，贷款删除未调用它。
- 两种按申请读回数据表方式都先查注册、校验父存在及机构范围，再执行 `WHERE wc_loan_id = 17`；按多行的具体子 ID 时再加 `AND id = 101`（`DatatablesApiResource.java:270–338`；`DatatableReadServiceImpl.java:255–262`；`DatatableUtil.java:105–127,213–217,329–351`）。贷款按内部 ID 读取由 `WorkingCapitalLoanApiResource.java:111–119` 和读服务第 182–185 行验证存在。确认物理删除要额外用表级查询 `GET /datatables/{T}/query?columnFilter=wc_loan_id&valueFilter=17&resultColumns=Memo`，该入口只检查读权限、注册与列，再独立查询物理表（`DatatablesApiResource.java:241–255`；`DatatableReadServiceImpl.java:129–149`）。父贷款不存在时，按申请读行报错本身无法证明物理行不存在。用 B 的读行及 `GET /datatables/{T}` 检查其他贷款行、注册与列定义（`DatatablesApiResource.java:229–238`；`DatatableReadServiceImpl.java:102–126`）。

## 最小区分输入和提交后的结果

每行假设独立初始状态，A、B 均有读权限内的客户，用户有相应权限。示例中 `S` 为单行表、`M` 为多行表，`(17,s)` 表示贷款 ID 及业务值，`(101,17,m1)` 再带子行 ID。

| 初值与操作 | 持久结果 |
| --- | --- |
| 待审批 A，S 有 `(17,s),(18,b)`，M 有 `(101,17,m1),(102,17,m2)`。按数字 ID 修改 `accountNo` A0→A1，或按 `a` 修改相同字段。 | 成功，仍为 17，返回变更且贷款回读 A1。S、M 三条 A 的原行及 B 行可读，原表定义可读。删除是否级联不影响对内部键不变的修改。 |
| 标准 S 已注册但仅有 `(18,b)`。按 17 删除 A。 | 成功的对照，目标引用数为 0；A 消失，表级查询 17 返回空，B 行和 S 定义可读。 |
| 上一例只增加 `(17,s)`；按 17 或按 `a` 删除 A。 | 普通外键在发出/刷新删除时阻断；即便服务已在内存构造结果，事务无法成功返回。A 和 S 原行仍可读；已发出的同事务备注等清理回滚。 |
| 单用标准 M，只加 `(101,17,m1)`。再测试增加 `(102,17,m2)`，或增加含 `(17,s)` 的 S。 | 一条目标行已足以阻断。第二条同表行或另一张表都不改变结果；混合表中任一限制性引用足以阻断。通过成功换绑形成的普通外键同理。 |
| 仅注册的兼容表无父外键，S 有 `(17,s),(18,b)`。按 `a` 删除 A。 | 可提交且 A 消失，按 A 取表行因父不存在失败，表级查询仍返回 `s`。B 行和定义可读。无外键的多行表也是原行全留。 |
| 若兼容表原有 `ON DELETE CASCADE`，且所有有目标数据的表均为级联外键，无其它阻断。按 `a` 删除 A。 | 依赖租户实际约束的成功路径，数据库删 A 与目标行，B 行和定义保留。若另有普通外键目标行挡住删除，则整体失败，不能看到部分级联提交。若另有无外键的目标行，父仍可删除，但无外键的行保留。 |
| 保留 S 的 `(17,s)`，将 A 正常审批为 200；分别按任一 ID 用同一个合法 A1 请求修改或删除。 | 两者均在写入前因状态失败，A 保持审批后的资料和原 S 行。审批真实路径见 `WorkingCapitalLoanApiResource.java:323–335`、`WorkingCapitalLoanWritePlatformServiceImpl.java:144–159,197–205`、`WorkingCapitalLoanLifecycleStateMachine.java:36–43,100–109`。 |

## 前提

以上按独立、事务性请求和已生效的数据库约束推导，未连接租户实测方言、DDL、异常 HTTP 状态、租户特有的表定义或触发器。常规成功样例排除已有其他限制引用，例如发起人映射另有独立的 `RESTRICT` 外键（`0005_wc_loan_originator_mapping.xml:96–98`）。相同 ID 的并行状态转换未实测；贷款实体有 `@Version`（`WorkingCapitalLoan.java:62–63`）。已提交申请原有的活跃客户、产品、日期和可计算还款计划等既有校验仍是修改样例的前提。
