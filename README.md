# PR Rule Verification Skill

从功能 PR 提取有依据、可验证的业务规则，再用这些规则检查实现。项目同时保存分阶段评估 Skill 的方法和可复查的固定样本。

## 使用

在能读取项目文件的 Agent 中指定功能 PR、固定提交和验收材料，并让它使用 [Skill](pr-rule-verification/SKILL.md)。例如：

> 使用 PR rule verification 分析当前功能 PR。根据需求、代码差异和测试，直接交付与改动紧密相关、值得做形式化验证的业务规则，并写清适用条件和依据。预期明确时写成规则，有实质分歧时把需决定的问题和可观察的选项写在同一清单里。

规则确定后，可以继续调用同一 Skill 进行源码建模、独立复核和有界检查。建模工具随项目和规则选择。

## 基准

[Fineract 七例 v0](benchmark/fineract/frozen-v0/PROTOCOL.md) 固定了同期开发材料、独立的缺陷评估材料和判定标准。首次评估聚焦规则提取。运行者按照协议只分发对应阶段的材料。 [首次规则提取结果](runs/fineract-v0-rules-2026-12-12/README.md)。 [两项单阶段改动的盲测](runs/fineract-v0-stage-variants-2026-12-12/README.md)。 [v2 规则覆盖回归](runs/fineract-rule-coverage-v2/README.md)。 [V2 精简版盲测](runs/fineract-rule-coverage-v2-compact/README.md)。

### 后续优化的验收标准

让 Skill 根据功能实现 PR、同期需求、代码差异和测试，直接交付最终业务规则。重点是本次改动可能影响、出错后有明确业务后果、且值得投入形式化验证成本的行为。规则数量随 PR 的实际改动而定。每项写清适用条件、触发操作和依据。证据足以支持一个预期时写成确定规则。存在影响结果的合理分歧时，标记为待确认并写清每个选项会产生的结果。

冻结输出后，独立复核两项结果。

1. **精简度**。逐条复核规则是否与 PR 紧密相关、是否有独立的验证价值、是否可以合并重复判据。记录每个 PR 的规则数和不必要的验证项。
2. **缺陷覆盖**。用冻结清单逐例判断历史错误是否违背确定规则，或是否落在一个具体待确认项内且至少一个已列选项会判错。两种覆盖都计入总数，分别记录，目标为 7/7。历史缺陷和修复材料在清单冻结后才用于覆盖复核。

[本轮待确认规则评测](runs/fineract-rules-with-confirmation/README.md)和[此前五轮评测](runs/fineract-final-rules/README.md)保存了冻结规则、独立复核和可重算的统计。

[GPT-6.2 SOL 三轮稳定性测试](runs/fineract-sol-stability/README.md)固定同一版 Skill，三轮均从头提取七个 PR 的规则并独立复核。[合并规则时保留各自触发条件的复测](runs/fineract-sol-check-scope/README.md)记录一次针对性优化和三轮完整对照。

本仓库的 Skill 和评估工具使用 Apache-2.0。Fineract 差异和提交材料来自 Apache Fineract，源位置与许可见 [数据来源](benchmark/fineract/frozen-v0/SOURCES.md) 和 [NOTICE](NOTICE)。
