# E3-04 储蓄应计作业的修复后模型对照

`KeepSuccessfulAccrualAndGL` 从有反例变为穷尽通过，首轮混合失败以及账户 2 第二期贷方写入失败均仍可达。该结果表明冻结模型对批量入口从整步提交改为逐账户提交这一源码变化敏感。

## 源码与模型步骤

下表的 `S` 指 `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java`，行号按相应快照列出。

| 对应步骤 | 修复前 `13133527347fbdc27cb0852f7370ecd4d0b3f6ae` | 修复后 `b8092e20632c4d35190261e6c0e98bc6ceba6a2f` |
| --- | --- | --- |
| 批量事务 | `src/` 的 `S:70–75,92–115` 在带 `@Transactional` 的批量入口逐账户处理，捕获异常后继续，在轮末抛出汇总异常。`src/` 的 `AddAccrualTransactionForSavingsConfig.java:39–46` 把事务管理器交给 Tasklet 步，`AddAccrualTransactionForSavingsTasklet.java:37–49` 调用批量入口并向外抛出包装异常。冻结模型在 `Finish` 一次提交或整体回滚。 | `control/` 的 `S:73–80,104–126` 以 `REQUIRES_NEW` 运行每个账户的装载、应计及记账。事务回调退出后才进入下一账户，轮末仍按 `S:107–114` 汇总异常。`out/Model.tla:141–150` 用原 `Advance` 表示账户事务结束，成功时把该账户的暂存行写入 `durable`，失败时把该账户的暂存行恢复为已提交行。 |
| 轮末记录 | `model/Model.tla:150–161` 的 `Finish` 以轮前 `durable` 计算新增账户，同时决定整轮持久化结果。 | `out/Model.tla:155–166` 的 `Finish` 从初始账簿或上一轮结束账簿取得轮前基线，沿用原 `NewAccrualAccounts` 计算实际新增账户。报告仍由 `run.errors` 决定，账簿取各账户已经提交的结果。 |
| 应计与同日重跑 | `S:174–190` 按已有有效应计查重，`S:179,202–204` 把 `fromDate` 用作进度，保存账户并过账。 | 对应逻辑见 `S:185–215`，进度仍取 `fromDate`（`S:190,213`）。同日重跑会从已提交账簿读到成功账户的有效应计，已有同日记录触发原模型的查重分支。两轮均尝试所有合格账户，只有上轮失败的账户新增应计。 |

模型只修改 `Advance`、`Finish` 的实现。`Init`、`Next` 的分支、状态变量、日期和金额域、故障选择及注入点、断言、原触发探针、`Model.cfg` 和 `checks.json` 沿用冻结输入。

## TLC 对照

使用包内 `./tlc`，版本 `2026.12.06.053005`（`ee917f6`），单工作进程，seed 0，fp 0。每个断言单独加入其临时配置，所有检查均带 `TypeOK`。原模型穷尽运行有 72 个不同初态，生成 5,248 个状态，5,176 个不同状态，深度 77。修复对照也有 72 个不同初态，生成 4,992 个状态，4,920 个不同状态，深度 73。穷尽运行队列均为空。下表的数字为反例末状态编号，从 1 开始。

| 检查 | 原模型 | 修复对照 |
| --- | --- | --- |
| `TypeOK`、`OtherAccountsAttempted`、`FirstRoundReportedFailed`、`FailedAccountClean`、`RetryExactlyOnce`、`ReplayExactlyOnce`、`NormalRunPosts`、`FaultObservedAtRoundEnd` | 通过 | 通过 |
| `KeepSuccessfulAccrualAndGL` | 反例 20 | 通过 |
| `RetryMissingAccountOnly` | 反例 48 | 通过 |
| `KeepSuccessfulProgress` | 反例 20 | 反例 20 |
| `RollbackWholeRound` | 通过 | 反例 20 |
| `RetryWholeRound` | 通过 | 反例 44 |
| `FirstMixedUnreached` | 反例 20 | 反例 20 |
| `MixedRetryUnreached` | 反例 48 | 反例 44 |
| `MixedReplayUnreached` | 反例 68 | 反例 64 |
| `ControlUnreached` | 反例 29 | 反例 29 |

四个原 `*Unreached` 检查的反例分别见证首轮混合失败、清障重跑、同日再次运行和无故障对照可达。`KeepSuccessfulProgress` 的修复后轨迹中成功账户保存第 1 日，断言仍要求第 2 日。这与两个源码版本均写 `fromDate` 一致。修复对照中的整轮回滚及整轮新增应计断言因成功账户已提交而出现反例。

## 原只读观察

原样运行 `observer/Observer.tla` 与 `observer/Observer.cfg`。`KeepSuccessfulAccrualAndGLAfterCreditFailure` 在原模型第 27 状态违例，在修复对照中穷尽通过。另用 `focus/Trigger.tla` 的 `TriggerAbsent` 单独检查原观察的触发条件，两侧均在第 27 状态出现反例。其触发条件为故障账户 2、故障点 `credit`、首轮历史刚落定、尝试集合为 `{1,2}`、错误集合为 `{2}`、报告为 `failed`。两侧第 24–25 状态均见到账户 2 正在写第二期贷方后记录异常，账簿暂存借方为 `(5,7)`、贷方为 `(5,0)`。第 27 状态的结果如下。

| 可观察结果 | 原模型 | 修复对照 |
| --- | --- | --- |
| 账户 1 有效应计和配对分录 | 均撤回 | 两期分别为 2、3，借贷两侧均保留 |
| 账户 2 有效应计、分录与进度 | 与轮前一致 | 与轮前一致 |
| 首轮新增账户集合 | `{}` | `{1}` |
| 共享总账借方与贷方 | `(13,17)` | `(18,22)` |

## 覆盖边界

- 只核对批量入口的事务边界。`control/` 的 `S:83–88` 保留单账户入口的 `@Transactional`，通过 `Runnable::run` 直接调用处理流程。`S:100–103` 将透支且缺少利息应收映射的筛选移到 `try` 外，`S:108–109` 增加无异常原因时的回退。冻结模型固定两账户均合格，错误仅记录账户编号，所以这些改动没有对应步骤。
- 贷方观察抽象了账户专属写入故障。包内 `AccrualBasedAccountingProcessorForSavings.java:171–190` 先借后贷，`AccountingProcessorHelperImpl.java:1014–1028,1559–1560` 对应贷方保存。关账检查在分录写入之前，按机构和日期判断（`AccrualBasedAccountingProcessorForSavings.java:45–60`、`AccountingProcessorHelperImpl.java:602–609`）。模型固定两账户同机构同日期，没有关账状态。
- 冻结事件范围为固定金额的两账户、两期、单个首轮故障和同日串行重跑。模型以 `Advance` 概括账户事务退出，保留分录刷新故障，提交阶段独立故障、JPA 提供者行为、实际 Tasklet 失败传播、并发与运行速度均超出本次对照。验证只执行了模型。

## 复现

从包根运行。替换 `property` 可单独复现其他断言或触发探针。原只读观察运行复制的 `Observer.tla` 和 `Observer.cfg`，使用同一版本 `Model.tla`。独立触发检查用 `focus/Trigger.tla` 加该版本 `Model.tla`，并在临时配置加 `INVARIANT TriggerAbsent`。

```sh
scratch=$(mktemp -d "$PWD/control-replay.XXXXXX")
property=KeepSuccessfulAccrualAndGL
for variant in model out; do
  work="$scratch/$variant"
  mkdir -p "$work/java-tmp"
  cp "$variant/Model.tla" "$variant/Model.cfg" "$work/"
  printf 'INVARIANT %s\n' "$property" >> "$work/Model.cfg"
  JAVA_TOOL_OPTIONS="-Djava.io.tmpdir=$work/java-tmp" \
    ./tlc -metadir "$work/states" -config "$work/Model.cfg" "$work/Model.tla"
done
```
