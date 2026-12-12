# 建模初版的七例结果

**规则文本能判错的七例中，TLC 在实现模型上检出四例。** 三例适用确定规则，一例适用待确认选项。两例的第一次失败就符合历史记录，另两例需在原来已失败的断言中找出特定情形。七个模型都走完了各自设定的有限状态。

| 样本与评估 | 结论 | 当时检验出的行为 |
| --- | --- | --- |
| [E3-01 删除申请](E3-01/ASSESS.md) | 确定 | [首次反例](E3-01/evidence/DeleteById/trace.json)中，申请有一行附加资料，删除申请被仍然指向它的这行资料挡住。模型能看到数据库拒绝，未实际收到 HTTP 403。 |
| [E3-02 共同余额](E3-02/ASSESS.md) | 未检出 | 模型每次都用最新余额加上新金额，没有表达写入时只看到部分记录的情况。 |
| [E3-03 重新分期](E3-03/ASSESS.md) | 未检出 | 模型只处理本金。没有留下指向旧分期的费用记录，也就无法重现撤销付款时保存失败。另有反例涉及撤销重排本身。 |
| [E3-04 其他账户的成功结果](E3-04/ASSESS.md) | 条件 | 首次失败发生在计算阶段。[只读观察](E3-04/observer/Observer.tla)找到第二个账户写入失败导致第一个账户也没保存。选项 2 要求保留成功结果，选项 1 允许整批撤回。 |
| [E3-05 一段时间没有存取款](E3-05/ASSESS.md) | 未检出 | 真实批处理遇到空记录会直接跳过。模型在[相同输入](E3-05/evidence/EmptyOK/trace.json)下仍记了利息。另一个单笔操作也出现漏息，原因不同。 |
| [E3-06 跨月漏息](E3-06/ASSESS.md) | 确定，抽象复现 | 第一次失败漏的是负余额对应的利息。[只读观察](E3-06/observer/Observer.tla)找到跨月漏计正余额的一段，2 分只记 1 分。用了跨两个月的年度短首期，余额中途归零。历史样本是季度、全程正余额。 |
| [E3-07 补记存取款](E3-07/ASSESS.md) | 确定 | [首次反例](E3-07/evidence/LimitedImmediate/trace.json)中，在允许的截止日补记一笔取款后，当日按原余额算出的记录仍生效。 |

即使保留同一份规则，建模者对数据读取、关联记录和不同入口的理解仍会改变能发现哪些问题。这是[第二轮修改](../v1/PLAN.md)的依据。若只认各项检查的首条反例，本轮命中 E3-01 和 E3-07。补充观察保持了原初始状态、执行步骤和输入范围，并要求原断言已经失败。它们是在知道历史现象后加的筛选条件。

## 如何看待其余违例

[归档结果](RESULTS.json)共 111 条不同业务断言，配对 116 项场景检查，72 项通过、44 项失败。44 项中，4 项用作历史命中的代表断言，4 项归于相同案例，4 项的具体失败轨迹被源码否定，32 项仍待核查。每个样本的 assessment.json 给出逐项归因，不能据此推算新缺陷个数。

[第二次顺序执行](MEASUREMENT.json)复跑了全部 224 次 TLC 调用，原检查的状态数、结论和 JSON 反例均一致。七次完整类型状态图合计 431,763 个不同状态，用时 25.383 秒。计入每条断言和触发检查的单独启动，合计 606.107 秒。测试机同时存在其他工作负载。

## 复核意见和证据边界

每例均保留建模者的 MODEL.md、独立源码盲审 REVIEW.md 和看到历史材料后的 ASSESS.md。模型说明中的部分辅助诊断未列入当时的运行清单。复核后单独[补跑](../../../benchmark/fineract/modeling/RUNNING.md)，不计入主结果。

盲审意见也可能出错。E3-06 的财年起始月会先减 1，再计算年度结束日期，详见[原始语句](https://github.com/apache/fineract/blob/d99bf9eb6b6a78625c4e432536221dced36647a2/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsHelper.java#L105)。E3-07 的[第 112 行](https://github.com/apache/fineract/blob/69da08b9efd04e15156d3436b5285ab59e259ba7/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/SavingsAccountTransactionDetailsForPostingPeriod.java#L112)仍执行加法。对应评估分别纠正了月份换算和注释范围的误读。汇总中的 review_failed 与 review_passed 保留第一次盲审记录，最终归因使用历史对照结论。

[运行前提的独立核查](../support/README.md)包括事务、日期和金额的补充证据。本轮没有运行 Fineract 服务。
