# #5776 的同期上下文

三个片段取自 [#5776 的合入提交](https://github.com/apache/fineract/commit/a7d0f0e5cea4c584e6724a524e956ff0632dd240)，时间为 2026-04-23 UTC。原 PR 包提供新增的附加资料关联，相关 API、测试和同类贷款处理补足原有申请操作的同期上下文。片段开头的数字为上游文件行号，规则 JSON 的引用为片段自身的行号。

- [WC-application-API.txt](WC-application-API.txt) 对应 [WorkingCapitalLoanApiResource.java](https://github.com/apache/fineract/blob/a7d0f0e5cea4c584e6724a524e956ff0632dd240/fineract-working-capital-loan/src/main/java/org/apache/fineract/portfolio/workingcapitalloan/api/WorkingCapitalLoanApiResource.java#L138-L195)。
- [WC-application-CRUD-tests.txt](WC-application-CRUD-tests.txt) 对应 [WorkingCapitalLoanApplicationCRUDTest.java](https://github.com/apache/fineract/blob/a7d0f0e5cea4c584e6724a524e956ff0632dd240/integration-tests/src/test/java/org/apache/fineract/integrationtests/WorkingCapitalLoanApplicationCRUDTest.java#L607-L626)。
- [Term-loan-application-service.txt](Term-loan-application-service.txt) 对应 [LoanApplicationWritePlatformServiceJpaRepositoryImpl.java](https://github.com/apache/fineract/blob/a7d0f0e5cea4c584e6724a524e956ff0632dd240/fineract-provider/src/main/java/org/apache/fineract/portfolio/loanaccount/service/LoanApplicationWritePlatformServiceJpaRepositoryImpl.java#L480-L516)。

这些材料支持已有删除操作的条件和同类操作清理所拥有资料的惯例。工作资本贷款的附加资料应随申请如何处理，仍由生成者根据两组同期材料推断。
