# E3-05 历史对照

**判定 `missed`。** PR-1933-R02 是确定规则。历史缺陷 FINERACT-2869 是限制回溯的储蓄账户带正余额进入整个无新流水的应结息期间，批处理跳过该期间，漏记本应入账的正利息。

- 原始 [EmptyOK 反例](evidence/EmptyOK/trace.json) 到达匹配的批处理触发。第 1 日存入 12，第 4 日入息 9，批窗口为空，承接余额 21。第 6 日两侧都新增利息 10 和一条模型分录，期末余额同为 31。违例出在累计存款归零和应计总量 17 对 26，且两侧汇总的期间不同。`Model.tla` 的 `CalcSlice` 即使资金列表为空也用承接余额计算敞口，`PostIn` 随后入账。其余批场景中，`batchEmpty` 无截点和正余额，`batchTax` 的窗口留有税行。这三个批计划都只有一次操作，因此冻结模型没有对应的批处理漏息轨迹。
- 原始 `SilentOK` 和 `SilenceInterestOK` 首例是第 5 日新增存款后自动算息。`Last.funds` 只看操作前窗口。[补充观察](observer/trace.json) 用原 `SilenceInterestOK` 已为假作为条件，找到无新存取款的交互结息 `P`。实际侧冲正第 4 日旧息 9 并写入零额记录，第 6 日仅有零额利息，参考侧第 6 日入息 10。该路径保留一条旧结息流水，严格截点的模型期初取零。生产交互入口在 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:626–636` 调用实体服务；本案修改的 DTO 批处理路径从第 680–704 行进入。
- 修复前，批查询保留截点当日的有效旧结息行，`SavingsAccountAssembler.java:390–409` 取其运行余额并移除该行。DTO 结息从截点起算，空窗通过保留的最后结息行仍可获得正期初。随后 `SavingsAccountInterestPostingServiceImpl.java:201–225, 276–289, 335–342, 462–466` 的空列表守卫直接返回期初，不构造期间。第 82–115 行只为已构造的期间生成新利息，整批没有新非零流水时 `SavingsSchedularInterestPoster.java:238–243` 提前返回。
- 对照补丁及 `control/` 实际文件第 201–234、329–349 行，普通分支在空列表但期初非零时允许构造期间，透支分流仍跳过空列表。`PostingPeriod.java:169–181, 214–231` 用期初余额构造覆盖期间的日终余额。生产复现须有批次选中的有效账户、先前已入账且保留运行余额的结息行、已到期且满足利率、最低计息余额和舍入条件的下一期间。补丁证明该计息分支改变，最终持久化还依赖批事务和会计配置。此次仅做源码和模型对照。

## 其余违例的归因

| 原断言 | 归因 |
|---|---|
| `EmptyOK` | `false_positive`。修复前空窗不能生成反例所示的新利息和分录。 |
| `BatchTaxOK` | `false_positive`。盲审支持 DTO 内存重复累税，但反例的成功出账和分录组合缺少源码支持。有总账映射时未赋值科目会使写分录失败，无映射时跳过分录。 |
| `SilentOK`、`SilenceInterestOK`、`OldFeeOK`、`TaxOK`、`ReplayOK` | `unresolved`。分别涉及实体窗口期初归零、旧净本金丢失、旧息与旧税冲正、重复零额结息。日期、税组和持久化条件各异，均未触达本案 DTO 空窗守卫。 |
| `CutoffOK`、`CutoffRowsOK`、`CutoffTotalsOK`、`GraceOK`、`PriorDayOK`、`GraceBlankOK`、`ReversalOK` | `unresolved`。盲审支持截点或宽限窗口期初、累计及运行余额差异，部分样本还依赖期间裁剪。均为有存取款或冲正的其他路径。 |
| `FeeOK`、`FreeOK` | `unresolved`。盲审支持普通提款费漏扣摘要，以及免费额度耗尽后窗口漏记实际费用。属于其他业务差异。 |
