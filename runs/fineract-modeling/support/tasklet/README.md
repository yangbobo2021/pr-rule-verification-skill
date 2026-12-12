# E3-04 的一项事务前提

**实测正常步骤提交一次，抛出受检异常的步骤回滚一次。** 这个小实验用与历史源码相同的构造方式启动真正的 Spring Batch Tasklet。用内存中的记录器观察提交和回滚回调。没有连接业务数据库，也没有执行 Fineract 服务。

[原作业配置](https://github.com/apache/fineract/blob/13133527347fbdc27cb0852f7370ecd4d0b3f6ae/fineract-savings/src/main/java/org/apache/fineract/portfolio/savings/jobs/addaccrualtransactionforsavings/AddAccrualTransactionForSavingsConfig.java#L39-L53)将事务管理器交给任务步骤。[这个提交的依赖定义](https://github.com/apache/fineract/blob/13133527347fbdc27cb0852f7370ecd4d0b3f6ae/buildSrc/src/main/groovy/org.apache.fineract.dependencies.gradle#L39)导入 Spring Boot 4.1.1。本机 Gradle 缓存中的该版本依赖清单第 194、196 行指定 Spring Batch 6.0.5 和 Spring Framework 7.0.9。 [探针源码](StepProbe.java) · [实际输出及 JAR 摘要](result.log)

| 步骤 | 最终状态 | 启动 | 提交 | 回滚 |
| --- | --- | ---: | ---: | ---: |
| 正常结束 | COMPLETED | 1 | 1 | 0 |
| 抛出受检异常 | FAILED | 1 | 0 | 1 |

本实验核对的是外层步骤遇到异常的默认行为。真实账户会不会共用这个事务还要查服务上的事务传播和异常处理。不能单凭探针推断每个异常都能继续执行后续数据库操作。

复跑时将 Java 21 的 java、javac 放在 PATH 下。需要本地 Gradle 缓存已有 [run.py](run.py) 列出的 JAR。在此目录运行 `python3 run.py`。第二个场景主动抛出异常，日志会有错误堆栈，脚本会检查两次执行的状态和计数。
