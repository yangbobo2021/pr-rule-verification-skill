# 实验 3 · 业务补充规则

以下规则由本轮模拟业务负责人根据 Fineract 的产品定义和已有流程作出，作为本次试验的判据。实际业务采用由项目业务负责人确认。本批规则在独立覆盖复核前固定，来源分类为「业务补充」。

## BS-01 · 删除申请时一并清理该申请专属的附加资料

- **条件与动作**　有权限的操作者删除一份已提交、待审批且符合其他删除条件的营运资金贷款申请。这份申请有通过贷款 ID 关联的专属附加资料，包括按配置必填的资料。
- **可观察结果**　删除成功后，申请及其附加资料条目一并消失。同一张资料表的定义和其他申请的条目保持原样。删除中途失败时，申请和关联资料须一起保留。
- **业务选择和依据**　附加资料条目与申请备注一样，只属于本次申请。必填配置约束申请办理所需资料。删除时以整份申请及其所属数据为单位，既保留共享定义和其他申请的数据，也避免只删掉其中一部分。当前实现的删除状态检查、备注和子记录处理支持这项选择。[营运资金贷款申请删除](https://github.com/apache/fineract/blob/98fa00773b22bec7c7373e7de1b0eec542d888bf/fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/service/WorkingCapitalLoanApplicationWritePlatformServiceImpl.java#L156) · [数据表条目删除接口](https://github.com/apache/fineract/blob/98fa00773b22bec7c7373e7de1b0eec542d888bf/fineract-core/src/main/java/org/apache/fineract/infrastructure/dataqueries/service/DatatableWriteService.java#L54)

## BS-04 · 单账户计提写入失败时保留同批成功账户的结果

- **条件与动作**　定期储蓄利息计提作业处理多个符合条件、彼此独立的账户。一个账户遇到可归责于该账户的写入失败，例如其会计期间已关账，其他账户具备正常完成的条件。
- **可观察结果**　失败账户本次新增的计提和对应账务记录一起撤回，作业报告该账户的失败。其他成功账户的本次计提和相应账务记录均已保存，作业结束后仍可查询。
- **业务选择和依据**　计提按账户和产品计算，作业负责批量调度。以账户为提交单位可使同一账户的业务记录与账务一致，同时保留其他账户各自完成的结果。当前实现将作业的逐账户提交与收集错误分开，并在本轮结束时报告发生过的错误。规则针对单账户失败。[储蓄计提作业与错误处理](https://github.com/apache/fineract/blob/98fa00773b22bec7c7373e7de1b0eec542d888bf/fineract-provider/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsAccrualWritePlatformServiceImpl.java#L76)

## BS-06 · 季度入账覆盖完整计息期间并按日复利

- **条件与动作**　储蓄产品选择按日终余额计息、每日复利和季度入账。账户在计息期间始终符合普通存款利息条件，季度内可以有多笔有效存款。作业执行到该季度的入账日。
- **可观察结果**　当季各日的日终有效余额都参与计算，存款从其有效日期起进入当日余额。每日利息以日终余额加此前累计应复利的利息为基数，乘以名义年利率与所配计息年天数的商。按产品设置的季度入账日记录完整期间的利息，最终金额按货币精度处理。账户始终为正时，允许透支的配置不会让普通利息漏算。
- **业务选择和依据**　产品独立配置复利频率、入账频率、余额计算口径和一年计息天数。复利按日计，入账按季度组织。日前已累计利息参与后续复利可在项目的日复利逻辑中交叉核对。对年利率 10%、一年按 365 天计的例子，先存 10,000，45 天后再存 10,000 并再计 45 天，保留计算精度到入账时处理，完整期间应得 **373.64**。[储蓄产品设置](https://fineract.apache.org/docs/legacy/#savingsproducts) · [项目每日复利计算](https://github.com/apache/fineract/blob/98fa00773b22bec7c7373e7de1b0eec542d888bf/fineract-core/src/main/java/org/apache/fineract/portfolio/savings/domain/interest/DailyCompoundingPeriod.java#L77)
