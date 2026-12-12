# 合并规则时保留各自的触发条件

本次沿用 [SOL 三轮测试方法](../fineract-sol-stability/PROTOCOL.md)。先固定改动，再独立运行三轮。每轮都覆盖七个样本才算本次观察到稳定的 7/7。按轮记录清单长度、待确认项、建议合并和移除项。单看覆盖分数容易掩盖适用范围的歧义，还要并列展示 E3-02 的触发条件和期望值。

## 唯一改动

[原版](../fineract-sol-stability/round-1/skill/SKILL.md)要求每个检查只使用必要条件，并让共享业务流程和模型的检查放在同一条规则里。[试验版](round-1/skill/SKILL.md)把两处提示合到编写清单的步骤，明确整条规则只写共同的适用条件和触发操作。每个检查的额外条件紧跟自己的期望。还要检查其他条件没有发生时，这一项能否照常适用。Skill 没有加入项目名称、样本内容或特定故障。

## 对照

- 原版采用仓库提交 `11e0e9f` 记录的[三轮原始结果](../fineract-sol-stability/README.md)，评分不变。两轮实验的 [34 个输入文件校验值](INPUTS.json)一致，包括 #5776 和 #4885 的五个额外同期片段。
- 每轮由三个全新 GPT-6.2 SOL 会话分别负责 #5776 和 #5102、#6078 和 #1933、#4885 和 #4886 和 #4904。每个会话只获得分配的材料、固定 Skill 和输出要求。每轮七份输出独立生成，按原格式校验、冻结后才用于复核。
- 另开两个 GPT-6.2 SOL 会话独立复核。精简度复核只看冻结清单、同版 Skill 与同期材料，逐项给出保留、合并、移除建议和单独的分类意见。覆盖复核额外读取[历史缺陷表](../../benchmark/fineract/frozen-v0/review/CASES.md)和[样本现象](../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md)。会话不继承父对话，按工作目录限定输入，不共享其他轮次或另一位复核者的结论。
- 全部生成和复核均指定 `gpt-6.2-sol` 和 `medium`。GPT-6.3 ASTRA 负责调整 Skill、调度和汇总。正式计分沿用[独立复核标准](../fineract-sol-stability/round-1/skill/references/review-final.md)与原统计脚本。每个历史样本只计一次。优先计入明确判错的确定项，其次是有依据且有明确选项能判错的待确认项。部分或未覆盖不计分。精简建议不改变原始清单或评分。
- 这次比较考察同一组样本上的静态覆盖。三个新会话组都重新生成规则，无法逐次配对控制生成与评审的随机变化。没有运行模型或服务。

## 复算

在仓库根目录运行以下命令，分别校验原版和试验版。统计脚本根据已有复核结果重新计算，不会重新做语义判断。

```sh
set -eu
for version in fineract-sol-stability fineract-sol-check-scope; do
  for n in 1 2 3; do
    dir="runs/$version/round-$n"
    python3 benchmark/fineract/verify_run.py "$dir" --with-open-questions | diff - "$dir/RESULTS.json"
    (cd "$dir" && LC_ALL=C shasum -a 256 -c REVIEW_SHA256SUMS)
  done
done
```
