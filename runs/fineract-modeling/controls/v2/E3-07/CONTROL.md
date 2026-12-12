# E3-07 储蓄补录应计冲销对照

修复前修订为 `69da08b9efd04e15156d3436b5285ab59e259ba7`，修复后修订为 `b44586f89b1fb51cbbd42cee44448a61cd5315fb`。原断言 `RestrictedReversal` 和原只读观察 `HistoricalCutoffDeposit` 均从产生反例变为在冻结输入上通过。两版的独立探针均到达同一笔成功补存的结果状态。

## 源码与模型步骤

- 修复前，`src/` 中 `fineract-savings/…/domain/SavingsAccount.java` 第 912–917 行（`deposit`）和第 1060–1065 行（`withdraw`）只在全历史分支调用 `accrualsForSavingsReverse`，随后向主交易集合追加存款或取款。受限分支直接向已加载的受限交易集合追加。
- 修复后，`control/` 中同一文件第 912–918 行及第 1062–1067 行在选择追加集合前调用已有冲销方法。第 3613–3633 行按实际受限标志选择交易集合，遍历其中日期不早于生效日的应计。第 723–737 行展示两种集合的选择，第 2610–2616 行展示两种追加方式。`src/` 中 `SavingsAccountTransaction.java` 第 469–475 行确认该动作是设置原行的冲销标记。逐行核对 `change.diff` 和两份源码，两个调用位置的改动均有模型对应。
- `src/` 中 `fineract-provider/…/domain/SavingsAccountAssembler.java` 第 354–389 行以及 `fineract-savings/…/domain/SavingsAccountTransactionRepository.java` 第 44–47 行解释已加载集合的边界。有付息截止日时按截止日（配置放宽时减去放宽天数）起含当天加载，缺付息截止日时加载全量。存款提交路径在 `SavingsAccountDomainServiceJpa.java` 第 213–252 行保存受限集合并桥接会计。
- 模型只有 `Model.tla` 第 256 行发生变化。共用的 `Cash` 步骤在追加前，从当前模式已加载的 `allowedIds` 中选取日期不早于生效日的应计并执行原有 `ReverseRows`。全历史模式原有范围为全量。两版沿用相同的初态、脚本、业务规则、断言、触发探针和检查清单。`Model.cfg`、`checks.json` 与冻结文件逐字节相同。只读观察从原 `observer/Observer.tla` 和 `observer/Observer.cfg` 复制到两次验证的临时目录。

## TLC 对照

使用包内 `./tlc` 分别运行两版，在临时目录对每项检查单独添加不变式。退出码 0 表示穷尽通过，12 表示该不变式有反例。两版的类型检查均从 30 个初态生成 285 个状态，得到 255 个不同状态，队列清空，深度 14。

| 检查 | 修复前 | 修复后 |
| --- | --- | --- |
| `TypeOK`、`AllowCash` | 0 | 0 |
| `RestrictedReversal` 原断言 | 12 | 0 |
| `ExactMirror` 原分录镜像 | 12 | 0 |
| `RestrictedRecomputed`、`RestrictedRecomputedPivot` 后续重算 | 12 | 0 |
| 上述四项原断言各自的 `Unreached` 探针 | 12，到达 | 12，到达 |
| `TriggerAbsent` 独立历史条件探针 | 12，到达 | 12，到达 |
| `TriggerAbsent \/ RestrictedReversal` 历史条件下的原断言 | 12 | 0 |
| `HistoricalCutoffDeposit` 原只读观察 | 12 | 0 |

历史条件探针读取结果状态的交易、原账与配置。两版首个命中均为 `softMissingOpening` 的第 10 个状态。最近付息日和业务日均为 3，放宽 1 天，存款在允许边界第 2 日生效，金额为 50000 分，结果为 `ok`。第 2 日原应计 ID 2 的金额为 100 分，第 3 日 ID 5 为 200 分。修复前两笔应计均保持有效。修复后两笔均保留原 ID、日期和金额，记为已冲销，并分别在原 11、12 科目追加等额反向分录。

两项重算断言在有限场景中的变化来自旧行冲销后进入原有作业路径。应计作业从同日记录及冲销记录判断能否替换，并只保存非零应计，见 `src/` 中 `fineract-provider/…/service/SavingsAccrualWritePlatformServiceImpl.java` 第 185–209 行。

## 范围

本次覆盖 `change.diff` 的存款和取款两处调用移动。冻结模型仍仅描述指定普通储蓄账户、有限日期与串行提交。手续费、强制取款细节、作业查询绑定、并发和真实事务均超出本次对照。本次对照只说明冻结模型及已运行观察对这两处源码改动的敏感性。
