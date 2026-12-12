# PR-4885-R02 冻结后历史对照

**conditional · 选项 2 · `AccountSuccessBooked`。** 同轮中，健康账户先完成应计及借贷分录刷新，另一账户随后因所在分支的结账限制失败。旧实现报告作业失败，健康账户本轮应计和分录随整轮回滚。历史样本要求保留健康账户的结果。

五个原违例的首条反例均为账户 1 的 `accountFlush` 故障，`poison=true`。账户 2 尝试保存时亦被中止，未完成分录。这与盲审指出的证据缺口一致。补充观察沿用冻结模型的初态和转移，要求原断言 `AccountSuccessBooked` 为假。TLC 的 17 状态轨迹中，状态 9–10 显示账户 1 的两条分录写入并通过刷新，状态 14–15 显示账户 2 已保存应计、在会计结账检查处失败且成为唯一失败户，状态 17 显示作业报告失败，已提交账本只剩期初记录。该轨迹使用 `poison=false`。[原反例](evidence/AccountSuccessBooked/trace.json) · [补充轨迹](observer/trace.json)

修复前，`SavingsAccountRepository.findAccrualData` 按 ID 返回符合条件的账户（92–112 行）。两个有非零应计的活跃定期应计账户可以属于不同分支，较小 ID 的账户先处理，只有另一分支的结账日期覆盖本期入账日。`AccrualBasedAccountingProcessorForSavings` 按分支读取结账，并在入账前检查（45–60 行），`AccountingProcessorHelperImpl.checkForBranchClosures` 对该条件抛出运行时异常（602–615 行）。`SavingsAccrualWritePlatformServiceImpl` 批量入口以默认事务传播加入 tasklet 步骤事务，账户刷新后调用同事务会计服务（70–74、192–204 行）。会计服务在返回前刷新分录（`JournalEntryWritePlatformServiceImpl` 448–464 行）。结账异常穿过事务代理，给共同事务标记回滚，批量循环捕获后继续并最终抛出聚合错误。该路径已有运行时异常触发回滚，纯计算异常仍有盲审记录的 Batch 受检异常语义前提。

对照版本在批量入口为每户使用 `PROPAGATION_REQUIRES_NEW`，健康户的提交独立于后续结账失败，失败户的写入回滚，循环仍聚合错误并报告作业失败（对照服务 75–80、98–114 行）。这是冻结模型的抽象见证及修复前后源码对照。未运行真实作业。模型预设应计金额、分支结账故障与修复时机，并以已提交分录计算共享科目净额。真实重跑还要求解除结账限制、维持同一处理窗口，并确保窗口内有效应计的余额派生字段齐全。盲审记录了缺失字段可使计算在查重前失败，原模型没有覆盖该路径。见证成立所需的期初旧应计可由余额重算补齐派生字段。

| 其他原违例 | 归因 | 依据 |
| --- | --- | --- |
| `AccountSuccessAccrued` | `same_case` | 健康户刷新保存的应计与分录在同一事务内一起回滚。 |
| `AccountSuccessLedgerOnly` | `same_case` | 健康户分录回滚后，共享科目的已提交净额缺少其本期增量。 |
| `AccountRecoveryOnlyMissing` | `same_case` | 整轮回滚使健康户没有可供查重的本期有效应计。能够重跑时，两户在模型中都会重建；原断言的 `built` 只观察到构造，真实重跑仍有上述前提。 |
| `AccountSuccessProgress` | `unresolved` | 源码在修复前后都将起算日写入进度。原断言要求推进到期末，该口径尚待确认，独立于按账户隔离事务的变化。 |
