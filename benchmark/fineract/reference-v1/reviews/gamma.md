# Reference merge for three Fineract PRs

| Owning PR | Source sample | Draft rules | Reference rules | Pending questions | Reference file |
| --- | --- | ---: | ---: | ---: | --- |
| #6078 | E3-02 | 11 | 10 | 2 | [PR-6078.json](PR-6078.json) |
| #5776 | E3-01 | 8 | 6 | 4 | [PR-5776.json](PR-5776.json) |
| #4885 | E3-04 | 7 | 8 | 6 | [PR-4885.json](PR-4885.json) |

Each rule counts one observable commitment of its owning PR. Checks preserve distinct outcomes that could fail independently. Entity, condition and input variants share the underlying rule. Evidence points to physical lines in the supplied source files under `sources/<sample>/`. A test citation identifies a contemporary assertion or setup. An inference states the argument linking source behavior to the expected result and identifies its limits where material.

## PR #6078 · Execute Standing Instruction

| Drafts | Decision | Reference and evidence strength |
| --- | --- | --- |
| E3-02-D01, E3-02-D06 | Merge mandate skips, destination conflict replay and run failures as the complementary cases of one failure policy. | PR-6078-R01. Commit requirements and scheduler tests support preserving payable siblings. The exact lock retry count comes from the requirement. Unit tests support classifying infrastructure failures and fatal errors. |
| E3-02-D02 | Retain the execution-history contract. Move the exact successful error representation to pending. | PR-6078-R02 and Q02. Assertions support amounts for transfers, durable statuses, diagnostic handling and the 500-character cap. Zero recorded for a failed attempt and tenant local time are explicit in the requirement and backed by the factory. |
| E3-02-D03 | Retain committed-payment idempotency. Include same-day retries and rollback as distinct checks. | PR-6078-R03. The date-claim requirement and mocked denied claim establish the no-op after a committed prior transfer. Transactional placement supports later attempts after rollback. |
| E3-02-D04 | Retain reachability after the due set shrinks. | PR-6078-R04. Direct integration assertions cover later pages for a single source, several partitions, history counts and the total credited to a shared destination. |
| E3-02-D05 | Retain same-source precedence as a distinct contract from finding later pages. | PR-6078-R05. The requirement explicitly changes priority order. The integration fixture demonstrates contested funds in sequence. The exact ascending-ID tie-break and applying it across pages follow from the query. |
| E3-02-D07 | Retain the common business date for periodic evaluation and transfer dating. Split the installment comparison clock into pending with part of D10. | PR-6078-R06 and Q01. The date requirement and tests cover the worker and transfer. The writer directly links account types and transfer purpose to the mandate. |
| E3-02-D08 | Retain candidate eligibility and the no-work outcome. Share the same-date boundary with R03. | PR-6078-R07. Retained selection predicates support the start-inclusive and end-exclusive window. Processor and reader assertions support filtered and empty results. |
| E3-02-D09 | Retain periodic recurrence as one contract across calendar and interval variants. | PR-6078-R08. The requirement and contemporary shorter-month test support month-end fallback. Calendar and interval edges follow from the retained recurrence calculation. |
| E3-02-D10 | Retain timing and amount selection for loan dues. Move the divergent clock to pending with part of D07. | PR-6078-R09 and Q01. Contemporary assertions cover fixed and dues amounts and due/overdue/future installments. The amount and recurrence selections are independent checks. |
| E3-02-D11 | Retain the savings opt-in and fee-covered payment. Fold full coverage, reduced coverage, and zero coverage into separate checks. | PR-6078-R10. The commit requirement, fee fixtures and history test support the rule. The no-coverage writer fixture mocks execution and establishes the amount attempted. Actual underfunded failure follows from that attempt and R01. |

Q01 preserves the conflict between the common-date requirement and the processor's explicit tenant-local installment comparison. Q02 preserves the success diagnostic change from the prior empty-string assertion to the new null-valued factory. Worker routing, transaction manager wiring, tuneable chunk or partition sizing and database compose settings explain the rules as implementation context. They add no separate payment commitment.

## PR #5776 · Working Capital datatables

| Drafts | Decision | Reference and evidence strength |
| --- | --- | --- |
| E3-01-D01, E3-01-D05 | Merge lifecycle events that change membership in the entity's registered datatable listing. | PR-5776-R01. Both Working Capital entities, both Term Loan comparisons, deregistration, re-registration and deletion have direct filtered assertions. The unfiltered listing follows from the documented registered-only list. |
| E3-01-D02 | Retain cardinality and parent-link metadata. | PR-5776-R02. Both entities have metadata and duplicate-rejection assertions. The omitted default and ability to have several entries are documented. The multi-row scenarios use one created entry each. |
| E3-01-D03, E3-01-D04 | Merge entry management by cardinality. Keep all CRUD actions, row targeting, and collection deletion as distinct checks. | PR-5776-R03. Both cardinalities and entities have direct CRUD examples. The API documentation establishes the default raw row object and parent-wide deletion. The row-specific contract supports preserving sibling entries, a boundary the scenarios do not exercise. |
| E3-01-D06 | Retain ordinary schema changes as distinct from protection of generated identifiers. | PR-5776-R04. Added, renamed and dropped columns are visible in both test variants, using ordinary update bodies that omit the application table. |
| E3-01-D07 | Retain reserved identifiers across both entities, grouping name and operation variants. Move the exact generated-link update status to pending. | PR-5776-R05 and Q01–Q02. Creation and `id` update have direct 400 assertions. Entity-link update rejection and its diagnostic are established. The tests describe a conflict between current 403 and intended 400. |
| E3-01-D08 | Retain authorization and the entity-specific row scope. | PR-5776-R06. Documentation establishes permission and hierarchy requirements. The new data-scoping cases connect the loan to the borrower's office and loan products to a product-ID lookup. No denial scenario is supplied. |

Q03 preserves concrete gaps in failure responses and raw empty results. Q04 preserves registration lifecycle questions beyond list membership. The unchanged generic query shapes and OpenAPI presentation edits supply context for API access. The packet provides no normative Working Capital lifecycle datatable requirement, parent-deletion cascade or advanced query outcome to promote into a rule.

## PR #4885 · Savings accruals

| Drafts | Decision | Reference and evidence strength |
| --- | --- | --- |
| E3-04-D01 | Retain the scheduler entry point and configuration. | PR-4885-R01. The requirement calls for the job and tests invoke it by name. The tenant seed supports its initial activation state and editable default schedule, and the tasklet supports the business-date cutoff. |
| E3-04-D02 | Retain the permission catalog entry as an installation outcome. Keep enforcement pending. | PR-4885-R02 and Q05. The permission seed intentionally defines the action and maker-checker setting. No authorization assertion or binding to scheduler execution appears in the packet. |
| E3-04-D03 | Retain status and accounting-rule eligibility. Move the disputed mapping gate and less certain selection variants to pending. | PR-4885-R03 and Q01–Q02. Tests directly cover funded active savings and mapped active overdraft. Exclusion of other statuses and accounting rules follows from the job's mandatory selection filters. |
| E3-04-D04 | Retain catch-up and the savings accrual transaction as one posting commitment. | PR-4885-R04 and Q03. The integrated funded fixture supplies classification and a count range. Activation fallback, period dating and skipping a wholly unfunded period are supported by the explicit generation inputs and guard. Exact endpoint inclusion remains pending. |
| E3-04-D05 | Retain sequential repeat-run behavior independently from first-time generation. | PR-4885-R05 and Q04. The existing-period and existing-transaction checks support the inferred scope. Reversal, corrected data and concurrency lack equivalent evidence. |
| E3-04-D06 | Retain calculation and amount checks. Group changes in balance sign, numeric fixture values and arithmetic assertions under the amount rule. | PR-4885-R06 and Q03. Tests establish amount and total for the supplied constant-balance fixtures. Configuration and rate permutations beyond those fixtures remain pending. |
| E3-04-D07 | Retain GL recognition with the two linked sign-based account pairs and separate debit and credit checks. Move the missing-mapping result to pending. | PR-4885-R07 and Q01. The linked journal tests verify both pairs and the processor supplies the common debit and credit amount. The written fallback and early account skip conflict. |
| No draft rule | Add the account failure and scheduler result as an independently failing outcome. | PR-4885-R08 and Q06. Deliberate per-account exception handling, progress through the remaining accounts and an aggregate job error support the inference. Survival of individual journals and savings transactions is unverified. |

Q01 preserves the explicit missing-mapping fallback and the contradictory early gate, including the possibility that it also suppresses positive-balance accruals. The packet gives no exact fallback GL account IDs. Q02–Q04 preserve eligibility, period, rounding, progress, correction, settlement and balance gaps. Internal schema fields and posting interval machinery explain how recognition is attempted but do not add separate business commitments.
