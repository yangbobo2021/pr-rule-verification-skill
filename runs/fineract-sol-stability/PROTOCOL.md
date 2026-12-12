# 三轮稳定性测试

固定 [9f84360 的 Skill](https://github.com/yangbobo2021/pr-rule-verification-skill/tree/9f843604815ce0ae6f3737c1ebaae84ee6311424/pr-rule-verification) 和[前次评测口径](../fineract-rules-with-confirmation/PROTOCOL.md)。预先约定运行三轮，每轮从头生成七个 PR 的规则。三轮分别覆盖全部七例才算观察到稳定的 7/7。规则总数、待确认数、建议合并和移除数逐轮列出，不设硬性配额。保留每轮原始结果，不用三轮并集或最优轮次打分。

## 分工与材料

每轮使用五个全新会话，均指定 `gpt-6.2-sol`，推理强度 `medium`，不继承父会话。主会话负责材料分发、冻结、运行统计程序和汇总。分组、材料和任务说明保持一致。以单独的目录和明确的读取范围隔离各会话的材料。

- 生成 A 组负责 #5776、#5102，B 组负责 #6078、#1933，C 组负责 #4885、#4886、#4904。每组只接收冻结 Skill、分配到的同期材料和文件格式说明。
- 34 份输入按[原分包](../fineract-final-rules/SETUP.md)取自 [blind](../../benchmark/fineract/frozen-v0/blind) 的 29 份文件和 [#5776](../fineract-rules-with-confirmation/round-3/context/5776/SOURCES.md)、[#4885](../fineract-rules-with-confirmation/round-3/context/4885/SOURCES.md) 的 5 份 txt 片段。#4904 的材料同时包含 #1933。两份 SOURCES.md 仅用于归档溯源。[实际输入校验值](INPUTS.json)按归属 PR 记录。
- 每轮检查输出格式、引用文件和行号范围，计算冻结清单的 SHA-256。另开两个独立会话，向双方提供相同的冻结规则、Skill 和同期材料。精简度复核者看不到历史缺陷。只有覆盖复核者额外收到[缺陷表](../../benchmark/fineract/frozen-v0/review/CASES.md)和[历史现象](../../benchmark/fineract/frozen-v0/review/CASE_DETAILS.md)。双方不看对方的意见、其他轮输出或旧成绩。

## 任务和计分

生成者按 Skill 为每个 PR 直接交付值得形式化验证的最终清单。每项附适用条件、触发操作、状态、理由和同期依据。确定规则给出预期，待确认项给出问题及至少两个可观察的选项。输出和复核沿用[既有格式](../fineract-rules-with-confirmation/PROTOCOL.md)。

精简度复核者逐条建议保留、合并或移除，另记确定性分类是否合理。合并需注明目标及保留的检查。复核意见不改写清单。

覆盖复核者逐例对照原文。适用且能判错的确定规则优先计入。待确认项必须有依据、场景适用，并明确列出至少一个能排除历史错误的选项，记录其编号。每例只计一次，部分覆盖和未覆盖均不计入。E3-07 可引用 #1933 或 #4904。评测衡量规则清单能否识别已知问题，未执行模型或服务。三轮验证的是同一批样本上生成和复核合起来的稳定性。

## 复算

在仓库根目录运行以下命令，校验基准、冻结清单、规则格式和评审引用，并由独立复核记录重新汇总。命令不会重新生成规则或重新裁决语义。

```sh
set -eu
for n in 1 2 3; do
  dir="runs/fineract-sol-stability/round-$n"
  python3 benchmark/fineract/verify_run.py "$dir" --with-open-questions | diff - "$dir/RESULTS.json"
done
```

## 执行记录

第二轮生成 A 组在进度消息后继续补充了依据和预期。复核前重新按最终文件冻结，全部 21 份归档规则均与生成会话最终输出逐字一致。第一轮精简度复核曾因长时间没有进度启动同配置备用会话，采用先完成且通过校验的原会话结果，备用会话在交付前停止。第一轮精简度复核和第二轮覆盖复核均在写入、校验并报告结果后由主会话结束。所有轮次只采用一份覆盖复核和一份精简度复核。
