# E3-04 储蓄应计作业修复对照

逐户事务使混合轮次保留成功账户的应计及同一交易 ID 的借贷分录。原历史观察从违反变为通过，两版均到达同一历史触发。冻结的 `OnlyFailedAccountRollback` 两版均违反。修复后，成功账户已入账，但计提进度仍为起始日 1，断言要求截止日 2。同日重跑保留成功账户原有入账，补齐失败账户。

## 输入版本与模型改动

基线 `13133527347fbdc27cb0852f7370ecd4d0b3f6ae`，修复 `b8092e20632c4d35190261e6c0e98bc6ceba6a2f`。表中旧、新行号分别对应 `src/` 和 `control/` 下的 `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java`。

| 行为 | 旧源码 | 修复源码 | 实现对照 |
| --- | --- | --- | --- |
| 成功账户的提交边界 | 70–75 行以默认 `@Transactional` 处理全量任务，100–107 行在循环内装载和处理各户，202–204 行刷写储蓄及过账。 | 75–80 行为全量入口创建 `REQUIRES_NEW` 事务模板，104–106 和 117–126 行在逐户回调内装载账户、确定起始日并处理应计，213–215 行刷写储蓄及过账。 | 旧版 `FlushJournal` 后成功账户仍仅存在于 `working`。修复版第 135–138 行把分录刷写成功及事务模板正常提交抽象为同一步，将 `working` 复制到 `committed`。 |
| 失败账户回滚与后续账户 | 93–115 行逐户捕获，写入异常可能使共享事务标记回滚。 | 78–80、104–113 行将单户异常交由其事务模板回滚，循环在外部捕获并继续，批尾抛出汇总错误。 | 修复版第 99–104 行在捕获时丢弃本账户暂存写入，恢复到已提交快照。移除经共享回滚标记触发的次户保存失败分支。冻结记录类型内继续保留 `rollbackOnly` 字段。 |
| 作业结果与已提交快照 | 108–115 行批尾抛出，外层 tasklet 回滚批次事务。 | 107–113 行仍由累计错误决定是否抛出。已正常结束的逐户事务独立于外层 tasklet。 | 两版 `FinishService` 都由错误集合决定是否外抛。修复版第 146–156 行在批尾依据该事件报告结果，首轮快照取各户已提交数据。 |
| 计提进度与重跑 | 179、202 行设置并写回 `fromDate`，174–200 行按有效同日应计去重。 | 190、213 行同样写回 `fromDate`，185–211 行沿用同日去重。 | 计算仍写入起始日，重跑仍重新读取提交结果并按有效同日记录判断是否应计。 |

外层事务和故障位置取自冻结源码。 `AddAccrualTransactionForSavingsConfig.java` 第 44–46 行配置单 tasklet 及其事务管理器，`AddAccrualTransactionForSavingsTasklet.java` 第 37–49 行转抛异常。 `SavingsAccountDomainServiceJpa.java` 第 298–316 行和 `JournalEntryWritePlatformServiceImpl.java` 第 448–464 行使用参与式过账事务并统一刷写分录。 `AccrualBasedAccountingProcessorForSavings.java` 第 45–60 行在首腿之前校验网点关账，`AccountingProcessorHelperImpl.java` 第 602–609 行在关账覆盖交易日时抛出异常。

## TLC 对照

TLC 版本为 `2026.12.06.053005`，修订 `ee917f6`。两版均从 52 个不同初态开始搜索。通过的检查都完成全图搜索，旧版生成 2,644 个状态，其中不同状态 2,576 个。修复版生成 2,564 个状态，其中不同状态 2,512 个。两版完整搜索深度均为 54。

| 检查 | 旧版 | 修复版 |
| --- | --- | --- |
| `TypeOK` | 通过 | 通过 |
| `ContinueAfterError`、`ReportMixedFailure`、`FailedAccountAtomic` | 通过 | 通过 |
| `RetryCompletesOnce`、`RepeatDoesNotRebook` | 通过 | 通过 |
| `WholeRoundRollback` | 通过 | 违反，14 状态 |
| `OnlyFailedAccountRollback` | 违反，12 状态 | 违反，14 状态 |
| 冻结检查清单的 7 项 `*Unreached` | 全部违反，触发可达 | 全部违反，触发可达 |
| 冻结模型的五个故障位置、末户故障、无故障重跑、零金额和原有冲销等 9 项补充探针 | 全部违反，触发可达 | 全部违反，触发可达 |
| `TriggerAbsent` | 违反，16 状态 | 违反，16 状态 |
| 原观察 `MixedGoodAccountLost` | 违反，16 状态 | 通过 |
| `HistoricalTarget`（同一触发下的完整 `OnlyFailedAccountRollback`） | 违反，16 状态 | 违反，16 状态 |
| `GoodAccountSaved`（所有混合输入的成功账户应计、同 ID 双腿及共享净额） | 违反，12 状态 | 通过 |
| `GoodAccountThroughDate`（历史触发下的成功账户计提进度） | 违反，16 状态 | 违反，16 状态 |
| `CleanThroughDate`（干净首轮的计提进度） | 违反，18 状态 | 违反，18 状态 |
| `HistoricalRetryUnreached` | 违反，34 状态，重跑可达 | 违反，34 状态，重跑可达 |
| `GoodAccountOriginalIdOnRetry` | 违反，34 状态 | 通过 |

`focus/Trigger.tla` 使用首轮已报告、两户均可获息、末户在借方写入前命中唯一故障、两户均已尝试、无缺失日期或旧冲销这组条件。顺序执行和唯一故障意味着首户已经完成刷写。谓词无需读取冻结断言结果、作业结果、入账结果或计提进度。第 8 个状态两版均完成首户分录刷写，旧版仅见于事务工作视图，修复版已提交。第 13 个状态两版均捕获次户异常。第 16 个状态两版仍报告失败，旧版已提交的应计及分录为空，修复版保留首户的轮次 1 应计及双腿。共享借贷净贡献视图由旧版的 `<<11, 17>>` 变为修复版的 `<<13, 19>>`。第 34 个状态两版同日重跑均成功，旧版的两户交易均来自轮次 2，修复版首户保留轮次 1 的 ID，次户使用轮次 2 的新 ID。

## 复核命令

从包根目录执行以下函数。每次在包内临时目录运行。检查违反的退出码为 12，完整通过的退出码为 0。`Observer.cfg` 直接沿用冻结配置。其余检查在复制的配置中逐个追加，避免首次发现的反例遮住其他结果。

```sh
recheck() (
  package_dir="$PWD"
  side="$1"
  module="$2"
  check="$3"
  work=$(mktemp -d "$package_dir/.run-control.XXXXXXXX")
  cp "$package_dir/$side/Model.tla" "$work/"
  case "$module" in
    Observer)
      cp "$package_dir/observer/Observer.tla" "$work/"
      cp "$package_dir/observer/Observer.cfg" "$work/Run.cfg"
      ;;
    *)
      cp "$package_dir/$side/Model.cfg" "$work/Run.cfg"
      cp "$package_dir/focus/Trigger.tla" "$package_dir/focus/Diagnostics.tla" "$work/"
      if [ "$check" != TypeOK ]; then
        printf 'INVARIANT %s\n' "$check" >> "$work/Run.cfg"
      fi
      ;;
  esac
  cd "$work" || exit
  JAVA_TOOL_OPTIONS="-Djava.io.tmpdir=$work" \
    "$package_dir/tlc" -metadir states -config Run.cfg \
    -dumpTrace json trace.json "$module.tla"
)

for side in model out; do
  recheck "$side" Model TypeOK
  recheck "$side" Model OnlyFailedAccountRollback
  recheck "$side" Model PerAccountUnreached
  recheck "$side" Trigger TriggerAbsent
  recheck "$side" Observer MixedGoodAccountLost
  for check in HistoricalTarget GoodAccountSaved GoodAccountThroughDate \
    HistoricalRetryUnreached GoodAccountOriginalIdOnRetry; do
    recheck "$side" Diagnostics "$check"
  done
done
```

## 覆盖边界

退出事务模板时的单户提交与最后的分录刷写合并成一个模型步骤。包中模型没有独立的提交故障、事务挂起及恢复失败或数据库隔离事件。修复另包含透支候选跳过规则移到捕获块外（新 100–103 行）、异常没有 cause 时保留原对象（新 107–109 行）和保留单账户 COB 入口事务（新 83–88 行）。候选已符合条件，错误集合不含异常对象，模型入口为独立全量任务，因此这些改动不在对照范围内。

`SavingsAccountRepository.java` 第 92–112 行的 JPQL 未引用所声明的 `savingsId`，对照以候选查询能够绑定和执行、过账参与正确事务和 tasklet 使用所依赖的默认传播及回滚语义为前提。两户、单期、顺序执行、恒定营业日和首轮单故障为冻结输入边界。已提交记录和共享净额来自模型状态。真实数据库读回、单独维护的总账累计余额字段、调度历史持久化和并发行为均未在本对照中执行。

`Model.cfg` 和 `checks.json` 为逐字节副本。模型的输入域、初态、业务断言和原触发探针沿用冻结定义。原观察及证据文件保存在原路径，额外谓词在 `focus/` 中对两版共用。
