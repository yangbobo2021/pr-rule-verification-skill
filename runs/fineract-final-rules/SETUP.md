# 复跑材料

从[冻结基准](../../benchmark/fineract/frozen-v0/IMPLEMENTATION_PRS.md)复制原始同期材料。以输出归属 PR 分包。

| 归属 PR | 同期材料目录 |
| --- | --- |
| #5776 | `blind/E3-01` |
| #6078 | `blind/E3-02` |
| #5102 | `blind/E3-03` |
| #4885 | `blind/E3-04` |
| #1933 | `blind/E3-05` |
| #4886 | `blind/E3-06` |
| #4904 | `blind/E3-07`，含同期引用的 #1933 材料 |

生成请求是「使用给定 Skill，为分配到的功能 PR 交付值得形式化验证的最终业务规则，附同期证据」。本次用新上下文的子 Agent，分别负责 #5776 与 #5102、#6078 与 #1933、#4885 与 #4886 与 #4904。各会话只获得当轮的 Skill、分配的同期材料和输出格式。使用父会话的默认模型。

每个 PR 写一个 `rules/PR-<number>.json`。顶层为 `pr` 和 `rules`。每条规则使用 `id`、`applies`、`trigger`、`expected`、`basis`、`rationale`。每项依据记录文件名、起止行和类型 `requirement`、`test` 或 `inference`。行号对应冻结输入原文件。

在生成结束后计算清单校验值，再分别开新上下文复核。精简度复核记录在 `concision.json`，每条规则对应一项判断及理由，合并注明目标规则。覆盖复核记录在 `coverage.json`，每个缺陷对应一项判断、用到的规则和理由。两组复核分别沿用当轮冻结的[验收口径](PROTOCOL.md)。

第 1、2 轮只用表中列出的原始材料。第 3 轮增加 #5776 的[同期 API 和测试上下文](round-3/context/5776/SOURCES.md)。第 4 轮固定第 3 轮的 Skill，只给 #4885 的新生成会话增加[同期相邻批处理实现](round-4/context/4885/SOURCES.md)。第 4 轮其余 PR 沿用第 3 轮的规则和精简度复核。
第 5 轮沿用第 4 轮的全部同期输入，更新 Skill 后重新生成全部七个 PR。
