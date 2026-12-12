# 普通存款余额区间的日期裁剪

以提交 `69da08b9efd04e15156d3436b5285ab59e259ba7` 的 [`PostingPeriod.java`](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/PostingPeriod.java#L101-L130) 和 [`SavingsAccountTransactionDetailsForPostingPeriod.java`](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/SavingsAccountTransactionDetailsForPostingPeriod.java#L47-L135) 为准。

假设交易列表含这笔普通存款，交易金额为 100，交易日为第 1 天，记录的余额区间为第 1 至第 4 天，每次检查的计息区间只有一天。以下推演依赖区间 API 将这两个单日期间均视为与记录区间重叠，将整段记录判为不在单日区间内，按含首尾的日数计数，并将 `DateUtils.isAfter` 解释为严格晚于。余额推演还依赖 `Money.copy()` 保留金额、`plus` 执行金额加法，以及 `EndOfDayBalance.from` 接收这四个参数。这些辅助实现、期初余额来源和后续利息计算超出这两份源码的核对范围。

两次都由 `PostingPeriod.createFrom` 第 125–126 行进入 `toEndOfDayBalanceBoundedBy`。第 97 行先将日终余额设为期初余额的副本。

| 单日期间 | 日期和余额变化 | 传给 `EndOfDayBalance.from` 的参数 |
| --- | --- | --- |
| 第 1 天，期初 0 | 第 104 行为假。第 109 行的存款块含一条可执行语句，第 112 行通过第 133–134 行的 `getAmount(currency)` 取得这笔存款的金额并加 100。第 124–127 行将结束日从第 4 天裁到第 1 天，重算为 1 天。 | 第 1 天、0、100、1 天 |
| 第 2 天，期初仍传 0 | 第 104 行为真，开始日裁到第 2 天，临时重算为 3 天。随后结束日裁到第 2 天，重算为 1 天。期初余额的副本保持 0。 | 第 2 天、0、0、1 天 |

如果第 2 天的调用继承第 1 天的期末 100，它执行相同的日期裁剪，传给 `EndOfDayBalance.from` 的参数为第 2 天、100、100、1 天。

## 复跑

使用 JDK 21，在本目录执行 [ExtractDailyStatements.java](ExtractDailyStatements.java)。将 `repo` 指向本机包含历史提交的 Fineract 仓库。以下命令直接从固定提交导出这两个文件，不切换工作分支。

```sh
repo=/path/to/fineract
rev=69da08b9efd04e15156d3436b5285ab59e259ba7
folder=fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest
src=$(mktemp -d)
for file in PostingPeriod.java SavingsAccountTransactionDetailsForPostingPeriod.java; do
    git -C "$repo" show "$rev:$folder/$file" > "$src/$file"
done
java ExtractDailyStatements.java "$src" > "$src/statements.txt"
cmp "$src/statements.txt" daily-statements.txt
```

[提取结果](daily-statements.txt) 来自 `JavacTask.parse()` 和编译器给出的源码位置。`block [statements=1]` 是第 109 行存款分支的 `BlockTree.getStatements().size()`，其唯一子语句在第 112 行。命令仅解析两份业务源码的语法树，无需项目依赖或运行服务。

## 其他版本

七例里的 E3-04、05、06、07 使用了相同的交易明细文件，SHA-256 均为 `1da7b59e72e0826658318a34cb953754c329858a9bd7886477a0de416eb4ef61`。调用它的文件有两个版本。对 [E3-05 固定源码](https://github.com/apache/fineract/blob/f738441da8360ccc2508694f661fdbc9482431ed/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/SavingsAccountTransactionDetailsForPostingPeriod.java#L104-L114)也运行相同脚本，得到[第二份输出](daily-statements-e3-05.txt)。复跑时将上述提交换为 `f738441da8360ccc2508694f661fdbc9482431ed`，末行的比较文件换为 `daily-statements-e3-05.txt`。两个版本的存款分支都有第 112 行加法。此处核对的是交易明细对象，批量作业还可能走另一种数据对象，须另行跟踪。
