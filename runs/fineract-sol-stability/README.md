# Fineract · GPT-6.2 SOL 三轮稳定性测试

**三轮覆盖分别为 7/7、7/7、6/7，未能每轮都覆盖七例。** 同一份 Skill 在同一批 PR 上生成的清单长度接近，分别为 27、28、28 项。六个样本三轮都覆盖，只有 E3-02 漏过一次。

冻结版本为 [9f84360](https://github.com/yangbobo2021/pr-rule-verification-skill/commit/9f843604815ce0ae6f3737c1ebaae84ee6311424)。规则提取、覆盖复核和精简度复核全部使用 GPT-6.2 SOL，推理强度为 medium。GPT-6.3 ASTRA 负责调度、归档与汇总。[测试方法与复算命令](PROTOCOL.md) · [34 份输入的校验值](INPUTS.json)

## 逐轮结果

| 轮次 | 总项数 | 确定规则 | 待确认项 | 建议保留 | 建议合并 | 建议移除 | 确定覆盖 | 待确认覆盖 | 合计 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| [第 1 轮](round-1/RESULTS.json) | 27 | 20 | 7 | 24 | 3 | 0 | 6 | 1 | 7/7 |
| [第 2 轮](round-2/RESULTS.json) | 28 | 22 | 6 | 24 | 4 | 0 | 6 | 1 | 7/7 |
| [第 3 轮](round-3/RESULTS.json) | 28 | 21 | 7 | 23 | 5 | 0 | 5 | 1 | 6/7 |

三轮共生成 83 项，其中 20 项待确认。同一组 7 个历史样本共评估 21 次，20 次计为覆盖。精简度复核共建议合并 12 项、移除 0 项。合并时要保留其中有用的检查。覆盖分数均来自合并前的冻结原文。

## 哪个样本漏了

| 样本 | 第 1 轮 | 第 2 轮 | 第 3 轮 | 覆盖轮数 |
| --- | --- | --- | --- | ---: |
| E3-01 附加资料挡住申请删除 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |
| E3-02 两笔转账都成功，余额只增加一笔 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [部分](round-3/coverage.json) | 2/3 |
| E3-03 重新分期后撤销原付款失败 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |
| E3-04 一个账户失败，其他账户的结果也丢失 | [待确认 · 选项 1](round-1/coverage.json) | [待确认 · 选项 1](round-2/coverage.json) | [待确认 · 选项 1](round-3/coverage.json) | 3/3 |
| E3-05 一直有余额，期间没有存取款就漏付利息 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |
| E3-06 按季度付息时漏算跨月的利息 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |
| E3-07 补记存款后旧计息记录仍然有效 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |

**E3-02 的问题出在触发条件。** 比如，账户原来有 100 元，两笔转入 10 元和 20 元都成功了。余额应为 130 元，只显示 110 元就漏算了一笔。

[第一轮 R01](round-1/rules/PR-6078.json)和[第二轮 R01](round-2/rules/PR-6078.json)都要求多笔成功转账汇入同一账户时核对余额。[第三轮 R02](round-3/rules/PR-6078.json)也写了余额必须加上所有成功转账，却要求同批还有其他指令失败，或同一指令交给两个作业执行。历史样本只明确了两笔转账成功。按第三轮原文，无法确定这个场景会启动检查，所以[覆盖复核](round-3/coverage.json)只给部分覆盖。

**E3-04 三轮都靠待确认项覆盖。** 同批一个账户处理失败时，三个清单均列出了“保留其他账户的成功结果”和“整批撤回”两种选择。选择前者会判出历史问题。此处统计的是清单提出了正确的检查问题，尚未替业务方决定采用哪种做法。

## 各 PR 的清单长度

括号内为待确认项数。点击数字可查看该轮原始清单。

| PR | 第 1 轮 | 第 2 轮 | 第 3 轮 |
| --- | ---: | ---: | ---: |
| #5776 | [5（1）](round-1/rules/PR-5776.json) | [3（0）](round-2/rules/PR-5776.json) | [4（0）](round-3/rules/PR-5776.json) |
| #6078 | [6（1）](round-1/rules/PR-6078.json) | [5（1）](round-2/rules/PR-6078.json) | [5（1）](round-3/rules/PR-6078.json) |
| #5102 | [7（1）](round-1/rules/PR-5102.json) | [7（1）](round-2/rules/PR-5102.json) | [6（1）](round-3/rules/PR-5102.json) |
| #4885 | [2（1）](round-1/rules/PR-4885.json) | [3（1）](round-2/rules/PR-4885.json) | [4（2）](round-3/rules/PR-4885.json) |
| #1933 | [4（2）](round-1/rules/PR-1933.json) | [5（2）](round-2/rules/PR-1933.json) | [4（1）](round-3/rules/PR-1933.json) |
| #4886 | [1（0）](round-1/rules/PR-4886.json) | [2（0）](round-2/rules/PR-4886.json) | [3（1）](round-3/rules/PR-4886.json) |
| #4904 | [2（1）](round-1/rules/PR-4904.json) | [3（1）](round-2/rules/PR-4904.json) | [2（1）](round-3/rules/PR-4904.json) |

## 独立复核记录

| 轮次 | 精简建议 | 确定与待确认的分类意见 | 冻结清单 | 复核校验值 |
| --- | --- | --- | --- | --- |
| 第 1 轮 | [精简度](round-1/concision.json) | [分类](round-1/classification.md) | [生成文件](round-1/FROZEN_OUTPUT_SHA256SUMS) | [复核文件](round-1/REVIEW_SHA256SUMS) |
| 第 2 轮 | [精简度](round-2/concision.json) | [分类](round-2/classification.md) | [生成文件](round-2/FROZEN_OUTPUT_SHA256SUMS) | [复核文件](round-2/REVIEW_SHA256SUMS) |
| 第 3 轮 | [精简度](round-3/concision.json) | [分类](round-3/classification.md) | [生成文件](round-3/FROZEN_OUTPUT_SHA256SUMS) | [复核文件](round-3/REVIEW_SHA256SUMS) |

分类意见与覆盖独立记录。例如，三轮都把 E3-01 的“删除申请时自动清理所属资料”写成确定规则。[第二轮分类复核](round-2/classification.md)指出，同时期测试仅明确普通申请可以删除，同类流程提供了清理其他附属记录的先例。带有这类资料时是否允许直接删除仍值得确认。

**下一步建议**是让共用一个业务流程的检查分别说明启动条件。可以把“每一笔成功转账都计入余额”和“出错时保留其他成功结果”写在同一项里，只让后一个检查要求发生错误。本次保留原版 Skill，未建模或运行服务。
