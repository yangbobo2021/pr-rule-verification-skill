import java.time.LocalDate;
import java.util.List;

import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import org.hibernate.cfg.Configuration;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.jpa.repository.support.JpaRepositoryFactory;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

public class BindingProbe {
    @Entity(name="Account")
    @Table(name="accounts")
    public static class Account {
        @Id public Long id;
        public int status, accountingRule;
        public LocalDate activeSince;
        public Account() {}
        Account(long id, int status) {
            this.id = id;
            this.status = status;
            this.accountingRule = 2;
            this.activeSince = LocalDate.of(2025, 1, 1);
        }
    }

    public interface Queries extends Repository<Account,Long> {
        @Query("select a.id from Account a where a.status=:status and a.accountingRule=:accountingRule "
               + "and a.activeSince <= :tillDate order by a.id")
        List<Long> all(@Param("tillDate") LocalDate date, @Param("savingsId") Long savingsId,
                       @Param("status") Integer status, @Param("accountingRule") Integer rule);

        @Query("select a.id from Account a where a.status=:status and a.accountingRule=:accountingRule "
               + "and a.activeSince <= :tillDate and a.id=:savingsId order by a.id")
        List<Long> selected(@Param("tillDate") LocalDate date, @Param("savingsId") Long savingsId,
                            @Param("status") Integer status, @Param("accountingRule") Integer rule);
    }

    public static void main(String[] args) {
        Configuration config = new Configuration().addAnnotatedClass(Account.class);
        config.setProperty("hibernate.connection.url", "jdbc:h2:mem:bindings");
        config.setProperty("hibernate.hbm2ddl.auto", "create");
        try (var factory = config.buildSessionFactory(); var em = factory.createEntityManager()) {
            em.getTransaction().begin();
            em.persist(new Account(1L, 1));
            em.persist(new Account(2L, 1));
            em.persist(new Account(3L, 0));
            em.getTransaction().commit();
            var queries = new JpaRepositoryFactory(em).getRepository(Queries.class);
            var day = LocalDate.of(2025, 1, 20);
            var ids = List.of(1L,2L);
            var missing = queries.all(day, null, 1, 2);
            var ignored = queries.all(day, 1L, 1, 2);
            var selected = queries.selected(day, 1L, 1, 2);
            System.out.println("unreferenced null = " + missing);
            System.out.println("unreferenced 1 = " + ignored);
            System.out.println("referenced 1 = " + selected);
            if (!missing.equals(ids) || !ignored.equals(ids) || !selected.equals(List.of(1L))) {
                throw new AssertionError("Unexpected parameter handling");
            }
        }
    }
}
