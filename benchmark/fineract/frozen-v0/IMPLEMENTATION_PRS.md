# 实验 3 · 功能实现材料清单

由组织者使用。给提取者的材料应取自表中固定的变更范围和同期文档。对含多个提交的 PR，从首个纳入提交之前的版本对比到该 PR 合入版本。日期按 UTC 记录。

| 样本 | 功能 | 实现 PR | 合入日期 | 固定代码差异 |
| --- | --- | --- | --- | --- |
| E3-01 | 给营运资金贷款挂接附加资料 | [#5776](https://github.com/apache/fineract/pull/5776) | 2026-04-23 | [10c8562 → a7d0f0e](https://github.com/apache/fineract/compare/10c8562252c80b77bcd8ba084b4b74265a95ab76...a7d0f0e5cea4c584e6724a524e956ff0632dd240) |
| E3-02 | 定时转账分组执行 | [#6078](https://github.com/apache/fineract/pull/6078) | 2026-11-04 | [057b855 → 5dc9489](https://github.com/apache/fineract/compare/057b8553e091303ae24f47224eb37f6b57497909...5dc94892bfcf50e523b49e08d8703cf4ab01f0e2) |
| E3-03 | 重排贷款计划时，对尚未支付的费用等重新分期 | [#5102](https://github.com/apache/fineract/pull/5102) | 2025-11-21 | [47e8674 → 5784cb7](https://github.com/apache/fineract/compare/47e8674fa06d2cadf1e31c9ca7ed2eb8edd1fa08...5784cb7edb3bdc1c0f735e027591c64220b741f5) |
| E3-04 | 批量生成储蓄账户的计息记录和账务分录 | [#4885](https://github.com/apache/fineract/pull/4885) | 2025-08-20 | [c936c19 → b349cf6](https://github.com/apache/fineract/compare/c936c19b8516bdc6b73c00598e2f9e88ed6a8f97...b349cf68317c00841a8e88430dc94d0a72850bc8) |
| E3-05 | 储蓄计息计算只读取上次入账后的明细 | [#1933](https://github.com/apache/fineract/pull/1933) | 2021-11-24 | [d82560d → 48e6a41](https://github.com/apache/fineract/compare/d82560d7b34cbdf9075f5b2d3a39080f23c2e133...48e6a41b988d30aa92edbf30a586e5f04331d270) |
| E3-06 | 一个结息周期内同时处理正余额和透支产生的利息 | [#4886](https://github.com/apache/fineract/pull/4886/commits) | 2025-09-04 | [ef1e2e1 → a6fa1ad](https://github.com/apache/fineract/compare/ef1e2e10955a8d27593199458a5aad3e6212d1ad...a6fa1adc99f62af7882930e5b4dbaee01077d7ff) |
| E3-07 | 按早于录入日的业务日期补记储蓄存取款 | [#4904](https://github.com/apache/fineract/pull/4904/commits)、[日期配置 #1933](https://github.com/apache/fineract/pull/1933) | 2025-09-04 | [a6fa1ad → fb8f2f7](https://github.com/apache/fineract/compare/a6fa1adc99f62af7882930e5b4dbaee01077d7ff...fb8f2f7cb6fb8a557fb2a55daff7b81bd308bc61)，日期配置见 E3-05 |

E3-03 的业务代码从 [`747121b`](https://github.com/apache/fineract/commit/747121bbe2536c1c95db72dd20caeb56f7b8bd34) 开始合入，`5784cb7` 是同一个 PR 最后合入的测试提交。以表中的完整提交范围交付。
