# E3-05 · FINERACT-2869 历史对照

**`insufficient`。** 冻结的 `CheckSilent` 捕捉到截点后静默账户少计应计利息，但反例缺少实际缺陷所需的正期初承接和到期入账调用。`PR-1933-R02` 是确定规则，`option` 为 `0`。本包的补丁对照来自源码核查。

- **原反例。** `evidence/CheckSilent/trace.json` 第 3 状态为 `quiet` 的第一次 `C(8)`。旧存款 10,000 分，已有模型入账 50 分，截点为第 6 日。限制侧读取 1 条入账流水，计息资金行数为 0，承接值为 0，应计为 0 分。全量模型应计为 80 分，旧入账金额两侧均保留 50 分。`CheckSilent` 的逐日应计比较失败。`Model.tla` 25–30、117–124、155–182、287–294、459–464 表明 `quiet` 只有两次同日 `calculate`，计息窗口为空时从零本金计算，且不会请求入账，待入账期也未到期。冻结模型没有 DTO 结息分支，观察筛选无法补出该前提。实体生产路径中的单笔存款跨区间裁剪也可能产生零息，故迹中的 50/80 分不能用于确认生产金额。参见 `SavingsAccountTransactionDetailsForPostingPeriod.java` 95–130 与 `PostingPeriod.java` 110–125。
- **历史因果。** 批处理读取在限制模式下按最近入账日（含当日）加载，且要求截点最晚为昨日。`SavingsAccountAssembler.assembleSavings` 从有效入账行取得运行余额并保存该行作为上笔交易，再从 DTO 列表剔除它。静默账户可因此进入一个无剩余流水、但有正运行余额的 DTO。`SavingsSchedularInterestPoster` 84–93 经写服务 681–704 调用 DTO 入账。`SavingsAccountInterestPostingServiceImpl` 65–74 从截点起算，276–290、462–472 用保留的上笔交易和截点运行余额建立期初。配置须生成待处理的入账区间，账户须走普通计息分支且适用正利率、余额门槛与舍入得到正息。
- **修复差异。** 修复前 DTO `appendPostingPeriodIfAny` 201–225 收到空交易表直接返回期初余额，未把期间加入 `allPostingPeriods`。入账循环只遍历返回期间，有截止日条件，因此到期期间可无新入账行。`change.diff` 及变更后同文件 211–234、329–349 显示普通分支允许以非零期初和空表创建期间，`PostingPeriod.createFromDTO` 214–235 生成覆盖该区间的日终余额，后续入账循环据到期日和利息金额新增流水。透支拆分分支继续跳过空表。冻结案例里的实体 `calculateInterest` 走 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java` 509–531 的 `account.calculateInterestUsing`，与该补丁是两条路径。

| 原违例 | 归因 |
| --- | --- |
| `CheckSilent` | `unresolved`。静默应计异常有迹，正期初下跳过到期入账缺证。 |
| `CheckCutoff` | `unresolved`。同一 `quiet` 状态的本金和累计被截断，与 DTO 保留正期初后跳过期间的机制有别。 |
| `CheckSameDay`、`CheckConcurrency` | `unresolved`。先存后取或者两个成功提交仍发生截点金额差，迹中有新交易。冻结并发只枚举串行提交顺序。 |
| `CheckGrace`、`CheckTax` | `unresolved`。回溯操作致期间重算，分别涉及前一日余额缺失和税额更正。即便 `revisedTax` 观测到期初 11,000 分且加载窗口原无资金行，该请求仍会新增存款后再计算。 |
| `CheckOrdinaryFee`、`CheckFreeFee` | `unresolved`。期末摘要漏扣普通提款费，免费额度用尽后的手续费脱离限制窗口与会计桥，均为其他记账差异。 |
| `CheckWaive` | `unresolved`。具体轨迹中冲正旧 50 分依赖未经证实的旧入账额，减免后的本金摘要丢失仍可独立发生。 |
| `CheckOD` | `unresolved`。反例涉及负本金和已有透支利息，补丁保留透支拆分空表规则。 |
| `CheckOldReversal`、`CheckReverse` | `unresolved`。已冲正或新冲正状态下丢失仍有效的旧本金，未观测正期初的 DTO 到期入账。 |

`CheckEmptyCut` 的原窗口为空探针未命中。实体窗口保留截点入账行，DTO 裁剪后可以为空。探针不能证明实际批处理必有流水。各类 `Unreached*` 为可达性探针，其断言失败表示触发状态存在。`CheckNew`、`CheckDate`、`CheckFunds` 在原证据中通过。
