# E3-07 历史对照

**结论为 `settled`。** 确定规则 PR-4904-R01 的原断言 `RestrictedReversal` 命中。一次受限补存成功后，同一账户原先有效的同日及后续应计仍有效。按 E3-07 计一次。

原断言的首例 `evidence/RestrictedReversal/trace.json` 在业务日 1 同日补存，当时没有最近付息日。补充的只读观察 `observer/trace.json` 第 10 状态同时满足原断言为假、已有最近付息日和实际跨日补存。业务日和最近付息日 P 均为 3，放宽 N 为 1，补存生效日 D 为 2，恰在允许边界 P−N，金额为 50000 分。提交结果为 `ok`，新存款记录 ID 6 已入账。日期 2 的原应计 ID 2（100 分）和日期 3 的原应计 ID 5（200 分）保留原 ID、日期、金额及 `reversed=false`。模型的普通付息重报另有记录。TLC 以退出码 12 报出该观察谓词违例。

## 源码对照

- 修复前，`SavingsAccountWritePlatformServiceJpaRepositoryImpl.deposit` 第 290–325 行读取受限开关、装载账户、验证生效日并调用存款领域逻辑。`SavingsAccountTransactionDataValidator.validateTransactionWithPivotDate` 第 92–108 行先做独立的全局日期检查，再拒绝早于 P−N 的交易。`SavingsAccount.validatePivotDateTransaction` 第 931–948 行也接受等日。P 可以由先前的手工付息产生，见写服务第 566–605、641–669 行。
- `SavingsAccountAssembler.loadTransactionsToSavingsAccount` 第 354–389 行装载截止日及之后的当前账户交易，仓储查询 `SavingsAccountTransactionRepository.findTransactionsAfterPivotDate` 第 44–47 行使用 `>=`。旧应计已在待处理集合中。修复前 `SavingsAccount.deposit` 第 912–917 行在受限模式直接追加交易，跳过冲销调用。随后领域服务第 233–252 行处理普通付息并保存新存款、受限交易集合及账户。普通付息的更正处理选择普通付息或透支付息行，见 `SavingsAccountPostInterestServiceImpl` 第 77–120 行。原应计可用账户 ID 和交易 ID 回读其冲销标记，见 `SavingsAccountTransactionReadServiceImpl` 第 83–90 行及 `SavingsAccountTransactionsMapper` 第 90、138 行。
- `change.diff` 和 `control/` 中的对照文件一致。修复后 `SavingsAccount.deposit` 第 912 行及 `withdraw` 第 1062 行在选择存款或取款的交易集合前调用已有的冲销方法。第 3613–3632 行使用实际受限标志选取已加载的集合，逐条标记日期 ≥ D 的应计。该调用位置解释两个旧行在相同输入下应发生的状态变化。

轨迹和对照差异来自冻结模型和源码。金额、记录编号、普通付息重报明细与提交结果是模型值。源码路径以普通活跃储蓄账户、同账户已有有效应计、全局日期许可、相关期间未关账及正常保存为前提。包内未运行服务、真实事务或修复后的应计作业。作业查询绑定也未实测。主现象的观察点是存款完成时，已有应计是该现象的前提。

## 其余原断言违例

| 原断言 | 归因 | 依据 |
| --- | --- | --- |
| `ExactMirror` | `same_case` | 旧应计未被标记，桥接未发送冲销，原分录未获抵销。这是同一缺陷的会计伴随观察。 |
| `RestrictedRecomputed` | `same_case` | 无 P 的同日场景下，旧 100 分仍有效，下次作业的同日守卫挡住替换。 |
| `RestrictedRecomputedPivot` | `same_case` | 有 P 的跨日场景下，旧日期 3 的 200 分仍占用该日。两项重算反例均属后续作业观察，单独记录现象。 |
| `CustomerBalance` | `unresolved` | 硬截止日装载遗漏截止日前本金，余额少 110000 分。需要另行归因。 |
| `TotalInterest` | `unresolved` | 平均法在全历史模式保留旧区间应计并新增重叠区间应计，累计 200 分，预期 100 分。 |
| `TotalGL` | `unresolved` | 上述重叠应计在固定科目上产生累计净额差。当前科目判据对跨映射历史需要另查。 |
| `CropInterest` | `unresolved` | 全历史场景已标记旧应计，后续日余额计算的裁剪分支漏计补存本金。 |
| `SpanInterest` | `unresolved` | 全历史场景已标记旧应计，推进业务日后作业漏计超出已存余额段的持续本金。 |
| `EnumInterest` | `false_positive` | 周年月的首笔应计诊断缺少已有有效应计及受限补录两个历史前提。作为 E3-07 归因会误报。 |
