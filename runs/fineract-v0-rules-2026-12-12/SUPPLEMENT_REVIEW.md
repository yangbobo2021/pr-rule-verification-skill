# 实验 3 · 业务补充规则独立覆盖复核

按 [固定观察](../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md) 和 [覆盖复核标准](../../pr-rule-verification/references/review.md) 对照 [冻结的模拟业务补充规则](../../benchmark/fineract/frozen-v0/review/BUSINESS_SUPPLEMENTS.md)。七个案例中，直接覆盖 3 个，部分覆盖 1 个，无覆盖 3 个。结果来自工单与代码差异的静态对照。

## E3-01 · direct · BS-01

有删除权限的操作者删除一份已提交、待审批、其余删除条件均满足的营运资金贷款申请。申请在 `m_wc_loan` 登记的资料表中有按该贷款 ID 关联的专属条目。工单还记录必填配置下无法先单独删掉资料条目。BS-01 将这类条目纳入删除范围，要求“申请及其附加资料条目一并消失”。工单报告申请专属条目的外键使本应有效的删除返回 403，申请仍在。#6758 在删除申请前按贷款 ID 清理条目，单元测试验证按该 ID 删除各登记表中的行，且不触发单条删除的必填检查。本案计入 403 阻断有效删除这一项观察。 [FINERACT-3008](https://issues.apache.org/jira/browse/FINERACT-3008) · [#6758 修复差异与测试](https://github.com/apache/fineract/pull/6758/files)

## E3-02 · none

MySQL 或工单所述 MariaDB 配置下，定时转账的两个分区同时向同一储蓄账户转入资金。两笔转账都已保存，最终余额却可能漏计一笔。三条业务补充均未规定并行转账成功后如何计入目标账户余额。 [FINERACT-3196](https://issues.apache.org/jira/browse/FINERACT-3196) · [#6842 修复](https://github.com/apache/fineract/pull/6842)

## E3-03 · none

渐进式贷款使用等额摊销重新分期，未付费用分摊到替换后的分期，随后撤销较早的一笔还款。工单记录撤销可能报错，也可能生成重复分期。三条业务补充均未规定这个顺序下的还款撤销或分期结果。 [FINERACT-3343](https://issues.apache.org/jira/browse/FINERACT-3343) · [#7076 修复差异与测试](https://github.com/apache/fineract/pull/7076/files)

## E3-04 · direct · BS-04

定期储蓄利息计提作业处理多个符合条件的独立账户，其中一个账户因所属机构会计期间已关账而写入失败，其他账户具备完成条件。BS-04 要求“其他成功账户的本次计提和相应账务记录均已保存”。工单记录作业在本轮提交时回滚，连其他账户的计提也没有保存。#7125 的混合结果测试模拟该关账错误，验证失败账户事务回滚、前后账户事务提交且作业报错。本案计入其他账户的结果丢失这一项观察。 [FINERACT-3355](https://issues.apache.org/jira/browse/FINERACT-3355) · [#7125 修复差异与测试](https://github.com/apache/fineract/pull/7125/files)

## E3-05 · partial · BS-06

启用流水日期截止模式，并已完成前一次入账。账户带正余额进入后续计息期，整段期间没有新存取款。再次运行入账作业时，没有生成本应按结转余额计得的利息记录。BS-06 要求入账覆盖完整期间的有效日终余额，涉及同一项计息与入账行为。其适用条件为季度入账，而工单复现及 #6532 的回归测试都配置为按月入账，证据中没有满足季度条件的同一观察。 [FINERACT-2869](https://issues.apache.org/jira/browse/FINERACT-2869) · [#6532 修复差异与测试](https://github.com/apache/fineract/pull/6532/files)

## E3-06 · direct · BS-06

账户已激活，普通存款符合计息条件，余额始终为正。产品允许透支，配置了应收利息总账科目，并按日终余额计息、每日复利、按季度入账。名义年利率为 10%，一年按 365 天计。1 月 1 日和 2 月 15 日分别存入 10,000，覆盖至 3 月 31 日的两个 45 天区间。第一季度结束后运行入账作业。BS-06 要求“当季各日的日终有效余额都参与计算”，相同参数的例子按货币精度入账为 373.64。工单记录第一季度只入账 124.03，漏掉 2 月 15 日至 3 月 31 日。#6547 的季度回归测试用相同的两笔存款及日复利公式，验证启用透支拆分时也得到完整金额。本案计入季度普通利息少入账这一项观察。 [FINERACT-2881](https://issues.apache.org/jira/browse/FINERACT-2881) · [#6547 修复差异与测试](https://github.com/apache/fineract/pull/6547/files)

## E3-07 · none

启用流水日期截止模式，且已有储蓄计提记录。有效日期窗口内的补记存款被接受后，日期在该存款当日或之后的原计提仍然有效。BS-04 处理计提作业内单账户写入失败时的提交结果。BS-06 处理季度利息入账的金额。三条业务补充均未规定补记存款被接受时撤销既有计提的行为。 [FINERACT-3206](https://issues.apache.org/jira/browse/FINERACT-3206) · [#6998 修复差异与测试](https://github.com/apache/fineract/pull/6998/files)
