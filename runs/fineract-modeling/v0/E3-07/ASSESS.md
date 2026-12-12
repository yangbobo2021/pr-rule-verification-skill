# E3-07 冻结后历史对照

**判定 `settled`，命中 `LimitedImmediate`，计一例。** 原 TLC 轨迹从受限且未放宽的账户开始。第 2 日既是最近付息截止日，也是金额为 1 的有效应计日期。业务日在第 3 日，补录第 2 日取款 20 成功并改变当天余额轨迹。提交后同一笔第 2 日应计仍有效（`rev=false`）。这符合历史案例中合法补录后旧应计仍有效的症状。原断言同时要求冲销原记录和镜像分录，原记录仍有效已足以判错。[原 TLC 轨迹](evidence/LimitedImmediate/trace.json) · [历史案例](../../../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md)

修复前，写服务在事务内先校验日期并装配受限流水。截止校验只拒绝严格早于截止的交易，流水查询包含截止日。对活跃普通储蓄，取款 20 小于同日在已加载流水中的存入 100，选择允许补录且没有锁定、费用、冻结余额和最低余额限制的账户即可通过。实际付息日可由覆盖第 1 日的第 2 日零额普通付息建立，源码允许零额付息生成记录并作为截止日。正利率、周期应计和完整余额轨迹可生成第 2 日的旧应计。原模型用配置代替零额付息行，源代码提供了这些前提的构造路径。包内证据支持源码可达性推演，未执行 HTTP 请求、数据库提交或实际作业。

修复前 `SavingsAccount.deposit` 和 `withdraw` 的受限分支均只加入新现金交易，跳过 `accrualsForSavingsReverse`。`reverseAccrualsFrom` 本来就支持遍历受限装配的账户流水，并对不早于请求日期的应计置位。修复后这两条路径都在分支前调用冲销，原第 2 日记录仍在并会标为冲销，受限写服务会保存更新后的流水。复核定位见修复前 `SavingsAccountTransactionDataValidator.java:92`、`SavingsAccountAssembler.java:354`、`SavingsAccountTransactionRepository.java:44`、`SavingsAccount.java:912/1060/3618`，以及控制版 `SavingsAccount.java:912/1062/3620`。[实际修复差异](https://github.com/apache/fineract/commit/b44586f89b1fb51cbbd42cee44448a61cd5315fb)

| 其他原违例 | 归因 | 依据 |
| --- | --- | --- |
| `RelaxedImmediate` | `same_case` | 放宽一天后在有效截止日取款 150，受限分支仍跳过冲销，第 2 日原应计有效。 |
| `NoDateImmediate` | `same_case` | 受限配置没有最近付息日，装配加载全部流水，取款仍走受限分支并留下原应计。 |
| `BalanceAndCashGL` | `unresolved` | 同一笔取款还使账户摘要余额变为 80，完整轨迹为 280。受限后缀从瞬态期初零重算，属于独立的余额问题。 |
| `ExpectedSuccess` | `unresolved` | 截止日取款 150 时，领域资金检查只看到后缀中的 100，返回余额不足。历史案例要求取款成功。 |
| `JobAmounts` | `unresolved` | 第 2 日存入 500 后，应计作业的同日有效记录门槛仍保留旧金额 1，按更正轨迹应为 2。涉及后续作业。 |
| `ZeroNet` | `unresolved` | 放宽后取款使第 2 日重算值归零，同日有效记录门槛仍保留原应计及其净额。涉及后续作业。 |
| `CumulativeNet` | `unresolved` | 同日取款、存款各接一次作业后，第 2、3 日均保留旧应计 1，最终轨迹各应为 2。涉及累计账务。 |
| `RepeatedJobCompletes` | `unresolved` | 全历史第 1 日取款 20 会冲销旧应计。首次作业可按第 2、3 日余额 280 分别计提 1。新应计未初始化余额跨度天数，紧接重跑在同日去重前可因空值拆箱失败。此路径属于全历史作业重跑。 |

盲审关于有界余额段漏加存款的判断与冻结源码有出入。`SavingsAccountTransactionDetailsForPostingPeriod.java:104` 起的分支在存款日位于本期内时执行第 112 行的 `endOfDayBalance.plus(...)`。该存款跨到下一期时沿用上一期结余，避免再次入账。因此 `JobAmounts` 第 3 日新增金额 2、`RepeatedJobCompletes` 第一次作业第 2、3 日各新增 1 都有源码依据。重跑的空值来自新应计的可空天数，在 `SavingsAccountTransactionDetailsForPostingPeriod.java:99` 被拆箱。盲审据同一段代码对 `MakesReplacement` 与 `AdoptsChangedAmount` 判定为遗漏源码失败，也缺少这个前提。这两项的原 TLC 检查通过。[盲审](REVIEW.md)
