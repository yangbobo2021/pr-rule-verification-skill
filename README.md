# PR Rule Verification Skill

从功能 PR 提取有依据、可验证的业务规则，再用这些规则检查实现。项目同时保存分阶段评估 Skill 的方法和可复查的固定样本。

## 使用

在能读取项目文件的 Agent 中指定功能 PR、固定提交和验收材料，并让它使用 [Skill](pr-rule-verification/SKILL.md)。例如：

> 使用 PR rule verification 检查当前 PR。先只看这次开发的需求、代码改动和测试，提取最多三条核心业务规则。需要业务决定的地方单独列出，先交付规则与依据。

规则确定后，可以继续调用同一 Skill 进行源码建模、独立复核和有界检查。建模工具随项目和规则选择。

## 基准

[Fineract 七例 v0](benchmark/fineract/frozen-v0/PROTOCOL.md) 固定了同期开发材料、独立的缺陷评估材料和判定标准。首次评估聚焦规则提取。运行者按照协议只分发对应阶段的材料。 [首次规则提取结果](runs/fineract-v0-rules-2026-12-12/README.md)。 [两项单阶段改动的盲测](runs/fineract-v0-stage-variants-2026-12-12/README.md)。 [v2 规则覆盖回归](runs/fineract-rule-coverage-v2/README.md)。 [V2 精简版盲测](runs/fineract-rule-coverage-v2-compact/README.md)。 [冻结参考规则集及候选对照](runs/fineract-reference-v1-comparison/README.md)。 [参考规则集 v1.1 修订](benchmark/fineract/reference-v1.1/README.md)。

本仓库的 Skill 和评估工具使用 Apache-2.0。Fineract 差异和提交材料来自 Apache Fineract，源位置与许可见 [数据来源](benchmark/fineract/frozen-v0/SOURCES.md) 和 [NOTICE](NOTICE)。
