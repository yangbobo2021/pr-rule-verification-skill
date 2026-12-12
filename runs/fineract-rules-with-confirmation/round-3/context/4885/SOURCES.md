# #4885 的同期上下文

两个片段取自 [#4885 的合入提交](https://github.com/apache/fineract/commit/b349cf68317c00841a8e88430dc94d0a72850bc8)，时间为 2025-08-20 UTC。项目同时有贷款计提任务和储蓄利息入账任务。两个片段记录了同一开发快照中两种相关任务的处理方式，供生成者判断哪些惯例适用于新增的储蓄计提任务。片段开头的数字为上游文件行号，规则 JSON 的引用为片段自身的行号。

- [Loan-accrual-jobs.txt](Loan-accrual-jobs.txt) 对应 [LoanAccrualsProcessingServiceImpl.java](https://github.com/apache/fineract/blob/b349cf68317c00841a8e88430dc94d0a72850bc8/fineract-provider/src/main/java/org/apache/fineract/portfolio/loanaccount/service/LoanAccrualsProcessingServiceImpl.java#L119-L199)。
- [Savings-interest-posting-job.txt](Savings-interest-posting-job.txt) 对应 [SavingsSchedularInterestPoster.java](https://github.com/apache/fineract/blob/b349cf68317c00841a8e88430dc94d0a72850bc8/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/service/SavingsSchedularInterestPoster.java#L64-L97)。
