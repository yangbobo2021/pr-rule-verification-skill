# 盲测之外的前提核查

这些核查与盲建模分开。它们解释历史现象或验证某个建模前提，不能替没有找到反例的模型得分。

## E3-02 · 读取时点

MySQL 的 InnoDB 在 REPEATABLE READ 下，普通查询会复用第一次一致性读取时的视图，而加锁查询使用更新的已提交状态。同一笔事务中两种读取可能看到不同的数据。[MySQL 8.4 隔离级别](https://dev.mysql.com/doc/refman/8.4/en/innodb-transaction-isolation-levels.html)和[一致性读取](https://dev.mysql.com/doc/refman/8.4/en/innodb-consistent-read.html)说明了这种差异。

[原仓库封装](https://github.com/apache/fineract/blob/bc81a40d4c5624e63ef78c9e88a6e8052d0385e7/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepositoryWrapper.java#L60-L90)按账户编号申请锁。[后续改动](https://github.com/apache/fineract/commit/c86b028038cefd9671376b07a46f344fcbd16615)增加了对两次读取版本的比较。只有在读取时点、使用的数据和事务边界都与实现相符时，两个并行任务导致余额漏算的反例才有说服力。本轮没有在真实 MySQL 服务上回放。

## E3-04 · 整个步骤是否回滚

[独立的 Spring Batch 小实验](tasklet/README.md)核对任务步骤在正常结束和抛出受检异常时分别调用提交和回滚。该实验只执行框架，不含 Fineract 的账户处理逻辑。

针对第二轮复核提出的查询问题，另用 [Spring Data JPA 和内存表](binding/README.md)确认，查询正文中未使用的账户编号参数在该环境下不会阻止读出两条候选记录。

## E3-06 · 两笔历史金额

[原记录](../../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md)中，1 月 1 日和 2 月 15 日分别存入 10,000。90 天中，第一笔持续 90 天，第二笔持续 45 天。以年利率 10%、每年 365 天、按日复利计算，计满前 45 天的利息是 124.03，完整 90 天是 373.64。用[逐日累计和分笔公式](interest_days.py)交叉核算，最后才保留两位小数。[实际输出](interest_days.log)可用 `python3 interest_days.py` 复算。这项核算不证明模型计算出了相同金额。若模型只比较计息天数，评估就只认定是否检出了漏计的原因。

[四轮计分的一致性复核](E3-06-AUDIT.md)逐一对比了模型丢弃哪一段余额，以及最终少付了哪一种钱。前三轮都少付了普通利息。第四轮少扣的是透支利息，不能据此认定原问题检出。

## E3-07 · 存款当天到底有没有加钱

同一段实现多次被误读。[用 JDK 解析固定提交的两个 Java 文件](daily-balance/README.md)，确认第 109 行的存款分支有一条可执行语句。[编译器输出第 46 行](daily-balance/daily-statements.txt#L46)显示第 112 行会加上该笔钱。旁边几行是注释。若第 1 天存 100，余额记录持续到第 4 天，只算第 1 天时会加上 100。只算第 2 天时继承传入的期初余额。

这项证据纠正了[初版盲审](../v0/E3-07/REVIEW.md)、[第二轮盲审](../v1/E3-07/REVIEW.md#L16)、[第三轮模型](../v2/E3-07/model/Model.tla#L172)及[第四轮盲审](../v3/E3-07/REVIEW.md)中的一处判断。原始记录和评分均保留。补存后旧计息记录有没有撤回，仍由存取款处理步骤和对应的反例判断。

第四轮的 [E3-05 复核](../v3/E3-05/REVIEW.md#L8)也误读了同一行。[该提交的解析结果](daily-balance/daily-statements-e3-05.txt)确认存在这条加法。单凭这处代码不能否定模型中算出的 80 分，也无法证明整笔利息就是 80 分。E3-05 没有计入命中的独立原因是模型只做单个账户的金额计算，没有执行历史样本所需的批量入账步骤。
