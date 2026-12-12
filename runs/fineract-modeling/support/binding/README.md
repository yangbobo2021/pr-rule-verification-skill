# E3-04 的候选账户能读出来吗

历史版本的[账户查询](https://github.com/apache/fineract/blob/13133527347fbdc27cb0852f7370ecd4d0b3f6ae/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/domain/SavingsAccountRepository.java#L101-L112)把 `savingsId` 列在方法参数中，查询正文没有引用它。独立复核提出了一个疑问。如果框架因此拒绝执行查询，模型中两个账户同时进入作业的前提就值得怀疑。

在一张 H2 内存表中写入三条模拟数据。账户 1 和 2 符合条件，账户 3 状态不符。通过 Spring Data JPA 创建实际查询接口，两条查询只差是否使用账户编号这个条件。

| 查询中使用编号 | 传入编号 | 取到的账户 |
| --- | --- | --- |
| 否 | 空 | 1、2 |
| 否 | 1 | 1、2 |
| 是 | 1 | 1 |

三项均与预期相符。这套环境接受未用到的命名参数。原查询还包括产品关联和结果转换。实验没有执行这些代码，也没有复现整轮业务作业。

[程序](BindingProbe.java)使用 Spring Data JPA 4.1.1、Spring Framework 7.0.9、Hibernate 7.4.5.Final 和 H2 2.4.240。查看[实测结果及依赖摘要](result.log)。复跑需 Java 21、Gradle 缓存中已有 [run.py](run.py) 列出的依赖，以及 [H2 2.4.240](https://repo.maven.apache.org/maven2/com/h2database/h2/2.4.240/) 的 JAR。脚本会检查 H2 文件摘要。

```sh
python3 -B run.py /path/to/h2-2.4.240.jar
```
