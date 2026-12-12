// SPDX-License-Identifier: Apache-2.0
import org.springframework.batch.core.job.parameters.JobParameters;
import org.springframework.batch.core.repository.support.ResourcelessJobRepository;
import org.springframework.batch.core.step.builder.StepBuilder;
import org.springframework.batch.infrastructure.item.ExecutionContext;
import org.springframework.batch.infrastructure.repeat.RepeatStatus;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.AbstractPlatformTransactionManager;
import org.springframework.transaction.support.DefaultTransactionStatus;

// Record the platform transaction calls made by an actual Spring Batch step.
// This stand-in has no database, balances, or Fineract business logic.
public final class StepProbe {
    static final class Recorder extends AbstractPlatformTransactionManager {
        int starts, commits, rollbacks;
        protected Object doGetTransaction() { return new Object(); }
        protected void doBegin(Object transaction, TransactionDefinition definition) { starts++; }
        protected void doCommit(DefaultTransactionStatus status) { commits++; }
        protected void doRollback(DefaultTransactionStatus status) { rollbacks++; }
    }

    static void execute(boolean fail) throws Exception {
        var repo = new ResourcelessJobRepository();
        var params = new JobParameters();
        var job = repo.createJobExecution(repo.createJobInstance("probe", params), params, new ExecutionContext());
        var tx = new Recorder();
        var step = new StepBuilder("probe", repo).tasklet((contribution, context) -> {
            if (fail) throw new Exception("deliberate checked exception");
            return RepeatStatus.FINISHED;
        }, tx).build();
        var execution = repo.createStepExecution("probe", job);
        step.execute(execution);
        System.out.printf("checked_exception=%s status=%s starts=%d commits=%d rollbacks=%d%n",
                fail, execution.getStatus(), tx.starts, tx.commits, tx.rollbacks);
        if (tx.starts != 1 || tx.commits != (fail ? 0 : 1) || tx.rollbacks != (fail ? 1 : 0)
                || !execution.getStatus().name().equals(fail ? "FAILED" : "COMPLETED")) {
            throw new AssertionError("Unexpected step outcome");
        }
    }

    public static void main(String[] args) throws Exception {
        execute(false);
        execute(true);
    }
}
