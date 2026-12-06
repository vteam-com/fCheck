import 'package:fcheck/src/analyzers/app_icons/app_icon_issue.dart';
import 'package:fcheck/src/analyzers/code_size/code_size_artifact.dart';
import 'package:fcheck/src/analyzers/dead_code/dead_code_issue.dart';
import 'package:fcheck/src/analyzers/documentation/documentation_issue.dart';
import 'package:fcheck/src/analyzers/duplicate_code/duplicate_code_issue.dart';
import 'package:fcheck/src/analyzers/hardcoded_strings/hardcoded_string_issue.dart';
import 'package:fcheck/src/analyzers/layers/layers_issue.dart';
import 'package:fcheck/src/analyzers/localization/localization_issue.dart';
import 'package:fcheck/src/analyzers/localization/localization_sync.dart';
import 'package:fcheck/src/analyzers/magic_numbers/magic_number_issue.dart';
import 'package:fcheck/src/analyzers/metrics/metrics_analyzer.dart';
import 'package:fcheck/src/analyzers/metrics/metrics_input.dart';
import 'package:fcheck/src/analyzers/secrets/secret_issue.dart';
import 'package:fcheck/src/analyzers/sorted/sort_issue.dart';
import 'package:fcheck/src/analyzers/widget_state/widget_state_issue.dart';
import 'package:fcheck/src/models/code_size_thresholds.dart';
import 'package:fcheck/src/models/file_metrics.dart';
import 'package:fcheck/src/models/package_platform_warning.dart';
import 'package:fcheck/src/models/project_results.dart';
import 'package:fcheck/src/models/project_results_breakdown.dart';
import 'package:fcheck/src/models/project_type.dart';

/// Represents the overall quality metrics for a Flutter/Dart project.
///
/// This class aggregates metrics from all analyzed files in a project,
/// providing insights into code quality, size, and compliance with
/// coding standards.
class ProjectMetrics {
  static const MetricsAnalyzer _metricsAnalyzer = MetricsAnalyzer();

  /// Multiplier converting a [0.0, 1.0] ratio into percentage points.
  static const int _percentageMultiplier = 100;

  /// The detected type of the analyzed project.
  final ProjectType projectType;

  /// Total number of folders in the project.
  final int totalFolders;

  /// Total number of files in the project.
  final int totalFiles;

  /// Total number of Dart files in the project.
  final int totalDartFiles;

  /// Total lines of code across all Dart files.
  final int totalLinesOfCode;

  /// Total comment lines across all Dart files.
  final int totalCommentLines;

  /// Metrics for each individual Dart file.
  final List<FileMetrics> fileMetrics;

  /// Sized source artifacts across file/class/function/method levels.
  final List<CodeSizeArtifact> codeSizeArtifacts;

  /// LOC thresholds used for code-size analyzer scoring and reporting.
  final CodeSizeThresholds codeSizeThresholds;

  /// List of secret issues found in the project.
  final List<SecretIssue> secretIssues;

  /// List of hardcoded string issues found in the project.
  final List<HardcodedStringIssue> hardcodedStringIssues;

  /// List of detected magic number literals across the project.
  final List<MagicNumberIssue> magicNumberIssues;

  /// List of source sorting issues found in the project.
  final List<SourceSortIssue> sourceSortIssues;

  /// List of layers architecture issues found in the project.
  final List<LayersIssue> layersIssues;

  /// List of dead code issues found in the project.
  final List<DeadCodeIssue> deadCodeIssues;

  /// List of duplicate code issues found in the project.
  final List<DuplicateCodeIssue> duplicateCodeIssues;

  /// List of documentation issues found in the project.
  final List<DocumentationIssue> documentationIssues;

  /// List of localization coverage issues found in the project.
  final List<LocalizationIssue> localizationIssues;

  /// How the generated localizations class compares with the template ARB
  /// file; null when there is nothing to compare. Informational only: it
  /// does not affect compliance scoring.
  final LocalizationSync? localizationSync;

  /// List of package platform warnings (e.g., legacy CocoaPods iOS packages).
  /// These are informational only and do not affect compliance scoring.
  final List<PackagePlatformWarning> packagePlatformWarnings;

  /// Problems with the app icons of the project's platform folders (missing
  /// files, wrong sizes, alpha in the iOS App Store icon...). These are
  /// informational only and do not affect compliance scoring.
  final List<AppIconIssue> appIconIssues;

  /// Widget `State`s out of place (apart from their widget, or public
  /// though no other library names them) and test lines reaching into one.
  final List<WidgetStateIssue> widgetStateIssues;

  /// Number of widget `State` classes the analyzed code declares, the
  /// widget state analyzer's scope.
  final int widgetStateCount;

  /// Total number of dependency edges in the layers graph.
  final int layersEdgeCount;

  /// Number of layers in the project.
  final int layersCount;

  /// The dependency graph used for analysis (filePath -> list of dependencies).
  final Map<String, List<String>> dependencyGraph;

  /// Per-file layer assignments computed during layers analysis.
  ///
  /// This is used by CLI graph exporters to avoid re-running layers analysis.
  final Map<String, int> layersByFile;

  /// Total number of functions and methods in the project.
  final int totalFunctionCount;

  /// Total number of string literals in the project.
  final int totalStringLiteralCount;

  /// Total number of numeric literals in the project.
  final int totalNumberLiteralCount;

  /// Number of string literal occurrences that belong to duplicated values.
  final int duplicatedStringLiteralCount;

  /// Number of numeric literal occurrences that belong to duplicated values.
  final int duplicatedNumberLiteralCount;

  /// Total number of widget implementations derived from StatelessWidget.
  final int totalStatelessWidgetCount;

  /// Total number of widget implementations derived from StatefulWidget.
  final int totalStatefulWidgetCount;

  /// Frequency map of string literal values across the project.
  final Map<String, int> stringLiteralFrequencies;

  /// Frequency map of numeric literal lexemes across the project.
  final Map<String, int> numberLiteralFrequencies;

  /// Number of files successfully skipped based on exclusion glob patterns.
  final int excludedFilesCount;

  /// Number of Dart files excluded by user-provided glob patterns.
  final int customExcludedFilesCount;

  /// Number of canonical test directories found (`test`, `integration_test`).
  final int testDirectoriesCount;

  /// Number of files under canonical test directories.
  final int testFilesCount;

  /// Number of Dart files under canonical test directories.
  final int testDartFilesCount;

  /// Number of test case invocations found in test Dart files.
  final int testCaseCount;

  /// Number of unique project Dart files directly imported by tests.
  final int testImportCount;

  /// Number of unique analyzed project Dart files statically reachable from tests.
  final int testConsumedFilesCount;

  /// Total lines of code in project Dart files statically reachable from tests.
  final int testConsumedLinesOfCode;

  /// Total classes declared in project Dart files statically reachable from tests.
  final int testConsumedClassCount;

  /// Total methods declared in project Dart files statically reachable from tests.
  final int testConsumedMethodCount;

  /// Total top-level functions declared in project Dart files statically reachable from tests.
  final int testConsumedTopLevelFunctionCount;

  /// Normalized project-relative or analysis-root-relative paths directly imported by tests.
  final List<String> testImportedPaths;

  /// Normalized project-relative or analysis-root-relative paths statically reachable from tests.
  final List<String> testConsumedPaths;

  /// Count of `// ignore: fcheck_*` directives found in analyzed Dart files.
  final int ignoreDirectivesCount;

  /// Unique file paths containing at least one `// ignore: fcheck_*` directive.
  final List<String> ignoreDirectiveFiles;

  /// Per-file count of `// ignore: fcheck_*` directives.
  final Map<String, int> ignoreDirectiveCountsByFile;

  /// Whether the project appears to be using Flutter localization (l10n).
  ///
  /// Detection is based on the presence of `l10n.yaml`, `.arb` files,
  /// or imports of generated localization files.
  final bool usesLocalization;

  /// Absolute path to the analysis root directory.
  final String analysisRootPath;

  /// The version of the analyzed project as defined in its pubspec.yaml.
  final String version;

  /// The name of the analyzed project as defined in its pubspec.yaml.
  final String projectName;

  /// Number of entries in `dependencies` from pubspec.yaml.
  final int dependencyCount;

  /// Number of entries in `dev_dependencies` from pubspec.yaml.
  final int devDependencyCount;

  /// Whether Android platform support is present.
  final bool supportsAndroid;

  /// Whether iOS platform support is present.
  final bool supportsIos;

  /// Whether macOS platform support is present.
  final bool supportsMacos;

  /// Whether Windows platform support is present.
  final bool supportsWindows;

  /// Whether Linux platform support is present.
  final bool supportsLinux;

  /// Whether Web platform support is present.
  final bool supportsWeb;

  /// Whether the code-size analyzer was enabled for this run.
  final bool codeSizeAnalyzerEnabled;

  /// Whether the one-class-per-file analyzer was enabled for this run.
  final bool oneClassPerFileAnalyzerEnabled;

  /// Whether the hardcoded-strings analyzer was enabled for this run.
  final bool hardcodedStringsAnalyzerEnabled;

  /// Whether the magic-numbers analyzer was enabled for this run.
  final bool magicNumbersAnalyzerEnabled;

  /// Whether the source-sorting analyzer was enabled for this run.
  final bool sourceSortingAnalyzerEnabled;

  /// Whether this run (with `fix`) rewrote `pubspec.yaml` to sort its
  /// dependencies.
  final bool pubspecDependenciesSorted;

  /// Whether the layers analyzer was enabled for this run.
  final bool layersAnalyzerEnabled;

  /// Whether the secrets analyzer was enabled for this run.
  final bool secretsAnalyzerEnabled;

  /// Whether the dead-code analyzer was enabled for this run.
  final bool deadCodeAnalyzerEnabled;

  /// Whether the duplicate-code analyzer was enabled for this run.
  final bool duplicateCodeAnalyzerEnabled;

  /// Whether the documentation analyzer was enabled for this run.
  final bool documentationAnalyzerEnabled;

  /// Whether the localization analyzer was enabled for this run.
  final bool localizationAnalyzerEnabled;

  /// Whether the widget state analyzer was enabled for this run.
  final bool widgetStateAnalyzerEnabled;

  /// Creates a new ProjectMetrics instance.
  ///
  /// [totalFolders] Total number of folders in the project.
  /// [totalFiles] Total number of files in the project.
  /// [totalDartFiles] Total number of Dart files in the project.
  /// [totalLinesOfCode] Total lines of code across all Dart files.
  /// [totalCommentLines] Total comment lines across all Dart files.
  /// [totalFunctionCount] Total number of functions and methods in the project.
  /// [totalStringLiteralCount] Total number of string literals in the project.
  /// [totalNumberLiteralCount] Total number of numeric literals in the project.
  /// [duplicatedStringLiteralCount] Number of string literal occurrences that belong to duplicated values.
  /// [duplicatedNumberLiteralCount] Number of numeric literal occurrences that belong to duplicated values.
  /// [totalStatelessWidgetCount] Number of widget implementations derived from StatelessWidget.
  /// [totalStatefulWidgetCount] Number of widget implementations derived from StatefulWidget.
  /// [stringLiteralFrequencies] Frequency map of string literal values across the project.
  /// [numberLiteralFrequencies] Frequency map of numeric literal lexemes across the project.
  /// [fileMetrics] Metrics for each individual Dart file.
  /// [secretIssues] List of secret issues found in the project.
  /// [hardcodedStringIssues] List of hardcoded string issues found in the project.
  /// [magicNumberIssues] List of detected magic number literals across the project.
  /// [sourceSortIssues] List of source sorting issues found in the project.
  /// [layersIssues] List of layers architecture issues found in the project.
  /// [deadCodeIssues] List of dead code issues found in the project.
  /// [duplicateCodeIssues] List of duplicate code issues found in the project.
  /// [layersEdgeCount] Total number of dependency edges in the layers graph.
  /// [layersCount] Number of layers in the project.
  /// [dependencyGraph] The dependency graph used for analysis.
  /// [projectName] The name of the analyzed project.
  /// [version] The version of the analyzed project.
  /// [projectType] The detected project type (Flutter, Dart, or Unknown).
  /// [usesLocalization] Whether the project appears to be using Flutter localization.
  /// [excludedFilesCount] Number of files successfully skipped based on exclusion glob patterns.
  /// [testDirectoriesCount] Number of `test`/`integration_test` directories found.
  /// [testFilesCount] Number of files found under `test`/`integration_test`.
  /// [testDartFilesCount] Number of Dart files found under `test`/`integration_test`.
  /// [testCaseCount] Number of `test(...)` and `testWidgets(...)` invocations found.
  /// [testImportCount] Number of unique project Dart files directly imported by tests.
  /// [testConsumedFilesCount] Number of unique analyzed project Dart files statically reachable from tests.
  /// [testConsumedLinesOfCode] Total LOC in project Dart files statically reachable from tests.
  /// [testConsumedClassCount] Total classes in project Dart files statically reachable from tests.
  /// [testConsumedMethodCount] Total methods in project Dart files statically reachable from tests.
  /// [testConsumedTopLevelFunctionCount] Total top-level functions in project Dart files statically reachable from tests.
  /// [testImportedPaths] Normalized paths directly imported by tests.
  /// [testConsumedPaths] Normalized paths statically reachable from tests.
  /// [customExcludedFilesCount] Number of Dart files excluded by custom glob patterns.
  /// [ignoreDirectivesCount] Number of `// ignore: fcheck_*` directives found.
  /// [ignoreDirectiveFiles] Unique file paths containing `// ignore: fcheck_*`.
  /// [ignoreDirectiveCountsByFile] Per-file counts for `// ignore: fcheck_*`.
  /// [widgetStateIssues] Widget `State`s out of place and tests reaching into one.
  /// [widgetStateCount] Number of widget `State` classes declared.
  ProjectMetrics({
    required this.totalFolders,
    required this.totalFiles,
    required this.totalDartFiles,
    required this.totalLinesOfCode,
    required this.totalCommentLines,
    this.totalFunctionCount = 0,
    this.totalStringLiteralCount = 0,
    this.totalNumberLiteralCount = 0,
    this.duplicatedStringLiteralCount = 0,
    this.duplicatedNumberLiteralCount = 0,
    this.totalStatelessWidgetCount = 0,
    this.totalStatefulWidgetCount = 0,
    this.stringLiteralFrequencies = const {},
    this.numberLiteralFrequencies = const {},
    required this.fileMetrics,
    this.codeSizeArtifacts = const [],
    this.codeSizeThresholds = const CodeSizeThresholds(),
    required this.secretIssues,
    required this.hardcodedStringIssues,
    required this.magicNumberIssues,
    required this.sourceSortIssues,
    required this.layersIssues,
    required this.deadCodeIssues,
    this.duplicateCodeIssues = const [],
    this.documentationIssues = const [],
    this.localizationIssues = const [],
    this.localizationSync,
    this.packagePlatformWarnings = const [],
    this.appIconIssues = const [],
    this.widgetStateIssues = const [],
    this.widgetStateCount = 0,
    required this.layersEdgeCount,
    required this.layersCount,
    required this.dependencyGraph,
    this.layersByFile = const {},
    required this.projectName,
    required this.version,
    required this.projectType,
    this.dependencyCount = 0,
    this.devDependencyCount = 0,
    this.supportsAndroid = false,
    this.supportsIos = false,
    this.supportsMacos = false,
    this.supportsWindows = false,
    this.supportsLinux = false,
    this.supportsWeb = false,
    this.usesLocalization = false,
    this.analysisRootPath = '',
    this.excludedFilesCount = 0,
    this.testDirectoriesCount = 0,
    this.testFilesCount = 0,
    this.testDartFilesCount = 0,
    this.testCaseCount = 0,
    this.testImportCount = 0,
    this.testConsumedFilesCount = 0,
    this.testConsumedLinesOfCode = 0,
    this.testConsumedClassCount = 0,
    this.testConsumedMethodCount = 0,
    this.testConsumedTopLevelFunctionCount = 0,
    this.testImportedPaths = const [],
    this.testConsumedPaths = const [],
    this.customExcludedFilesCount = 0,
    this.ignoreDirectivesCount = 0,
    this.ignoreDirectiveFiles = const [],
    this.ignoreDirectiveCountsByFile = const {},
    this.codeSizeAnalyzerEnabled = true,
    this.oneClassPerFileAnalyzerEnabled = true,
    this.hardcodedStringsAnalyzerEnabled = true,
    this.magicNumbersAnalyzerEnabled = true,
    this.sourceSortingAnalyzerEnabled = true,
    this.pubspecDependenciesSorted = false,
    this.layersAnalyzerEnabled = true,
    this.secretsAnalyzerEnabled = true,
    this.deadCodeAnalyzerEnabled = true,
    this.duplicateCodeAnalyzerEnabled = true,
    this.documentationAnalyzerEnabled = true,
    this.localizationAnalyzerEnabled = true,
    this.widgetStateAnalyzerEnabled = true,
  });

  late final ProjectMetricsAnalysisResult _analysisResult = _metricsAnalyzer
      .analyze(
        ProjectMetricsAnalysisInput(
          totalDartFiles: totalDartFiles,
          totalLinesOfCode: totalLinesOfCode,
          fileMetrics: fileMetrics,
          codeSizeArtifacts: codeSizeArtifacts,
          codeSizeThresholds: codeSizeThresholds,
          hardcodedStringIssues: hardcodedStringIssues,
          magicNumberIssues: magicNumberIssues,
          sourceSortIssues: sourceSortIssues,
          layersIssues: layersIssues,
          secretIssues: secretIssues,
          deadCodeIssues: deadCodeIssues,
          duplicateCodeIssues: duplicateCodeIssues,
          documentationIssues: documentationIssues,
          localizationIssues: localizationIssues,
          widgetStateIssues: widgetStateIssues,
          widgetStateCount: widgetStateCount,
          layersEdgeCount: layersEdgeCount,
          usesLocalization: usesLocalization,
          ignoreDirectivesCount: ignoreDirectivesCount,
          customExcludedFilesCount: customExcludedFilesCount,
          disabledAnalyzersCount: disabledAnalyzersCount,
          codeSizeAnalyzerEnabled: codeSizeAnalyzerEnabled,
          oneClassPerFileAnalyzerEnabled: oneClassPerFileAnalyzerEnabled,
          hardcodedStringsAnalyzerEnabled: hardcodedStringsAnalyzerEnabled,
          magicNumbersAnalyzerEnabled: magicNumbersAnalyzerEnabled,
          sourceSortingAnalyzerEnabled: sourceSortingAnalyzerEnabled,
          layersAnalyzerEnabled: layersAnalyzerEnabled,
          secretsAnalyzerEnabled: secretsAnalyzerEnabled,
          deadCodeAnalyzerEnabled: deadCodeAnalyzerEnabled,
          duplicateCodeAnalyzerEnabled: duplicateCodeAnalyzerEnabled,
          documentationAnalyzerEnabled: documentationAnalyzerEnabled,
          localizationAnalyzerEnabled: localizationAnalyzerEnabled,
          widgetStateAnalyzerEnabled: widgetStateAnalyzerEnabled,
        ),
      );

  /// Converts these metrics to a JSON-compatible map.
  Map<String, dynamic> toJson() => {
    'project': {
      'name': projectName,
      'version': version,
      'type': projectType.label,
      'platforms': {
        'android': supportsAndroid,
        'ios': supportsIos,
        'macos': supportsMacos,
        'windows': supportsWindows,
        'linux': supportsLinux,
        'web': supportsWeb,
      },
    },
    'stats': {
      'folders': totalFolders,
      'files': totalFiles,
      'dartFiles': totalDartFiles,
      'excludedFiles': excludedFilesCount,
      'hasTests': hasTests,
      'testDirectories': testDirectoriesCount,
      'testFiles': testFilesCount,
      'testDartFiles': testDartFilesCount,
      'testCases': testCaseCount,
      'testImports': testImportCount,
      'testConsumedFiles': testConsumedFilesCount,
      'testConsumedLinesOfCode': testConsumedLinesOfCode,
      'testConsumedClasses': testConsumedClassCount,
      'testConsumedMethods': testConsumedMethodCount,
      'testConsumedTopLevelFunctions': testConsumedTopLevelFunctionCount,
      'customExcludedFiles': customExcludedFilesCount,
      'ignoreDirectives': ignoreDirectivesCount,
      'disabledAnalyzers': disabledAnalyzersCount,
      'suppressionPenalty': suppressionPenaltyPoints,
      'linesOfCode': totalLinesOfCode,
      'commentLines': totalCommentLines,
      'commentRatio': commentRatio,
      'functions': totalFunctionCount,
      'stringLiterals': totalStringLiteralCount,
      'numberLiterals': totalNumberLiteralCount,
      'duplicatedStringLiterals': duplicatedStringLiteralCount,
      'duplicatedNumberLiterals': duplicatedNumberLiteralCount,
      'statelessWidgets': totalStatelessWidgetCount,
      'statefulWidgets': totalStatefulWidgetCount,
      'stringLiteralDuplicateRatio': stringLiteralDuplicateRatio,
      'numberLiteralDuplicateRatio': numberLiteralDuplicateRatio,
      'hardcodedStrings': hardcodedStringIssues.length,
      'magicNumbers': magicNumberIssues.length,
      'secretIssues': secretIssues.length,
      'deadCodeIssues': deadCodeIssues.length,
      'duplicateCodeIssues': duplicateCodeIssues.length,
      'documentationIssues': documentationIssues.length,
      'localizationIssues': localizationIssues.length,
      'widgetStates': widgetStateCount,
      'widgetStateIssues': widgetStateIssues.length,
      'complianceScore': complianceScore,
    },
    'layers': {
      'count': layersCount,
      'dependencies': layersEdgeCount,
      'violations': layersIssues.map((i) => i.toJson()).toList(),
      'graph': dependencyGraph,
    },
    'files': fileMetrics.map((m) => m.toJson()).toList(),
    'codeSize': {
      'thresholds': codeSizeThresholds.toJson(),
      'artifacts': codeSizeArtifacts.map((a) => a.toJson()).toList(),
      'files': codeSizeFileArtifacts.map((a) => a.toJson()).toList(),
      'classes': codeSizeClassArtifacts.map((a) => a.toJson()).toList(),
      'callables': codeSizeCallableArtifacts.map((a) => a.toJson()).toList(),
    },
    'hardcodedStrings': hardcodedStringIssues.map((i) => i.toJson()).toList(),
    'magicNumbers': magicNumberIssues.map((i) => i.toJson()).toList(),
    'sourceSorting': sourceSortIssues.map((i) => i.toJson()).toList(),
    'secretIssues': secretIssues.map((i) => i.toJson()).toList(),
    'deadCodeIssues': deadCodeIssues.map((i) => i.toJson()).toList(),
    'duplicateCodeIssues': duplicateCodeIssues.map((i) => i.toJson()).toList(),
    'documentationIssues': documentationIssues.map((i) => i.toJson()).toList(),
    'localizationIssues': localizationIssues.map((i) => i.toJson()).toList(),
    'widgetStateIssues': widgetStateIssues.map((i) => i.toJson()).toList(),
    'packagePlatformWarnings': packagePlatformWarnings
        .map((w) => w.toJson())
        .toList(),
    'appIconIssues': appIconIssues.map((i) => i.toJson()).toList(),
    'tests': {
      'imports': testImportCount,
      'consumedFiles': testConsumedFilesCount,
      'consumedLinesOfCode': testConsumedLinesOfCode,
      'consumedClasses': testConsumedClassCount,
      'consumedMethods': testConsumedMethodCount,
      'consumedTopLevelFunctions': testConsumedTopLevelFunctionCount,
      'importedPaths': testImportedPaths,
      'consumedPaths': testConsumedPaths,
    },
    'localization': {
      'usesLocalization': usesLocalization,
      if (localizationSync case final sync?) 'generatedClass': sync.toJson(),
    },
    'compliance': {
      'score': complianceScore,
      'suppressionPenalty': suppressionPenaltyPoints,
      'focusArea': complianceFocusAreaKey,
      'focusAreaLabel': complianceFocusAreaLabel,
      'focusAreaIssues': complianceFocusAreaIssueCount,
      'nextInvestment': complianceNextInvestment,
    },
  };

  /// The ratio of comment lines to total lines of code, as a value between 0.0 and 1.0.
  ///
  /// Returns 0.0 if there are no lines of code.
  double get commentRatio =>
      totalLinesOfCode == 0 ? 0 : totalCommentLines / totalLinesOfCode;

  /// Ratio of duplicated string literal occurrences across all string literals.
  double get stringLiteralDuplicateRatio => totalStringLiteralCount == 0
      ? 0
      : duplicatedStringLiteralCount / totalStringLiteralCount;

  /// Ratio of duplicated number literal occurrences across all number literals.
  double get numberLiteralDuplicateRatio => totalNumberLiteralCount == 0
      ? 0
      : duplicatedNumberLiteralCount / totalNumberLiteralCount;

  /// Whether canonical test directories contain at least one Dart test file.
  bool get hasTests => testDartFilesCount > 0;

  /// Number of analyzers disabled for this run.
  int get disabledAnalyzersCount => [
    codeSizeAnalyzerEnabled,
    oneClassPerFileAnalyzerEnabled,
    hardcodedStringsAnalyzerEnabled,
    magicNumbersAnalyzerEnabled,
    sourceSortingAnalyzerEnabled,
    layersAnalyzerEnabled,
    secretsAnalyzerEnabled,
    deadCodeAnalyzerEnabled,
    duplicateCodeAnalyzerEnabled,
    documentationAnalyzerEnabled,
  ].where((enabled) => !enabled).length;

  /// File-level code size artifacts.
  List<CodeSizeArtifact> get codeSizeFileArtifacts => codeSizeArtifacts
      .where((artifact) => artifact.kind == CodeSizeArtifactKind.file)
      .toList(growable: false);

  /// Class-level code size artifacts.
  List<CodeSizeArtifact> get codeSizeClassArtifacts => codeSizeArtifacts
      .where(
        (artifact) => artifact.kind == CodeSizeArtifactKind.classDeclaration,
      )
      .toList(growable: false);

  /// Callable-level code size artifacts (functions + methods).
  List<CodeSizeArtifact> get codeSizeCallableArtifacts => codeSizeArtifacts
      .where((artifact) => artifact.isCallable)
      .toList(growable: false);

  /// Equal-share quality score across enabled analyzers from 0 to 100.
  ///
  /// Higher is better. A score of 100 means no detected compliance penalties
  /// across all enabled analyzers.
  ///
  /// Formula:
  /// - `domainAverage = sum(enabledDomainScores) / enabledDomainCount`
  /// - `baseScore = clamp(domainAverage * 100, 0, 100)`
  /// - `score = round(clamp(baseScore - suppressionPenaltyPoints, 0, 100))`
  ///
  /// Special rule:
  /// - If rounding yields `100` while any enabled domain is `< 1.0`,
  ///   result is forced to `99` so perfect score remains strict.
  int get complianceScore => _analysisResult.complianceScore;

  /// Budget-adjusted score penalty from suppressions (`ignore`, excludes, disabled analyzers).
  ///
  /// The penalty is capped to keep suppressions impactful but not dominant.
  int get suppressionPenaltyPoints => _analysisResult.suppressionPenaltyPoints;

  /// Machine-readable key for the area with highest score impact.
  ///
  /// Returns `none` when all enabled analyzers are fully compliant.
  ///
  /// Highest impact is selected by `penaltyImpact = (1 - score)`.
  /// Tie-breaker is higher issue count.
  String get complianceFocusAreaKey => _analysisResult.complianceFocusAreaKey;

  /// Human-readable label for [complianceFocusAreaKey].
  ///
  /// Returns `None` when all enabled analyzers are fully compliant.
  String get complianceFocusAreaLabel =>
      _analysisResult.complianceFocusAreaLabel;

  /// Number of detected issues for [complianceFocusAreaKey].
  ///
  /// Returns `0` when focus area is `none`.
  int get complianceFocusAreaIssueCount =>
      _analysisResult.complianceFocusAreaIssueCount;

  /// Suggested investment area to improve score in the next iteration.
  ///
  /// Message text is deterministic and mapped by focus-area key.
  String get complianceNextInvestment =>
      _analysisResult.complianceNextInvestment;

  /// Per-analyzer scoring breakdown from the project metrics analyzer.
  List<AnalyzerScoreBreakdown> get analyzerScores =>
      _analysisResult.analyzerScores;

  /// Percentage points each analyzer takes off a perfect score, by analyzer
  /// key, as the CLI reports them (for example `-9.01%`).
  ///
  /// An enabled analyzer's shortfall `1 - score` is spread over the enabled
  /// analyzers that count; documentation counts only once it has issues.
  /// Disabled analyzers deduct nothing.
  Map<String, double> get analyzerDeductionPercents {
    final countedAnalyzers = analyzerScores
        .where((score) => score.enabled)
        .where(
          (score) =>
              score.key != 'documentation' || documentationIssues.isNotEmpty,
        )
        .length;
    final divisor = countedAnalyzers == 0 ? 1 : countedAnalyzers;
    return {
      for (final score in analyzerScores)
        score.key: score.enabled
            ? ((1 - score.score).clamp(0.0, 1.0) * _percentageMultiplier) /
                  divisor
            : 0,
    };
  }

  /// Dead code issues classified as dead files.
  List<DeadCodeIssue> get deadFileIssues => deadCodeIssues
      .where((issue) => issue.type == DeadCodeIssueType.deadFile)
      .toList();

  /// Dead code issues classified as dead classes.
  List<DeadCodeIssue> get deadClassIssues => deadCodeIssues
      .where((issue) => issue.type == DeadCodeIssueType.deadClass)
      .toList();

  /// Dead code issues classified as dead functions.
  List<DeadCodeIssue> get deadFunctionIssues => deadCodeIssues
      .where((issue) => issue.type == DeadCodeIssueType.deadFunction)
      .toList();

  /// Dead code issues classified as unused variables.
  List<DeadCodeIssue> get unusedVariableIssues => deadCodeIssues
      .where((issue) => issue.type == DeadCodeIssueType.unusedVariable)
      .toList();
}
