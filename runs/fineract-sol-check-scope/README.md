# 合并规则时如何保留触发条件

**新版在 Fineract 七个历史样本上连续三轮覆盖 7/7。** 旧版漏过一次的 E3-02 现在三轮都由确定规则覆盖。其他六例的覆盖情况保持不变。代价是每轮平均多生成 3 项，建议合并的条目也变多了。

[原版三轮实验](../fineract-sol-stability/README.md) · [本轮方案和复算命令](PROTOCOL.md) · [本轮 Skill 快照](round-1/skill/SKILL.md)

## 改了什么

把多个检查写在一条规则里时，只有它们共同需要的条件才能写在整条规则开头。每个检查的额外条件跟自己的预期写在一起。最后检查一下，其他情况没有发生时，这项检查是否仍会生效。

以 E3-02 为例。两笔钱转进同一个账户，一笔 10 元、一笔 20 元，两笔都成功，余额就得增加 30 元。即使当天没有一笔转账失败，也要检查这 30 元。只有检查失败后如何重试时，才需要先发生失败。

[旧版第三轮](../fineract-sol-stability/round-3/rules/PR-6078.json)把“同批有其他失败或重复执行”放在整条规则的触发条件里。两笔成功转账本身就不足以启动检查。旧版前两轮也把异常和正常情形写在一起，复核者当时仍判为覆盖。这里沿用历史原判。[六份原文对照](E3-02.md)显示，新版三轮的余额检查都不要求额外出现异常。

## 与原版对照

规则提取、精简度复核和覆盖复核均使用 GPT-6.2 SOL，推理强度为 medium。两版使用[相同的 34 份材料](INPUTS.json)，每轮都重新生成全部七个 PR 的清单。GPT-6.3 ASTRA 负责调整 Skill、调度和汇总。

| 指标 | 原版 | 新版 |
| --- | ---: | ---: |
| 各轮覆盖 | 7/7、7/7、6/7 | 7/7、7/7、7/7 |
| E3-02 覆盖轮数 | 2/3 | 3/3 |
| 三轮总项数 | 83 | 92 |
| 其中待确认 | 20 | 23 |
| 建议保留 | 71 | 72 |
| 建议合并 | 12 | 20 |
| 建议移除 | 0 | 0 |

新版三轮合计多生成 9 项，建议合并数增加 8 项。以 #4886 为例，三轮复核都建议把第二项并到第一项，并保留原来的检查。建议保留数只多了 1 项，但原始清单仍要逐项处理。这里没有执行合并、建模或服务测试，无法据此估算实际节约的时间。

## 新版各轮结果

| 轮次 | 总项数 | 确定规则 | 待确认项 | 建议保留 | 建议合并 | 建议移除 | 确定覆盖 | 待确认覆盖 | 合计 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| [第 1 轮](round-1/RESULTS.json) | 29 | 22 | 7 | 23 | 6 | 0 | 6 | 1 | 7/7 |
| [第 2 轮](round-2/RESULTS.json) | 33 | 23 | 10 | 28 | 5 | 0 | 6 | 1 | 7/7 |
| [第 3 轮](round-3/RESULTS.json) | 30 | 24 | 6 | 21 | 9 | 0 | 6 | 1 | 7/7 |

| 样本 | 第 1 轮 | 第 2 轮 | 第 3 轮 | 覆盖轮数 |
| --- | --- | --- | --- | ---: |
| E3-01 附加资料挡住申请删除 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |
| E3-02 两笔转账都成功，余额只增加一笔 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |
| E3-03 重新分期后撤销原付款失败 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |
| E3-04 一个账户失败，其他账户的结果也丢失 | [待确认 · 选项 2](round-1/coverage.json) | [待确认 · 选项 1](round-2/coverage.json) | [待确认 · 选项 2](round-3/coverage.json) | 3/3 |
| E3-05 一直有余额，期间没有存取款就漏付利息 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |
| E3-06 按季度付息时漏算跨月的利息 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |
| E3-07 补记存款后旧计息记录仍然有效 | [确定](round-1/coverage.json) | [确定](round-2/coverage.json) | [确定](round-3/coverage.json) | 3/3 |

E3-04 每轮都列出了“保留其他账户的成功结果”和“整批撤回”两种选择。前者可以判出历史错误，按约定计入覆盖。选项编号不同不影响判断。

确定性意见单独记录。比如，E3-01 三轮都明确要求有附加资料的申请也能删除，因此命中历史错误。[第二轮](round-2/classification.md)和[第三轮](round-3/classification.md)的复核者指出，原有测试只证明没有这类资料时可以删除。带资料时能否直接删除、底层记录是否必须一起清理，仍值得确认。

## 各 PR 生成数量

括号内为待确认项数。数字链接到冻结清单。

| PR | 第 1 轮 | 第 2 轮 | 第 3 轮 |
| --- | ---: | ---: | ---: |
| #5776 | [6（1）](round-1/rules/PR-5776.json) | [5（1）](round-2/rules/PR-5776.json) | [5（0）](round-3/rules/PR-5776.json) |
| #6078 | [5（1）](round-1/rules/PR-6078.json) | [6（1）](round-2/rules/PR-6078.json) | [5（2）](round-3/rules/PR-6078.json) |
| #5102 | [6（1）](round-1/rules/PR-5102.json) | [8（2）](round-2/rules/PR-5102.json) | [8（1）](round-3/rules/PR-5102.json) |
| #4885 | [2（1）](round-1/rules/PR-4885.json) | [4（2）](round-2/rules/PR-4885.json) | [3（1）](round-3/rules/PR-4885.json) |
| #1933 | [7（3）](round-1/rules/PR-1933.json) | [5（3）](round-2/rules/PR-1933.json) | [5（2）](round-3/rules/PR-1933.json) |
| #4886 | [2（0）](round-1/rules/PR-4886.json) | [2（0）](round-2/rules/PR-4886.json) | [2（0）](round-3/rules/PR-4886.json) |
| #4904 | [1（0）](round-1/rules/PR-4904.json) | [3（1）](round-2/rules/PR-4904.json) | [2（0）](round-3/rules/PR-4904.json) |

| 轮次 | 精简意见 | 分类意见 | 校验值 |
| --- | --- | --- | --- |
| 第 1 轮 | [逐项判断](round-1/concision.json) | [分类建议](round-1/classification.md) | [生成](round-1/FROZEN_OUTPUT_SHA256SUMS) · [复核](round-1/REVIEW_SHA256SUMS) |
| 第 2 轮 | [逐项判断](round-2/concision.json) | [分类建议](round-2/classification.md) | [生成](round-2/FROZEN_OUTPUT_SHA256SUMS) · [复核](round-2/REVIEW_SHA256SUMS) |
| 第 3 轮 | [逐项判断](round-3/concision.json) | [分类建议](round-3/classification.md) | [生成](round-3/FROZEN_OUTPUT_SHA256SUMS) · [复核](round-3/REVIEW_SHA256SUMS) |

这三轮衡量同一组历史样本上的规则覆盖。结果支持保留此次改动。三轮的生成和评审仍会波动，尚不能推断新项目的覆盖率。
