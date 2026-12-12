# E3-07 历史对照

**判定 settled（选项 0）。** 命中原断言 `CheckRestrictedDeposit`，一项历史缺陷。历史要求是截止模式下允许的补录成功后，生效日及以后已有的相关应计必须立即冲销。[历史案例](../../../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md) · [确定规则](rule.json)

- 原首反例以 `noPivot` 在业务第 4 日补录第 1 日存款，交易成功，但原应计仍有效。盲审指出逐日模式的原始单笔存款跨期时，源码的截段余额可能为零，首反例预置的逐日应计不能按该历史生成。[原反例](evidence/CheckRestrictedDeposit/trace.json) · [盲审](REVIEW.md)
- 补充观察使用 `strict`。最近付息日和截止日均为第 3 日。先于第 4 日存款 100 分并运行第 4 日应计作业，随后补录第 3 日存款 100 分。交易在截止日成功，同账户原第 3 日和第 4 日应计仍有效。观察谓词要求原断言为假，沿用冻结模型的 `Init`、`Next` 与 `TypeOK`。轨迹仍含模型预置应计，观察到的作业没有生成那些旧行。[观察谓词](observer/Observer.tla) · [轨迹](observer/trace.json)
- 源码可独立建立触发所需的第 3 日正应计。可先手工付息零额以建立第 3 日截止点，再于第 3 日存款 1,000 分、第 4 日存款 100 分。日余额刷新将第 3 日存款覆盖期截为单日，随后作业对完整落入该日的记录计入本金。在活跃且可用的应计制账户、正利率、满足起息金额与分位舍入、总账未关账且全局规则允许补录一天的条件下，作业可保存正应计。截止查询包含边界当天，校验仅拒绝严格早于截止日的交易。修复前受限分支只追加存取款，之后的余额刷新也不会冲销应计。修复把冲销调用提到分支之外，由原有例程遍历已装载的受限流水并标记生效日及以后的应计，写出服务保存该批流水。核对了 `SavingsAccount` 832–845、902–947、1040–1065、3611–3630，`SavingsAccountTransactionRepository` 44–47，`SavingsAccrualWritePlatformServiceImpl` 117–125、138–173、185–215，`PostingPeriod` 110–130，`SavingsAccountPostInterestServiceImpl` 77–105、181–187 和 `SavingsAccountDomainServiceJpa` 226–252。[补丁](https://github.com/apache/fineract/commit/b44586f89b1fb51cbbd42cee44448a61cd5315fb)
- `CheckRestrictedWithdrawal` 命中同一存取款分支遗漏，合并计数。`CheckRecomputedDays` 是独立的后续作业观察。源码支持旧有效行阻塞同日补记，首轨迹的预置历史仍有限制。`CheckCustomer` 指向严格切片遗漏早期本金，补丁不改该计算。`CheckAdvanceTotal`、`CheckAccrualTotal`、`CheckLedgerTotal` 的首反例用业务当日存款，指向平均余额滚动期间重复累计及其总账影响。四类差异留待另行验证。[冻结检查结果](evidence/results.json)

结论覆盖串行交易的即时应计状态。补丁对照采用生产源码阅读，真实服务、总账提交和后续重算均未执行。
