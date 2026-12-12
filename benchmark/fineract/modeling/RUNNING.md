# 如何执行和复核

## 运行一份模型

准备 Java 和 tla2tools.jar。本次环境使用 Temurin 21.0.5 和 TLC2 2026.12.06.053005，JAR 的 SHA-256 为 `28db9aefb82351b746c3d87cfab58a9c82ae704ebcc9ee7544b79e68462d6f1b`。仓库不分发 JAR。以下命令均从 Skill 仓库根目录执行。

```sh
export TLC_JAVA=/path/to/java
export TLA2TOOLS_JAR=/path/to/tla2tools.jar
python3 benchmark/fineract/modeling/test_runner.py
python3 rule-to-tla/scripts/check.py runs/fineract-modeling/v0/E3-01/model /tmp/fineract-E3-01-v0
```

选择一个还不存在的输出目录。程序逐次从模型文件复制到临时目录运行。先用 Model.cfg 检查类型并走完有界状态图，再对 checks.json 的每个探针和业务断言单独启动 TLC，保留首个反例。这样某条失败不会挡住其余检查。每次调用保留 run.cfg、tlc.log 和存在时的 trace.json。results.json 保存命令、各文件摘要、状态数、队列、运行时间和逐项结论。日志中只把本机工作目录、个人主目录、临时目录和 JAR 路径换为占位符。

| 业务结论 | 解释 |
| --- | --- |
| pass | 反向探针找到了触发状态，业务断言遍历完成且未违反 |
| violation | 触发可达，业务断言有一条失败轨迹 |
| unreached | 反向探针和业务断言都通过，声明的检查点没有出现 |
| inconsistent | 反向探针没找到触发状态，但业务断言却失败，需要检查配对或谓词 |
| error | 类型、语法、执行、超时或证据问题使检查无法成立 |

命令退出码 0 表示全部通过，1 表示有业务违例，2 表示至少一项不可达、配对不一致或执行问题。请先阅读逐项状态。**探针日志出现违反是触发可达的证据，不属于业务违例。** 类型检查完成只说明走完当前有界模型。独立复核还需要检查探针是否真的指向承诺的情形，断言是否可能绕开失败路径。多个违例状态可能来自同一现象。

同一业务断言可以在多个场景下生效。例如两种失败都要求保存相同的失败记录，两个场景分别检查是否能触发，断言在完整状态图上只运行一次。一条记录对应一个场景与断言的组合。统计里 `checks` 是组合数，`unique_invariants` 是不同业务断言数。共享断言若被违反，需读实际轨迹确认由哪一种场景触发。不同待确认选项必须分别写断言。

### 失败是否出现在对应的条件下

对每项失败再检查 `Separate == Unreached \/ OriginalInvariant`。只有当检查条件和违例出现在同一状态，该式才会为假。输出中 `status` 为 `violation` 表示找到这样的状态，`same_first_trace` 表示找到的轨迹与原断言首条轨迹完全相同。这项补查可以发现条件和断言配错的问题。条件本身是否符合业务仍需读源码和规则。参见[第一轮](../../../runs/fineract-modeling/v0/SCOPE.json)和[第二轮](../../../runs/fineract-modeling/v1/SCOPE.json)的补查结果。

```sh
python3 -B benchmark/fineract/modeling/scope.py v1 --output /tmp/paired
python3 -B benchmark/fineract/modeling/scope.py v1 --inspect /tmp/paired
python3 -B benchmark/fineract/modeling/scope.py v1 --inspect runs/fineract-modeling/v1/scope
```

第三条命令直接核对归档的交叉检查，不启动 TLC。每次检查保留原模型及补充模块摘要、配置、日志和反例。`compare.py` 对每一轮重算这些结果，分别汇总条件与失败同时出现的次数、首条反例也相同的次数。两项统计都只说明模型中的检查是否对准，历史缺陷的匹配另行评估。

## 重建一条原始检查

将对应 model 下全部 .tla 和一份 evidence 下的 run.cfg 复制到一个干净目录。进入该目录后运行以下命令。若只运行 Model.cfg，得到的是类型和可达状态统计，业务断言须使用对应的 run.cfg。

```sh
"$TLC_JAVA" -Xmx768m -XX:+UseParallelGC -cp "$TLA2TOOLS_JAR" tlc2.TLC \
  -workers 1 -seed 0 -fp 0 -noGenerateSpecTE -metadir states \
  -config run.cfg -dumpTrace json trace.json Model.tla
```

TLC 首次遇到不变式违反时返回 12。首反例运行的状态数仅表示找到它之前的搜索工作量。报告中每个模型的总状态数只取 TypeOK 完整运行的一次去重计数。时间统计包括检查点和业务断言的多次 Java 启动，不包括阅读源码、建模或人工判断。

第三轮 E3-06 的修复后模型在检查全年逐日递归时遇到 [Java 栈溢出](../../../runs/fineract-modeling/controls/v2/E3-06/attempts/default-stack/CalendarInterest/tlc.log)。该次属于执行错误。重新运行时仅将此对照的 JVM 线程栈设为 16 MiB。直接重跑该修复模型时给 `check.py` 添加 `--stack-mb 16`，手动调用 Java 则在 `tlc2.TLC` 前加 `-Xss16m`。归档复跑从原命令读取这个参数，场景检查的前后两版使用相同的栈设置。模型、检查、输入、堆大小和超时都未调整。

## 重新准备盲测

如果工作目录只有近期历史，可以在独立临时目录下载这 14 个固定提交。下列命令已在空目录验证，七份源码索引均与[输入清单](inputs.json)相同，每份修复提交的第一个父提交也与清单一致。已具备这些对象的仓库可直接跳到导出步骤。

```sh
sources=$(mktemp -d)
git init --bare --quiet "$sources"
python3 -B - "$sources" <<'PY'
import json, subprocess, sys
from pathlib import Path
cases = json.loads(Path('benchmark/fineract/modeling/inputs.json').read_text())
commits = [row[key] for row in cases.values() for key in ('revision', 'control_revision')]
subprocess.run(['git', '-C', sys.argv[1], 'fetch', '--no-tags', '--depth=1',
                'https://github.com/apache/fineract.git', *commits], check=True)
PY
```

以下命令中的 `/path/to/fineract` 也可以换成上一步的 `"$sources"`。这个目录仅用于读取源码对象，不会切换现有工作区的提交。

使用 [prepare.py](prepare.py) 和[实验方案](PROTOCOL.md)导出每个版本。建模者只接收一个新导出的文件夹，配上与本地环境一致的 `tlc` 命令和 JAR。评估材料、其他模型、旧版结果和修复提交均放在外面。若已在本地设置上面的两个环境变量，可在导出的文件夹创建下列启动脚本并赋予执行权限。

```sh
#!/bin/sh
exec "$TLC_JAVA" -Xmx768m -XX:+UseParallelGC -cp "$TLA2TOOLS_JAR" tlc2.TLC \
  -workers 1 -seed 0 -fp 0 -noGenerateSpecTE "$@"
```

[TASK.txt](TASK.txt)、[REVIEW.txt](REVIEW.txt) 和 [ASSESS.txt](ASSESS.txt) 是三个阶段各自使用的任务说明。复核包只增加冻结模型和证据。进入历史对照后才提供独立复核意见、样本现象和源码改动。

以下命令从公开归档重建建模、盲审和历史对照人员分别看到的材料。每次提供独立目录。只有第三条命令会写入后续修复材料。

```sh
python3 -B benchmark/fineract/modeling/prepare.py /path/to/fineract E3-04 /tmp/author --skill v0
python3 -B benchmark/fineract/modeling/review_packet.py review /path/to/fineract E3-04 /tmp/review --skill v0
python3 -B benchmark/fineract/modeling/review_packet.py assess /path/to/fineract E3-04 /tmp/assessment --skill v0
```

第三轮先让单独的读码者写一份路径说明，完成后将其交给另一个建模会话。两个会话都看不到历史对照。下列第一条命令仅准备阅读材料。等读码者交付 PATHS.md 后再运行第二条命令。

```sh
python3 -B benchmark/fineract/modeling/prepare.py /path/to/fineract E3-04 /tmp/reader --skill v2 --map-only
python3 -B benchmark/fineract/modeling/prepare.py /path/to/fineract E3-04 /tmp/author --skill v2 --paths /tmp/reader/PATHS.md
```

省略 `--paths` 时使用第三轮归档的原始 PATHS.md。review_packet.py 的盲审包没有这份说明，仍由独立复核者根据源码判断。

补充对照使用 `--skill v3`。建模者额外收到 `feature/` 下的同期功能 PR 材料。每项材料的文件名和摘要与原始盲测包逐一核对。修复提交只在历史对照时提供。模型复核者仍根据同一条规则和固定生产源码独立判断，不接收建模者的附加材料。每轮的任务差异见[第三轮方案](../../../runs/fineract-modeling/v2/PLAN.md)和[补充对照](../../../runs/fineract-modeling/v3/PLAN.md)。

```sh
python3 -B benchmark/fineract/modeling/prepare.py /path/to/fineract E3-03 /tmp/author-with-pr --skill v3
```

评估和修复对照会用到前一阶段的报告。重建工具根据[交付时的原文与摘要](../../../runs/fineract-modeling/handoff/README.md)恢复各自的报告文件。对外展示的链接有时已转为固定提交地址，重建时仍以原始材料包为准。

## 核对归档或重新执行

从仓库根目录运行 `python3 -B benchmark/fineract/modeling/compare.py`，依次核对已归档的七例输入、盲测、计时、历史评估和修复对照，输出各轮新增、漏掉和仍有其他违例的案例。该命令只读取现有证据，无需 Java。也可以指定 `compare.py v0 v1` 比较前两轮。要让 TLC 重新计算，请用下面的 `--replay`。

```sh
python3 -B benchmark/fineract/modeling/verify.py v0
python3 -B benchmark/fineract/modeling/verify.py v1
python3 -B benchmark/fineract/modeling/verify.py v2
python3 -B benchmark/fineract/modeling/verify.py v3
python3 -B benchmark/fineract/modeling/verify.py v0 --case E3-04 --replay /tmp/replay
```

默认核对规则与版本摘要、原模型、运行配置、日志、状态数、触发证据、业务判定及评分，输出 JSON。加 `--evidence-only` 只核对 TLC 证据。加 `--replay` 选择新目录，使用环境变量指定的 Java 和 TLC 重新运行，并比较逐项结论和完整状态数。省略 `--case` 就会逐例执行整轮。反例成立时校验脚本仍能成功返回。脚本能核对归档内部一致性，是否与业务含义相符由独立复核和历史对照判断。

## 更具体的轨迹

一条业务断言可能有多种失败。历史对照者可以在 `observer/Observer.tla` 中引用 `EXTENDS Model`，把已有失败限定到更小的场景。例如查询 `OriginalCheck` 失败且处于 `Selected` 场景的状态，可检查 `Observe == Selected => OriginalCheck`。初态、转移、原始检查和输入边界必须保持原样。Observer.cfg 仅在原配置末尾增加 `INVARIANT Observe`。复核者仍需读谓词，确认观察没有增添行为。按下面的方式重跑。

```sh
python3 -B benchmark/fineract/modeling/observe.py "$CASE_DIR" "$ORIGINAL_INVARIANT" /tmp/observer-evidence
```

上述命令只接受已有业务违例，退出码与单模型检查相同。每次运行在新目录保留配置、日志、输出摘要以及存在时的轨迹。只为完成后续对照新加的观察不会增加原模型检查项数。

## 时间和重复性

首次运行时其他建模任务可能也在调用 Java。另用以下命令按样本顺序单独复跑每轮，记录第二次测量值。第二个命令还比较原始检查的每项状态计数和 JSON 轨迹内容。计时排除历史对照的额外观察和补跑的诊断。

```sh
python3 -B benchmark/fineract/modeling/verify.py v0 --replay /tmp/serial-replay
python3 -B benchmark/fineract/modeling/measure.py v0 /tmp/serial-replay
```

将 v0 改为 v1、v2 或 v3 即可复跑对应轮次。JAR、Java 版本、输入、命令参数和探针顺序均须与原记录一致。输出中的 `first_seconds` 与 `serial_seconds` 是所有原始检查分次启动 Java 的总秒数，`serial_graph_seconds` 单列第二次测量里完整走一遍类型状态图的耗时。每个 `MEASUREMENT.json` 给出这两次测量的汇总。运行时间随机器负载波动。

归档中的第二次测量按模型逐份串行执行，再相加。部分模型复跑时另有独立建模调试或对照任务占用机器。总秒数可用于估计本次计算成本，不用于给不同做法排速度名次。

初版有三项诊断已写在模型中，建模者没有把它们列入统一执行清单。复核后单独补跑，保存在 [E3-01](../../../runs/fineract-modeling/v0/E3-01/diagnostics) 和 [E3-04](../../../runs/fineract-modeling/v0/E3-04/diagnostics)。按上文的原始检查命令使用各自 run.cfg 即可复现。这些诊断不提高历史得分。

## 修复后模型对照

盲测和评估完成后，给新的 SOL 会话提供[对照任务](CONTROL.txt)、修复前模型与评估、修复前源码和生产文件差异。另请它交付 `focus/Trigger.tla`，继承原模型并定义 `TriggerAbsent`，仅据输入和真实触发条件判断原场景是否尚未发生。它不能依赖期望值或原断言结果。每份 CONTROL.md 是建模者对这个局部改动的说明，文中的 model、out、src 和 control 指当时收到的任务包路径。存档把修复前模型留在原版本目录，将 out 里的修复后实现放在 controls 下各例的 model 目录。随后统一重跑原清单及场景检查。

```sh
python3 -B benchmark/fineract/modeling/review_packet.py control /path/to/fineract E3-04 /tmp/control-packet --skill v0
python3 -B benchmark/fineract/modeling/controls.py v0
python3 -B benchmark/fineract/modeling/controls.py v0 --case E3-04 --replay /tmp/check-controls
```

默认校验本轮所有命中样本。加 `--replay` 重新运行修复后模型的全部原始检查，并在修复前后模型上分别运行同一特定场景的检查。完整重跑修复前清单使用上文的 verify.py。脚本比较配置与检查清单的字节、原模型到修复模型的逐行差异、模块摘要、各自的运行配置和证据。通过 model.patch 检查修改是否只涉及源码变化，仍需对照原文。

对照结果的数组按修复前、修复后排列。

- `full_property` 记录原业务断言在所有输入上的结果。
- `trigger` 检查原场景仍可达。两边都需违反 TriggerAbsent。
- `property` 检查 `WhenTriggered == TriggerAbsent \/ OriginalInvariant`，将原断言限制到该场景。若有原只读观察，`observer` 还会使用同一份观察文件复跑。
- `matched_change` 要求同一场景两次均能触发，场景断言和已有的只读观察都从有反例变为穷尽通过。该结论只适用于所选场景，完整业务断言在其他输入下仍可能失败。

触发条件需要在检查结果的同一个状态成立。若只在写入前检查触发，而断言只在提交后生效，两者可能从不相交。对照还要求修复前的组合检查确实给出原来的反例。第一轮的 [E3-01](../../../runs/fineract-modeling/controls/v0/E3-01/CONTROL.md) 记录了两个时点的区别。

部分对照另有更细的检查，用来区分原问题与同一断言覆盖的其他问题。使用下面的命令核对或重跑 `focus/diagnostics.json` 中的检查。它们不改变盲测结果和 `matched_change` 的判定。

```sh
python3 -B benchmark/fineract/modeling/controls.py v1 --extra
python3 -B benchmark/fineract/modeling/controls.py v1 --extra --replay /tmp/replay-details
```

以下命令重新执行一轮的修复对照，随后将两次运行的逐项判定、状态数和所有反例 JSON 做完整比较。需要使用相同环境。归档中的 `controls/v1/REPLAY.json` 只保存复核通过的调用次数，另列完整模型、特定场景和细分诊断。第二次执行的日志在指定目录生成，未重复提交。

```sh
python3 -B benchmark/fineract/modeling/controls.py v1 --replay /tmp/control-rerun
python3 -B benchmark/fineract/modeling/controls.py v1 --extra --replay /tmp/control-details
python3 -B benchmark/fineract/modeling/measure.py v1 /tmp/control-rerun --controls --extra-dir /tmp/control-details
```
