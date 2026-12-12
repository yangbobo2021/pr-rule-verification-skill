# 储蓄截点有限实现模型

规则 PR-1933-R02，源码 f738441da8360ccc2508694f661fdbc9482431ed。模型比较同一有限场景中的全量与限制路径，也从原始请求和历史单独导出费用、冲正、资金底线及并发提交的期望。结果是固定源码的有界推演。源码文件以下均相对于 `src/`。

## 实现依据与范围

- JPA 装载在 `fineract-provider/.../savings/domain/SavingsAccountAssembler.java:342–386`。无 P 读取全账。有 P 无宽限从 P 读取并沿用 transient 零值。有宽限从 D=P−2 读取，非空才设置起息日，且只取 D−1 恰好当日的有效末笔运行余额。另见 `fineract-savings/.../savings/domain/SavingsAccountTransactionRepository.java:44–55` 和 `SavingsAccount.java:639–648,741–758`。D−1、D−2、D 同日起息记录、有冲正标记的 D、P 当日、窗口真空分别作为场景。
- JPA 日余额、跨度、起息余额和摘要来自 `fineract-savings/.../domain/SavingsAccount.java:696–807,839–991`、`SavingsAccountSummary.java:93–251`。`fineract-core/.../domain/interest/PostingPeriod.java:96–166` 与 `SavingsAccountTransactionDetailsForPostingPeriod.java:61–130` 决定完整/截取跨度及无覆盖时开盘铺满。税是借记，实体计息余额的逐笔转换与运行余额不是同一个函数。模型区分期间累计、已入息累计、运行余额、持久净余额与可用余额。
- `fineract-provider/.../domain/SavingsAccountDomainServiceJpa.java:90–230,259–283` 串联存取、回算、验资和写分录。历史税、负利息以及费各自计量。有既有 P 时，交易日严格早于 P 才自动重做入账；`fineract-savings/.../service/SavingsAccountPostInterestServiceImpl.java:54–187` 比较同日金额，保留或标旧记录冲正，选择性建立冲正凭证，建立替代入息及正利息税。新增与已冲正的旧 ID 分开记录分录效果。
- 取款费用分支见 `SavingsAccount.java:1183–1207,1223–1319,3063–3105`。普通费用加进本模式的列表，额度未用尽则增计数，用尽后按源码的 false 入参进持久关联而不进截点列表及桥。付款类别不匹配不会收费。区分账本费用行与费用分录；误路由行以级联写入代表，费用桥漏行不依赖此假定。减免见 `SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:1341–1408` 与 `SavingsAccount.java:2841–2891,3085–3105`，用到期日选择回算、在业务日写减免和收费关联。CashBasedAccountingProcessorForSavings.java:149–248 的分录按资金事件种类选择。减免用持久收费关联核对。
- 旧冲正与新冲正看 `SavingsAccount.java:899–963,1794–1832` 和 `SavingsAccountDomainServiceJpa.java:295–351`。模型包含旧有效本金与冲正凭证配对、显式单笔存款冲正、透支变更后的旧 ID 与替代 ID、收费关联及双向转账指向。非透支检查逐笔借记，透支检查期末，冻结调整门槛而 lien 另作终检，依据 `SavingsAccount.java:1344–1438`。读回扣除冻结及 lien，依据 `SavingsAccountReadPlatformServiceImpl.java:952–972`。
- 调度的 SQL 内连接、下界、丢失 is_reversal 和 DTO 清头，见 `SavingsAccountReadPlatformServiceImpl.java:243–263,333–355,598–638`、`SavingsAccountAssembler.java:390–414`。`SavingsAccountInterestPostingServiceImpl.java:59–185,231–435,462–482` 中的无输入早退、拆分与双方摘要更新单独表示。限制 DTO 每轮从上一轮累计继续相加窗口利息、税及透支利息，但余额使用本轮差额；`fineract-core/.../data/SavingsAccountSummaryData.java:164–265`。
- `SavingsSchedularInterestPoster.java:75–105,116–169,178–296` 给出无新增跳过整批、有其他账户新增而更新本户摘要、CAS 后无成功新引用、旧事务写回标记和新版分录机制。`SavingsAccountWritePlatformServiceJpaRepositoryImpl.java:680–735` 仅全量给新 DTO 选择 GL 科目。启用两项映射时，`fineract-provider/src/main/resources/db/changelog/tenant/parts/0001_initial_schema.xml:112–118` 的 account_id 非空约束导致限制路径回滚。普通限制存取比较账户写锁后的串行读入（SavingsAccountRepositoryWrapper.java:52–73，SavingsAccountRepository.java:42–44）；定时路径用较早版本和 CAS。实体日终应计作业固定用全量（SavingsAccrualWritePlatformServiceImpl.java:72–93,160–190），此处的应计检查针对本规则的计算/入账摘要。
 
## 状态、初态及事件

每个初态选一个代表场景。已有 P 但窗口空的初态允许调度批写此前以最后计算日填 P 的情况。两侧从同一实际有效历史构造参考持久摘要和初始分录。JPA 按交易日、创建顺序及 ID 排序。D−1 承接查询按 ID，调度 SQL 装载按创建顺序而 DTO 重放按提交日期以及 ID。日期 1 是激活，通常 3 为宽限下界，5 为既有或代表性入账日，7 为当前业务日。日期 6 用于已有 P 而窗口为空的对照。各账本含交易 ID、日期、种类、金额、两种冲正标记、运行余额、透支额及收费/税关联。持久账户另含摘要、截点、最后计算日、收费计数、减免状态、版本、分录及转账指向。日期用有序小整数，期间主要用 [1,4]、[5,6]、[7,7]，调整起息时裁减日期。利率用代表性的固定分母与整数货币量化。逐日跨度用于决定静默期、非空期和正负号分组。分录用交易 ID、正向/冲正、种类和金额的业务效果单位，代表所需借贷对。

实体事件装载、组装输入、重放、计算、必要时冲正及入账、验资，然后原子保存或回滚。事件参数包括交易日/金额、活动费、付款类别匹配、免费计数、到期日、冻结和最低额、透支限额、是否有税，和调用所选的产品费档。JPA 并发用两笔已发出的普通取款和两种锁顺序，第二笔读取第一笔提交后的状态。全量比较侧按这一顺序计算同一业务历史。JDBC 用读取旧版本、可插入的普通存款、批处理提交三个阶段，并检查先调度后普通存款的提交顺序。区分 CAS 拒绝、无新增和 GL 异常回滚。单操作和批处理结束都有自环。

## 检查与局限

`checks.json` 每项的触发与通过/失败分开。触发在请求执行完成并可读回或观察到拒绝时成立。业务算子分别比较获准及拒绝、期末/可用/运行余额、既有及新计息、累计费税、费用桥/关系、减免、冲正、资金约束、批次与并发。应收取的提款费由请求和产品配置推导，冲正和转账检查用原请求及原 ID，余额下限由独立的冻结和产品约束推导，并发结果以成功的请求金额和身份聚合。全量对照也有独立的 DTO 摘要和 JDBC 路径，所以另外用历史核算检查无新增和未冲正累加问题。

有界场景代表普通储蓄和现金分录效果。未建模每种产品、完整日历、币种与舍入/复利组合、API 手工入账参数校验、每日/每月免费额度重置细节、收费多次减免和部分支付、多条 refNo 批冲正、会计科目拆分及权责分录、转账替代链任意长度、全量旧 undo 调用者、DB 驱动锁以及 JDBC 上层重试。预扣税用单税组及一个比例；主要可观察结果是已提交金额和所对应的交易。静态源码不能确定外层命令事务在所有入口的具体 DB 行锁与回滚，模型使用已核实的常规写入事务和明确的调度事务。

## 本地 TLC 复核

用包内 `./tlc`（TLC 2026.12.06.053005，修订 ee917f6），在临时目录单独装载每项检查。基础类型穷尽 60 个初始状态，生成 209 个状态，其中 146 个互异，搜索深度 4，队列清空。33 项触发均可达。

完整遍历通过 9 项。`DateFloor`、`NoPivot`、`Waiver`、`ReplacementLinks`、`FundingLimits`、`StaleCommit`、`NoHistoryJob`、`NegativeInterest`、`StablePost`。

首条反例如下，共 24 项。

| 场景 | 检查 |
| --- | --- |
| `strictWithdraw` | `Allowed` |
| `spentFeeEvadesLimit` | `Rejected`、`FeeFunding` |
| `strictDeposit` | `EndBalance`、`AvailableBalance`、`RunningBalance`、`Totals`、`HistoryCarry` |
| `justNoWindows` | `QuietEntity` |
| `pivotDate` | `Accrued` |
| `unchangedPost` | `RetroPost`、`Entry` |
| `fixedFee` | `WithdrawalFee` |
| `reverseBase` | `ExplicitReverse` |
| `jobReverseFlag` | `ZeroReversal` |
| `pairPivot` | `JointCommits` |
| `jobNoRows` | `JobBalance`、`SilentJob` |
| `jobCarryTax` | `JobTaxOnce`、`JobTaxDetails` |
| `jobMapPresent` | `JobGL` |
| `spentAllowance` | `FeeTier` |
| `jobFirstThenDeposit` | `JobFirst` |
| `carryIdOrder` | `CarryOrder` |

无宽限有截点的存款场景中，两侧都接受存 10，期末却分别为全量 1040、限制 40。额度用尽后从余额 100 取 99 的场景，限制路径按 99 验资并提交，全量按包含手续费的 101 验资并拒绝。定时映射开启的场景中，两侧计算相同的 50 应入息，限制批处理因分录列约束回滚。调度先成功、之后普通存款也成功的无 GL 场景，最终全量 1100，限制 70。

## 源码定位

以下为上文引用的文件路径，行号见各实现段落。

- `fineract-provider/src/main/resources/db/changelog/tenant/parts/0001_initial_schema.xml`
- `fineract-provider/src/main/java/org/apache/fineract/accounting/journalentry/service/CashBasedAccountingProcessorForSavings.java`
- `fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/PostingPeriod.java`
- `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccount.java`
- `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountAssembler.java`
- `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountDomainServiceJpa.java`
- `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountInterestPostingServiceImpl.java`
- `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountPostInterestServiceImpl.java`
- `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountReadPlatformServiceImpl.java`
- `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepository.java`
- `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepositoryWrapper.java`
- `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountSummary.java`
- `fineract-core/src/main/java/org/apache/fineract/portfolio/savings/data/SavingsAccountSummaryData.java`
- `fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/SavingsAccountTransactionDetailsForPostingPeriod.java`
- `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountTransactionRepository.java`
- `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccountWritePlatformServiceJpaRepositoryImpl.java`
- `fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java`
- `fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsSchedularInterestPoster.java`
