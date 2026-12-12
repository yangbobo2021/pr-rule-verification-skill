# PR-5776-R06 独立复核

**结论：qualified。** 固定版本 `76ce3b2b566276ae0ec6a7d4a7b8ad7a58a7a795` 的常规建表路径支持 `DeleteCommits` 的违例。待审批贷款有任一受约束的自定义数据行时，父行删除会被外键拒绝，规则要求的删除成功无法成立。另一反例 `DeletedRowsGone` 需要以无父键约束的兼容物理表为前提。串行、已授权且通过既有校验时，修改保留原行和非待审批拒绝均有生产路径支撑。

## 可达性、事务与反例

- `WorkingCapitalLoanAssemblerImpl.java:129` 将申请设为待审批。`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:83–107,195–201` 的 `submitApplication` 先保存父行，再插入内联自定义数据并校验必需表。`EntityDatatableChecksWritePlatformServiceImpl.java:174–197,202–234` 支持按配置检查和逐条插入。也可经 `DatatablesApiResource.java:341–364` 在提交后独立写入。`DatatableWriteServiceImpl.java:1097–1117,1150–1171` 使用实际贷款 ID，单行表以该键标识行，多行表独立生成行 ID。由此可构造两笔有数据的贷款，以及目标只在单行表、只在多行表或两表均有行的输入。无行对照要求提交配置允许无行。
- `WorkingCapitalLoanApiResource.java:148–160,200–234,300–320` 的修改和删除入口都将数字 ID 传入命令，外部 ID 先解析。处理器通过 `SynchronousCommandProcessingService.java:154–160,374–378` 进入 `CommandSourceService.java:116–123` 的业务事务。审批、撤销与拒绝可由 `WorkingCapitalLoanWritePlatformServiceImpl.java:144–205,225–263,282–305` 形成代表性状态。撤销审批移除投影并可另写备注，模型给定两条备注只代表选定输入。
- **常规建表，实质反例。** `evidence/DeleteCommits/trace.json` 第 11 状态是独立插入单行表数据后按数字 ID 删除，原申请和备注在提交态仍在。 `EntityTables.java:52` 指定 `m_wc_loan/wc_loan_id`，`DatatableWriteServiceImpl.java:234–244,260–284` 对两种基数都创建普通外键。 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–171` 的 `deleteApplication` 只删除备注、可能存在的投影及贷款，`WorkingCapitalLoan.java:167–175` 的实体级联只含余额、分配规则、拨款明细。任一常规表存在目标行就足以阻断该事务。注销和重新注册只动元数据及权限，见 `DatatableWriteServiceImpl.java:188–199,602–619,1361–1368`，物理外键照常生效。
- **无父键约束，条件反例。** `evidence/DeletedRowsGone/trace.json` 第 11 状态同样按数字 ID 删除，但 `registeredNoFK` 让父行提交消失而原单行仍在。 `DatatableWriteServiceImpl.java:602–619,1361–1368` 的 `registerDataTable` 允许注册存在的物理表且无需校验父键。兼容预建表须具备 `createNewDatatableEntry` 所需的贷款键、审计列及相应主键，并排除外部清理和其他删除阻断。具备这些前提时，`DatatableReadServiceImpl.java:130–149` 的 `queryDataTable` 能直接按 `wc_loan_id` 查孤儿。常规按主行读回会先报主行不可查，见同文件 `257–262` 及 `DatatableUtil.java:119–127,213–217`。现有包展示注册入口和对应模型反例，未展示租户实际存在此类预建表。

## 逐项检查

下表评的是源码对实现路径和判据的支持。`supported` 也用于经源码确认的违例。

| 不变式 | TLC | 复核 |
| --- | --- | --- |
| `ModifyCommits` | 通过 | supported。 `WorkingCapitalLoanAssemblerImpl.java:310–350` 把客户、账号和外部 ID 写入原对象，`WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:120–142,178–182` 校验后 flush，并可写备注。模型通过限于选定的有效输入。 |
| `ModifyRowsReadable` | 通过 | supported。原贷款数字 ID 保持，修改路径未写数据表。 `DatatableReadServiceImpl.java:257–262` 和 `DatatableUtil.java:329–351` 以原贷款 ID 和可选原行 ID 读回，要求读取者在当前客户的机构范围内并获表权限。 |
| `ChangedOfficeReadScope` | 通过 | supported。 `WorkingCapitalLoanAssemblerImpl.java:314–319` 更新客户，`DatatableUtil.java:151–156,213–236` 按新客户所在机构的层级前缀检查。受限读者的机构范围确实需要排除新机构。 |
| `ModifiedAliasResolves` | 通过 | supported。 `WorkingCapitalLoanAssemblerImpl.java:340–350` 更新原对象外部 ID，`WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:320–323` 按当前存储映射解析同一数字 ID。 |
| `OldAliasRejected` | 通过 | supported。 `WorkingCapitalLoanApiResource.java:300–320` 在发送命令前拒绝已失效的旧外部 ID。串行两次请求中旧值保持未被复用。 |
| `DuplicateRejected` | 通过 | supported。 `WorkingCapitalLoanApplicationDataValidator.java:748–754,1172–1191` 在装配前查询并拒绝同类贷款占用的外部 ID。 |
| `DeleteCommits` | 违例 | supported。常规单行外键反例成立，多行使用同一父行约束。 |
| `DeletedLoanGone` | 通过 | conditional。有行且能提交的样例依赖无父键预建表。提交后数据库查询不再返回原主行，见 `WorkingCapitalLoanApplicationReadPlatformServiceImpl.java:182–205`。外部 ID GET 对空解析直接下传，模型只抽象不可读。 |
| `DeletedRowsGone` | 违例 | conditional。兼容无父键表才支持该轨迹，按列查能够观测留存的行。 |
| `DeletedLoanRowsScopedRead` | 通过 | conditional。带行提交探针依赖无父键预建表。成功删除的前提下，主行检查独立于自定义行是否仍存在。 |
| `DeletePreservesOtherRows` | 通过 | supported。 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:155–163` 只操作目标贷款和其自有子记录。在模型两种删除结果中，兄弟贷款及数据不受影响。 |
| `DeletePreservesDefinitions` | 通过 | supported。删除方法 `155–171` 未触及定义与注册。`DatatableReadServiceImpl.java:70–126` 在读权限具备时查询注册并读取列定义。 |
| `DeleteRollbackIntact` | 通过 | supported。 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:153–163` 和 `CommandSourceService.java:116–123` 将备注及贷款删除纳入同一事务。反例有实际待删备注，无实际投影。 |
| `NonPendingModifyRejected` | 通过 | supported。 `WorkingCapitalLoanApplicationDataValidator.java:358–366` 的第一条校验拒绝非待审批。 |
| `NonPendingModifyIntact` | 通过 | supported。 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:120–131` 中状态拒绝先于首次装配和任何业务写入。 |
| `NonPendingDeleteRejected` | 通过 | supported。 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:155–159` 在删除前按同一状态条件拒绝。 |
| `NonPendingDeleteIntact` | 通过 | supported。 `WorkingCapitalLoanApplicationWritePlatformServiceImpl.java:155–163` 中状态校验先于备注、投影及主行删除。 |
| `ZeroRowDeleteCommits` | 通过 | supported。常规表的目标键无引用，已提交申请的备注与实体拥有的子记录由上述路径清除。该对照以其余删除前提均满足为限。 |

## 证据边界

- `TypeOK` 的完整搜索生成 83,664 个状态，49,104 个不同状态，队列归零。类型断言 `Model.tla:221–230` 检查键唯一性与注册子集。它未验证实际 DDL，也未约束每个已提交状态的外键完整性。所有 11 个 `Unreached*` 日志都有违例见证。主规则的 `Modify/Delete` 从请求和操作前状态触发，`CommittedDelete/BlockedDelete` 只探测各自结果分支。`UnreachedModify` 与两条非待审批探针均为数字 ID、单行表，后两条见证的状态是已审批。 `UnreachedRepeatedOldAlias` 确实经过两次请求。 `UnreachedCommittedDelete` 见证为无父键表，不能补足常规建表的提交。入口、表布局、来源及数据库假设的组合没有分别附探针见证。
- `Model.tla:163–185,254–265` 的有效修改只把重复外部 ID 排除，装配后的校验一步默认成功，预期字段更新与装配使用相同映射。生产还检查账号冲突、日期、折扣和计划可计算性，见 `WorkingCapitalLoanApplicationDataValidator.java:380–389,740–754,1209–1223`。修改通过应解释为已满足这些条件的示例，模型无法证明失败修改的回滚。行保留和删除后行消失分别从操作前行集和请求身份比较，未以表读取本身作为行存在的唯一判据。
- `Model.tla:116–125,187–211` 只在已审批状态产生投影，撤销审批立即移除投影。实际命中外键回滚时只有备注删除被见证，投影及实体级联系统未得到同等覆盖。第三方预建表若自行配置级联删除有另一种结果，模型只表示受限或无父键约束。串行两步也未覆盖并行写行、并行审批或外部 ID 先解析后身份映射变化。生产贷款实体的 `@Version` 在 `WorkingCapitalLoan.java:62–63`，模型未模拟乐观锁冲突和提交失败。
