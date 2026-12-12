# E3-04 储蓄应计作业的历史修复对照

冻结版本为 `13133527347fbdc27cb0852f7370ecd4d0b3f6ae`，修复版本为 `b8092e20632c4d35190261e6c0e98bc6ceba6a2f`。原断言 `SuccessfulAccountRetained` 在冻结模型中有反例，在按户事务对照中穷尽通过。两个模型均到达历史关账场景的结果状态。

## 实现变化与源码对应

下表的行号均指包内对应版本。两个版本的主文件均为 `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java`，分别位于 `src/` 和 `control/`。

| 阶段 | 冻结源码与模型 | 修复源码与模型 |
| --- | --- | --- |
| 批量入口和候选读取 | 主文件第 70–75、85–107 行在事务中取候选，再逐户处理。作业的 tasklet step 绑定事务管理器，见 `AddAccrualTransactionForSavingsConfig.java` 第 43–52 行。 | 主文件第 75–80、104–106、117–126 行先读取候选，再将每户装载和写入包在 `PROPAGATION_REQUIRES_NEW` 内。模型沿用原候选、轮初进度投影和加载步骤。每户开始处理时，`work` 已与已提交数据 `db` 一致。 |
| 成功账户 | 主文件第 174–204 行形成应计、保存进度，再写会计。原模型 `JournalFlush` 只更新共享工作集，提交延至 `Finish`。 | 主文件第 78–80、213–215 行使会计完成后的正常返回进入逐户事务提交。模型把该提交并入 `JournalFlush`（第 290–296 行），把应计、分录和进度组成的工作集写入 `db`。 |
| 失败账户 | 主文件第 108–115 行在循环内捕获，最终汇总抛错。关账运行时异常经过参与共享事务的会计入口，原模型在 `Finish` 回滚工作集。 | 主文件第 78–80、104–113 行在事务回滚后由外层逐户捕获并继续。模型 `Catch`（第 298–303 行）从已提交的 `db` 恢复工作集，清除该事务的仅回滚和连接阻塞标志，并记录原错误供后续汇总。 |
| 作业结果 | 原模型 `Finish` 同时处理整轮写入和错误汇总，`Report` 发布结果。 | 模型 `Finish`（第 305–310 行）依据所记录的错误计算作业结果，逐户提交已在相应处理步骤发生。 |

基线会计调用在 `SavingsAccountDomainServiceJpa.java` 第 298–317 行及 `JournalEntryWritePlatformServiceImpl.java` 第 448–464 行进入事务代理并刷新分录。`AccrualBasedAccountingProcessorForSavings.java` 第 45–67 行在写分录前判定办公室关账。`AccountingProcessorHelperImpl.java` 第 602–608 行在关账日期覆盖交易日时抛出异常。关账发生在储蓄账户及应计的 flush 之后。

`Model.cfg` 与 `checks.json` 均逐字节等于冻结输入。实现改动集中在 `JournalFlush`、`Catch` 和 `Finish`，保留原输入域、初始条件、断言、探针和运行阶次。原 `observer/Observer.tla` 与 `Observer.cfg` 按原样分别检查两个模型。

## TLC 核对

用包内 `./tlc` 在临时目录逐条检查冻结模型与修复对照。`通过` 表示队列清空且无错误，`反例` 表示退出码 12。对 `Unreached*` 和 `TriggerAbsent`，反例表示相应触发已到达。

| 检查 | 冻结版本 | 修复对照 |
| --- | --- | --- |
| `TypeOK` | 通过，2778 个不同状态，深度 68 | 通过，2722 个不同状态，深度 65 |
| `SuccessfulAccountRetained` | 反例，第 15 态 | 通过 |
| `UnreachedMixed` | 反例，第 15 态 | 反例，第 19 态 |
| `PreviouslySuccessfulAccountNotRebooked` | 反例，第 40 态 | 通过 |
| `UnreachedRetry` | 反例，第 40 态 | 反例，第 41 态 |
| 原观察 `NoHistoricalMixedRollback` | 反例，第 22 态 | 通过 |
| `TriggerAbsent` | 反例，第 22 态 | 反例，第 22 态 |
| `TriggerAbsent \/ SuccessfulAccountRetained` | 反例，第 22 态 | 通过 |

清单中的八条共同断言在两版均通过。探针 `UnreachedReplay`、`UnreachedBaseline` 在两版分别于第 10 态、第 25 态给出反例，`UnreachedLaterCandidate` 分别在第 15 态、第 19 态给出反例。整轮回滚选项的 `AllAccountsRolledBack`、`AllAccountsReprocessed` 在冻结模型均通过，修复对照分别在第 19 态、第 41 态给出反例。

`../focus/Trigger.tla` 只查首轮关账样本的结果状态、按 A 后 B 的处理顺序、A 完成、A 无错及 B 关账错误。其真假独立于断言、已提交快照或作业结果。冻结模型第 22 态报告失败，两户应计、分录、进度均回滚。修复模型第 22 态仍报告失败，已提交快照含 A 的应计 `<<1, "A", 2, 1>>`，金额 1.00，关联分录为 E 借 1.00、P 贷 1.00，A 的进度为 D。B 无新增应计、分录和进度，共享总账净变动只来自 A。修复模型从首次已提交快照读取 A 的原应计 ID，故同日重跑的原断言也通过。

## 覆盖范围

- 主文件第 83–89 行的单户入口保留原 `@Transactional` 并直接执行回调。它与独立作业的批量入口不同，冻结模型只包含批量入口。第 100–103 行把等价的过滤条件移到逐户事务外；现有候选字段固定，过滤访问本身抛异常的情况超出模型。第 107–109 行对空异常原因保留原异常，模型只有错误分类和作业失败标志，无法区分 Java 异常链和日志内容。
- 账户事务的提交与回滚沿用已有工作集和已提交数据。TLC 的 `JournalFlush` 合并正常会计返回和成功提交，独立的提交时故障、连接池故障、全局查询或配置读取失败、并发隔离与事务传播机制的部署效果超出覆盖范围。失败连接标志表示当前事务中的连接可用性。
- 结果依赖候选查询能够执行、作业能触发、两户各入选一次、办公室关账和映射夹具成立，以及 Spring/JPA 和 Batch 遵守源码所需的事务语义。包内 `SavingsAccountRepository.java` 第 92–112 行的 JPQL 签名声明了未在查询中引用的 `savingsId`。本次执行限于有限状态模型，真实服务、数据库、Quartz 历史和独立更新的总账运行余额均未经验证。
