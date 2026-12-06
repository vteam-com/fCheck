import 'package:args/args.dart';
import 'package:fcheck/src/models/app_strings.dart';

import 'console_common.dart';

/// Parsed CLI input for the `fcheck` command.
///
/// This object is intentionally flat so downstream execution can make
/// straightforward, deterministic decisions without re-reading raw args.
/// Path resolution precedence is:
/// 1. Explicit `--input`
/// 2. First positional argument
/// 3. Current directory (`.`)
class ConsoleInput {
  /// Parsed target path from `--input` or positional arg.
  final String path;

  /// Whether sorting should be auto-fixed.
  final bool fix;

  /// Whether SVG graph output should be generated.
  final bool generateSvg;

  /// Whether package dependency SVG output should be generated.
  final bool generateDependencySvg;

  /// Whether Mermaid graph output should be generated.
  final bool generateMermaid;

  /// Whether PlantUML graph output should be generated.
  final bool generatePlantUML;

  /// Whether folder-based SVG graph output should be generated.
  final bool generateFolderSvg;

  /// Whether code-size treemap SVG output should be generated.
  final bool generateSizeSvg;

  /// Optional output directory for generated artifacts.
  final String? outputDirectory;

  /// Optional override path for files SVG export.
  final String? outputSvgFilesPath;

  /// Optional override path for package dependency SVG export.
  final String? outputSvgDependencyPath;

  /// Optional override path for folders SVG export.
  final String? outputSvgFoldersPath;

  /// Optional override path for LOC treemap SVG export.
  final String? outputSvgLocPath;

  /// Optional override path for Mermaid export.
  final String? outputMermaidPath;

  /// Optional override path for PlantUML export.
  final String? outputPlantUmlPath;

  /// Whether JSON output is requested.
  final bool outputJson;

  /// How detailed the report lists should be.
  final ReportListMode listMode;

  /// Maximum entries printed per list when [listMode] is `partial`.
  final int listItemLimit;

  /// Whether excluded files/dirs listing is requested.
  final bool listExcluded;

  /// Whether literals inventory listing is requested.
  final bool listLiterals;

  /// Whether ignore directives inventory listing is requested.
  final bool listIgnores;

  /// Exclusion globs passed through `--exclude`.
  final List<String> excludePatterns;

  /// Whether `--help` is set.
  final bool showHelp;

  /// Whether `--version` is set.
  final bool showVersion;

  /// Whether `--help-ignore` is set.
  final bool showIgnoresInstructions;

  /// Whether `--help-score` is set.
  final bool showScoreInstructions;

  /// Whether the process should exit with a non-zero code if score < AppConstants.maxScore.
  final bool strict;

  /// Whether ANSI colors are disabled for CLI output.
  final bool noColors;

  /// Creates a parsed CLI input object.
  const ConsoleInput({
    required this.path,
    required this.fix,
    required this.generateSvg,
    required this.generateDependencySvg,
    required this.generateMermaid,
    required this.generatePlantUML,
    required this.generateFolderSvg,
    required this.generateSizeSvg,
    required this.outputDirectory,
    required this.outputSvgFilesPath,
    required this.outputSvgDependencyPath,
    required this.outputSvgFoldersPath,
    required this.outputSvgLocPath,
    required this.outputMermaidPath,
    required this.outputPlantUmlPath,
    required this.outputJson,
    required this.listMode,
    required this.listItemLimit,
    required this.listExcluded,
    required this.listLiterals,
    required this.listIgnores,
    required this.excludePatterns,
    required this.showHelp,
    required this.showVersion,
    required this.showIgnoresInstructions,
    required this.showScoreInstructions,
    required this.strict,
    required this.noColors,
  });
}

/// Builds the canonical argument parser for the `fcheck` command.
///
/// The parser definition is the single source of truth for CLI options shown
/// in `--help` and used by [parseConsoleInput].
ArgParser createConsoleArgParser() => ArgParser()
  ..addOption(
    'input',
    abbr: 'i',
    help: 'Path to the Flutter/Dart project',
    defaultsTo: '.',
  )
  ..addFlag(
    'fix',
    abbr: 'f',
    help: 'Automatically fix sorting issues by writing sorted code (and pubspec.yaml dependencies, when linted) back to files',
    negatable: false,
  )
  ..addFlag('svg', help: AppStrings.svgShortcutHelp, negatable: false)
  ..addFlag(
    'svg-dependency',
    help: AppStrings.svgDependencyGraphHelp,
    negatable: false,
  )
  ..addFlag('svg-files', help: AppStrings.svgFilesAliasHelp, negatable: false)
  ..addFlag(
    'mermaid',
    help: 'Generate Mermaid file for dependency graph visualization',
    negatable: false,
  )
  ..addFlag(
    'plantuml',
    help: 'Generate PlantUML file for dependency graph visualization',
    negatable: false,
  )
  ..addFlag('svg-folders', help: AppStrings.svgFoldersHelp, negatable: false)
  ..addFlag('svg-loc', help: AppStrings.svgLocHelp, negatable: false)
  ..addOption('output', help: AppStrings.outputDirectoryHelp)
  ..addOption('output-svg-dependency', help: AppStrings.outputSvgDependencyHelp)
  ..addOption('output-svg-files', help: AppStrings.outputSvgFilesAliasHelp)
  ..addOption('output-svg-folders', help: AppStrings.outputSvgFoldersHelp)
  ..addOption('output-svg-loc', help: AppStrings.outputSvgLocHelp)
  ..addOption('output-mermaid', help: AppStrings.outputMermaidHelp)
  ..addOption('output-plantuml', help: AppStrings.outputPlantUmlHelp)
  ..addFlag(
    'json',
    help: 'Output results in structured JSON format',
    negatable: false,
  )
  ..addOption(
    'list',
    abbr: 'l',
    help: 'Control list output: none | partial | full | filenames | <number> (max items per list, e.g. 3 or 999)',
    defaultsTo: ReportListMode.partial.cliName,
  )
  ..addFlag('version', abbr: 'v', help: 'Show fCheck version', negatable: false)
  ..addMultiOption(
    'exclude',
    abbr: 'e',
    help: 'Glob patterns to exclude from analysis (e.g. "**/generated/**")',
    defaultsTo: [],
  )
  ..addFlag(
    'excluded',
    abbr: 'x',
    help: 'List excluded files and directories (hidden folders, default exclusions, custom patterns)',
    negatable: false,
  )
  ..addFlag(
    'literals',
    help: 'List literals inventory (strings/numbers, duplicate ratio, hardcoded counts).',
    negatable: false,
  )
  ..addFlag(
    'ignores',
    help: 'List all project ignore directives and suppression entries (.fcheck + Dart comments)',
    negatable: false,
  )
  ..addFlag(
    'no-colors',
    help: 'Disable ANSI colors in CLI output',
    negatable: false,
  )
  ..addFlag('strict', help: AppStrings.strictHelp, negatable: false)
  ..addFlag('help', abbr: 'h', help: 'Show usage information', negatable: false)
  ..addFlag(
    'help-ignore',
    help: 'Show ignore setup for each analyzer and .fcheck options',
    negatable: false,
  )
  ..addFlag(
    'help-score',
    help: 'Show scoring model used for compliance score (0-100)',
    negatable: false,
  );

/// Parses command-line input into a [ConsoleInput] value.
///
/// Throws [FormatException] when arguments are invalid.
///
/// If both `--input` and a positional path are provided, `--input` wins.
ConsoleInput parseConsoleInput(List<String> arguments, ArgParser parser) {
  final argResults = parser.parse(arguments);

  final explicitPath = argResults['input'] as String;
  final listOption = _parseListOption(argResults['list'] as String);
  final svgShortcut = argResults['svg'] as bool;
  final dependencySvgRequested =
      (argResults['svg-dependency'] as bool) || svgShortcut;
  final filesSvgRequested = (argResults['svg-files'] as bool) || svgShortcut;
  final path = explicitPath != '.'
      ? explicitPath
      : argResults.rest.isNotEmpty
      ? argResults.rest.first
      : '.';

  return ConsoleInput(
    path: path,
    fix: argResults['fix'] as bool,
    generateDependencySvg: dependencySvgRequested,
    generateMermaid: argResults['mermaid'] as bool,
    generatePlantUML: argResults['plantuml'] as bool,
    generateSvg: filesSvgRequested,
    generateFolderSvg: (argResults['svg-folders'] as bool) || svgShortcut,
    generateSizeSvg: (argResults['svg-loc'] as bool) || svgShortcut,
    outputDirectory: _optionalTrimmed(argResults['output'] as String?),
    outputSvgDependencyPath: _optionalTrimmed(
      argResults['output-svg-dependency'] as String?,
    ),
    outputSvgFilesPath: _optionalTrimmed(
      argResults['output-svg-files'] as String?,
    ),
    outputSvgFoldersPath: _optionalTrimmed(
      argResults['output-svg-folders'] as String?,
    ),
    outputSvgLocPath: _optionalTrimmed(argResults['output-svg-loc'] as String?),
    outputMermaidPath: _optionalTrimmed(
      argResults['output-mermaid'] as String?,
    ),
    outputPlantUmlPath: _optionalTrimmed(
      argResults['output-plantuml'] as String?,
    ),
    outputJson: argResults['json'] as bool,
    listMode: listOption.mode,
    listItemLimit: listOption.limit,
    listExcluded: argResults['excluded'] as bool,
    listLiterals: argResults['literals'] as bool,
    listIgnores: argResults['ignores'] as bool,
    excludePatterns: argResults['exclude'] as List<String>,
    showHelp: argResults['help'] as bool,
    showVersion: argResults['version'] as bool,
    showIgnoresInstructions: argResults['help-ignore'] as bool,
    showScoreInstructions: argResults['help-score'] as bool,
    strict: argResults['strict'] as bool,
    noColors: argResults['no-colors'] as bool,
  );
}

/// Extract the number of lines expected in the list output
_ListOption _parseListOption(String rawValue) {
  final normalized = rawValue.trim().toLowerCase();
  final namedMode = ReportListMode.fromCliName(normalized);
  if (namedMode != null) {
    return _ListOption(mode: namedMode, limit: defaultListItemLimit);
  }

  final parsedLimit = int.tryParse(normalized);
  if (parsedLimit != null && parsedLimit > 0) {
    return _ListOption(mode: ReportListMode.partial, limit: parsedLimit);
  }

  throw const FormatException(
    'Invalid --list value. Use none, partial, full, filenames, or a positive integer.',
  );
}

class _ListOption {
  final ReportListMode mode;
  final int limit;

  const _ListOption({required this.mode, required this.limit});
}

/// Remove blank space, in a null safe way
String? _optionalTrimmed(String? value) {
  if (value == null) {
    return null;
  }
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
