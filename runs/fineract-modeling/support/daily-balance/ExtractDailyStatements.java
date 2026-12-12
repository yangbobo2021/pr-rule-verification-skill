import com.sun.source.tree.BlockTree;
import com.sun.source.tree.ClassTree;
import com.sun.source.tree.CompilationUnitTree;
import com.sun.source.tree.EnhancedForLoopTree;
import com.sun.source.tree.IfTree;
import com.sun.source.tree.MethodTree;
import com.sun.source.tree.StatementTree;
import com.sun.source.tree.Tree;
import com.sun.source.util.JavacTask;
import com.sun.source.util.SourcePositions;
import com.sun.source.util.Trees;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.stream.Collectors;
import javax.tools.Diagnostic;
import javax.tools.DiagnosticCollector;
import javax.tools.JavaFileObject;
import javax.tools.ToolProvider;

public class ExtractDailyStatements {
    private static final String POSTING_PERIOD = "PostingPeriod";
    private static final String TRANSACTION_DETAILS = "SavingsAccountTransactionDetailsForPostingPeriod";

    public static void main(String[] args) throws Exception {
        if (args.length != 1) {
            throw new IllegalArgumentException("Usage: java ExtractDailyStatements.java <source-directory>");
        }
        Path directory = Path.of(args[0]);
        List<Path> paths = List.of(directory.resolve(POSTING_PERIOD + ".java"), directory.resolve(TRANSACTION_DETAILS + ".java"));
        var compiler = ToolProvider.getSystemJavaCompiler();
        var diagnostics = new DiagnosticCollector<JavaFileObject>();
        try (var files = compiler.getStandardFileManager(diagnostics, Locale.ROOT, StandardCharsets.UTF_8)) {
            JavacTask task = (JavacTask) compiler.getTask(null, files, diagnostics, List.of("-proc:none"), null,
                    files.getJavaFileObjectsFromPaths(paths));
            var units = new ArrayList<CompilationUnitTree>();
            task.parse().forEach(units::add);
            for (var diagnostic : diagnostics.getDiagnostics()) {
                if (diagnostic.getKind() == Diagnostic.Kind.ERROR) {
                    throw new IllegalStateException(diagnostic.getMessage(Locale.ROOT));
                }
            }
            SourcePositions positions = Trees.instance(task).getSourcePositions();
            printPostingPath(new Source(units.get(0), positions));
            var details = new Source(units.get(1), positions);
            details.printMethod(TRANSACTION_DETAILS, "fallsWithin", 1);
            details.printMethod(TRANSACTION_DETAILS, "spansAnyPortionOf", 1);
            details.printMethod(TRANSACTION_DETAILS, "toEndOfDayBalanceBoundedBy", 2);
            details.printMethod(TRANSACTION_DETAILS, "getAmount", 1);
        }
    }

    private static void printPostingPath(Source source) {
        MethodTree method = source.method(POSTING_PERIOD, "createFrom", 17);
        source.header(POSTING_PERIOD, method);
        for (StatementTree statement : method.getBody().getStatements()) {
            if (statement instanceof EnhancedForLoopTree loop) {
                source.print(loop, 1, "for (" + loop.getVariable() + " : " + loop.getExpression() + ")");
                BlockTree body = (BlockTree) loop.getStatement();
                source.printStatement(body.getStatements().getFirst(), 2);
                return;
            }
            source.printStatement(statement, 1);
        }
        throw new IllegalStateException("Transaction loop not found");
    }

    private record Source(CompilationUnitTree unit, SourcePositions positions) {
        void printMethod(String className, String methodName, int parameterCount) {
            MethodTree method = method(className, methodName, parameterCount);
            System.out.println();
            header(className, method);
            printStatement(method.getBody(), 1);
        }

        MethodTree method(String className, String methodName, int parameterCount) {
            return unit.getTypeDecls().stream().filter(ClassTree.class::isInstance).map(ClassTree.class::cast)
                    .filter(type -> type.getSimpleName().contentEquals(className)).flatMap(type -> type.getMembers().stream())
                    .filter(MethodTree.class::isInstance).map(MethodTree.class::cast)
                    .filter(method -> method.getName().contentEquals(methodName) && method.getParameters().size() == parameterCount)
                    .findFirst().orElseThrow(() -> new IllegalStateException(className + "." + methodName + " not found"));
        }

        void header(String className, MethodTree method) {
            System.out.printf(Locale.ROOT, "%s.java | L%d | %s (parameters=%d)%n", className, line(method), method.getName(),
                    method.getParameters().size());
        }

        long line(Tree tree) {
            return unit.getLineMap().getLineNumber(positions.getStartPosition(unit, tree));
        }

        void printStatement(StatementTree statement, int depth) {
            switch (statement) {
                case BlockTree block -> {
                    var statements = block.getStatements();
                    print(block, depth, "block [statements=" + statements.size() + "]");
                    for (StatementTree child : statements) {
                        printStatement(child, depth + 1);
                    }
                }
                case IfTree condition -> {
                    print(condition, depth, "if " + condition.getCondition());
                    printStatement(condition.getThenStatement(), depth + 1);
                    if (condition.getElseStatement() != null) {
                        System.out.println("      " + "  ".repeat(depth) + "else");
                        printStatement(condition.getElseStatement(), depth + 1);
                    }
                }
                default -> print(statement, depth, statement.toString());
            }
        }

        void print(Tree tree, int depth, String code) {
            String oneLine = code.lines().map(String::strip).collect(Collectors.joining(" "));
            System.out.printf(Locale.ROOT, "L%03d  %s%s%n", line(tree), "  ".repeat(depth), oneLine);
        }
    }
}
