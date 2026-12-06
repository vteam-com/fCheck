import 'dart:collection';
import 'dart:io';

import 'package:fcheck/src/analyzer_runner/analysis_file_context.dart';
import 'package:fcheck/src/analyzers/shared/dependency_uri_utils.dart';
import 'package:fcheck/src/fcheck_test_summary.dart';
import 'package:fcheck/src/fcheck_test_visitor.dart';
import 'package:fcheck/src/input_output/path_style_utils.dart';
import 'package:fcheck/src/models/file_metrics.dart';
import 'package:path/path.dart' as p;

/// Counts test cases and collects project imports from [testContexts] in
/// one pass.
///
/// [testContexts] are the test files already parsed for the analysis, so
/// no file is read or parsed a second time. Files with parse errors are
/// skipped, as are files whose syntax tree can't be walked. Only imports
/// found in [analyzedPaths] are kept.
({int testCaseCount, Set<String> importedPaths}) analyzeTestFiles({
  required Iterable<AnalysisFileContext> testContexts,
  required String rootPath,
  required String packageName,
  required Set<String> analyzedPaths,
}) {
  var totalTestCases = 0;
  final importedPaths = <String>{};

  for (final context in testContexts) {
    final unit = context.compilationUnit;
    if (context.hasParseErrors || unit == null) {
      continue;
    }
    try {
      final counter = TestCaseVisitor();
      unit.accept(counter);
      final imports = collectProjectDependencies(
        context,
        rootPath: rootPath,
        packageName: packageName,
      ).where(analyzedPaths.contains);
      totalTestCases += counter.testCaseCount;
      importedPaths.addAll(imports);
    } catch (_) {
      // A test file whose AST can't be walked is skipped, not fatal.
    }
  }

  return (testCaseCount: totalTestCases, importedPaths: importedPaths);
}

/// Resolves which analyzed files are statically exercised by test imports.
///
/// The analysis starts from project files imported by test files, then walks
/// the dependency graph transitively to estimate consumed files, LOC,
/// classes, methods, and top-level functions.
TestConsumptionSummary analyzeTestConsumption({
  required Map<String, List<String>> dependencyGraph,
  required List<FileMetrics> fileMetrics,
  required String analysisRootPath,
  required Set<String> importedPathsSet,
}) {
  if (dependencyGraph.isEmpty || importedPathsSet.isEmpty) {
    return const TestConsumptionSummary.empty();
  }

  final analyzedPaths = dependencyGraph.keys.toSet();
  final queue = Queue<String>()..addAll(importedPathsSet);
  final consumedPathsSet = <String>{};
  while (queue.isNotEmpty) {
    final currentPath = queue.removeFirst();
    if (!consumedPathsSet.add(currentPath)) {
      continue;
    }
    for (final dependency in dependencyGraph[currentPath] ?? const <String>[]) {
      if (!analyzedPaths.contains(dependency) ||
          consumedPathsSet.contains(dependency)) {
        continue;
      }
      queue.add(dependency);
    }
  }

  final metricsByPath = <String, FileMetrics>{
    for (final metric in fileMetrics) p.normalize(metric.path): metric,
  };
  var linesOfCode = 0;
  var classCount = 0;
  var methodCount = 0;
  var topLevelFunctionCount = 0;
  for (final path in consumedPathsSet) {
    final metric = metricsByPath[path];
    if (metric == null) {
      continue;
    }
    linesOfCode += metric.linesOfCode;
    classCount += metric.classCount;
    methodCount += metric.methodCount;
    topLevelFunctionCount += metric.topLevelFunctionCount;
  }

  final normalizedAnalysisRoot = p.normalize(
    Directory(analysisRootPath).absolute.path,
  );
  List<String> toSortedDisplayPaths(Set<String> paths) =>
      paths
          .map(
            (path) => toRelativePathForDisplay(
              path,
              normalizedRootPath: normalizedAnalysisRoot,
            ),
          )
          .toList(growable: false)
        ..sort();

  return TestConsumptionSummary(
    importedPaths: toSortedDisplayPaths(importedPathsSet),
    consumedPaths: toSortedDisplayPaths(consumedPathsSet),
    linesOfCode: linesOfCode,
    classCount: classCount,
    methodCount: methodCount,
    topLevelFunctionCount: topLevelFunctionCount,
  );
}
