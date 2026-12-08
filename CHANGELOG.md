# Changelog

<!-- markdownlint-disable MD024 -->

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.6.9] – 2026-12-08

### Changed

- Dead code: a function or method whose name is only used inside itself (recursion, or a same-named wrapper such as `int foo() => utils.foo();`) is now reported as dead, and so is the target it delegates to when nothing else uses it. This only applies where a framework cannot call the method without naming it: top-level functions other than `main`, static methods, extension methods, and instance methods of classes, enums and extension types without `extends`/`with`/`implements` (not mixins or mixin classes), except `toString`, `hashCode`, `==`, `noSuchMethod`, `call`, `toJson`, `iterator`, `moveNext`, `current`, `compareTo` and `runtimeType`, and declarations, or methods of a type, where the declaration or its type has an annotation other than a known SDK/`package:meta` one (it may mark code called from outside Dart, such as `@JSExport()`, or alias the entry-point pragma, such as `@vmEntryPoint`). A class that another type in reachable code extends (also through a class alias such as `class A = Base with M;`, or a `typedef` that a type extends), mixes in, implements, or constrains a mixin with `on` keeps its methods' self-references, since a subclass may expose them to a framework; types are matched by name. In a package without `main()`, self-references inside public `lib/` files and the files they `export` (whole) or include as a `part` still count when public-named (private `_` ones never do). Mutual recursion and code only called from dead code are not detected.
- Dead code: declarations annotated `@pragma('vm:entry-point')` (plain, prefixed, or with a constant argument), and the methods of a class annotated with it, are treated as externally used, like `@Preview` ones (their file is still reported as dead when nothing imports it).

### Fixed

- Dead code: getters read only through object pattern fields (`Pt(x: final a)`, `Pt(:final x)`) and names in symbol literals (`#name`) now count as used.
- Dead code: in a package without `main()`, `part` files of public `lib/` libraries (also under `lib/src/`) are public API like their library, while private (`_`) declarations in public `lib/` files and their parts are now reported when unused, since they can only be used inside their library (public-named members of a private class are not, since a public subclass may expose them, and neither is anything in a public file no entry point reaches or in a part with a second extension, as generated code is named, such as `user.freezed.dart`).
- Dead code: a class with a primary constructor (`class Point(final int x)`) is reported under its type name, so its usages are matched.
- Dead code: a local function named `main` no longer makes the project count as having an entry point.

## [1.6.8] – 2026-12-06

### Added

- `--fix` sorts the `dependencies`, `dev_dependencies` and `dependency_overrides` of the project's `pubspec.yaml` by package name when its analysis options turn on the Dart `sort_pub_dependencies` lint in its nearest `analysis_options.yaml` (in the project folder or, as in a monorepo, a parent folder; directly or through an `include`, `package:` ones resolved through the nearest `.dart_tool/package_config.json`), which `dart fix` cannot fix; a project not linting it keeps its order. Each entry moves with the comments above it and its nested lines (comments indented under it included), quoted names sort without their quotes, CRLF line breaks are kept, blank lines under a section key stay and those closing it stay at its end while those between reordered entries are dropped, and the file is written only when it still parses to the same values. The report says when it rewrote the pubspec (`ProjectMetrics.pubspecDependenciesSorted`).
- `PubspecDependencySorter` (`sortProject` for a project that lints it, `sort` for text, `sortFile` for a file) is exported, so tools embedding fCheck can apply the same sort.

### Changed

- Faster analysis (about 30% on a large project such as the Flutter framework), with identical source-file results: test files are parsed once instead of twice, now with the same SDK language version as source files (a test file that only parsed under a newer analyzer language version may now count, or the reverse) and skipping unreadable test files; duplicate-code matching compares only snippets of the same parameter signature and close token counts, as integers, and rules out most pairs with a cheap bag-distance bound before the edit distance; snippets too short in lines skip tokenizing; the secrets scan runs each costly regex only on lines holding its literal marker; and source sorting compares class bodies without regexes.

## [1.6.7] – 2026-12-04

### Added

- `folderLayersOf(dependencyGraph, issues: metrics.layersIssues)` returns the folder layers the folders diagram (`fcheck_folders.svg`) draws, for a tool to render the same view its own way: the folders nested as in the file tree (`FolderLayersFolder`, with its level, its files and sub folders in drawn order, a virtual `...` folder for the loose files of a folder with sub folders), and the dependencies between sibling folders (`FolderLayersDependency`, with the file imports making each, `FolderLayersImport`), marked upward (`wrongFolderLayer`) or in a folder cycle as the Layers issues report them. The diagram builds on the same code, so both always agree.

## [1.6.6] – 2026-12-02

### Changed

- Hardcoded strings and magic numbers analyzers skip literals inside declarations annotated `@Preview` (functions, methods and constructors, including prefixed forms such as `@ui.Preview`): Flutter widget previews pass sample data only the IDE shows, so it needs no localization or named constant.

## [1.6.5] – 2026-11-25

### Added

- Widget state analyzer (`widget_state`) for Flutter, Riverpod and flutter_hooks stateful widgets. A widget's `State` belongs beside its widget and private (`_FooState`). It reports:
  - `apart`: the `State` is declared in a different file than its widget (a part file or a library of its own).
  - `public`: the `State` is public and no other library of the app or its tests names it. A public `State` another library uses, such as through `GlobalKey<FooState>`, is not flagged.
  - `reachedByTest`: a test line names the `State` type or calls the widget's `createState()`, one issue per line.

  Suppress a finding with `// ignore: fcheck_widget_state` on the `State` declaration, on the test line, or at the top of the file. The analyzer counts toward the score only when the code declares at least one widget `State`: `1 - issues / max(2.0, widgetStates * 0.5)`; otherwise the report shows it as `[-] Widget states`. Results are in `ProjectMetrics.widgetStateIssues` and `widgetStateCount`, JSON `widgetStateIssues` and `stats.widgetStates`, and the SVG warnings. See `RULES_WIDGET_STATE.md`.

- `validateLayers(dependencyGraph)` returns the Layers issues fCheck reports for a dependency graph: file and folder cycles, and files and folders depending on a layer above theirs, as the folders SVG draws them. A tool can check a planned change before making it, such as moving files between folders, by comparing the issues of the graph it would make with the current ones. The analysis reports its own Layers issues through it, so both always agree. `LayersAnalyzer.forGraph().analyzeGraph(graph)` runs the layers analysis on a graph alone.

## [1.6.4] – 2026-11-16

### Fixed

- Part files (`part 'x.dart';`) no longer look orphaned in the files and folders SVGs. The layers analyzer now follows `part` directives like dead code already did, so the graph shows an edge from the library to each of its part files. `part of` is not followed, so the pair never forms a cycle.

## [1.6.3] – 2026-11-04

### Fixed

- Legacy iOS Packages no longer flags a federated plugin implementation the app replaced. When a package under `dependencies` implements the same plugin on iOS (e.g. `google_maps_flutter_ios_sdk10` next to `google_maps_flutter`), Flutter builds that one instead of the endorsed default (`google_maps_flutter_ios`) ([flutter#186770](https://github.com/flutter/flutter/issues/186770)). fCheck now follows the same rule, in the report, JSON and package SVG. Dev dependencies never count as a replacement, and a CocoaPods plugin the app lists directly is always flagged, whatever the Flutter version. `PackagePlatformSupport.iosImplementedPlugin` exposes each package's iOS `flutter.plugin.implements`, and `PackagePlatformSupport.copyWith` was added.

## [1.6.2] – 2026-11-02

### Added

- App icons check (`AppIconChecker`, `ProjectMetrics.appIconIssues` of `AppIconIssue`): for each platform folder, flags missing or unreadable icons, wrong sizes, empty icon slots, an alpha channel in the iOS App Store icon, web manifests without 192 and 512 px icons, Windows `.ico` files missing 16, 32, 48 or 256 px images, and a Linux window icon that is missing or loaded relative to the working directory. Flags icons still showing Flutter's default artwork (any version `flutter create` wrote), comparing 8×8 color thumbnails of the 64 px and larger icons. `AppIconChecker.inspect` also returns every icon slot (`AppIconSlot`: group and label as Xcode shows them, file, expected size) for tools showing an Xcode-like review. Icons are read with PNG/ICO header parsing and a small PNG decoder, without new dependencies. Informational like Legacy iOS Packages: in JSON under `appIconIssues` and as an `App icons` report block, without affecting the score. The expected paths and sizes are public constants so tools can generate icons that pass.

## [1.6.1] – 2026-10-31

### Added

- `ProjectMetrics.localizationSync` (`LocalizationSync`): whether the generated localizations class matches the template ARB file, with the keys and hand-written code `flutter gen-l10n` would drop and the ARB keys it has not generated yet; informational, in JSON under `localization.generatedClass`.
- `HardcodedStringIssue.site` (`HardcodedStringSite`): where each parsed hardcoded string sits (offset, length, text split around interpolations), the call and named argument it is passed to, the `BuildContext` in scope and the enclosing `const` keywords, so tools can rewrite strings into localized lookups without re-analyzing.
- `HardcodedStringSite.role` (`HardcodedStringRole`: `presentation`, `data`, `fragment`, `unknown`) and `roleEvidence`: what each hardcoded string is for, judged by following it through the file's parameters, variables, fields and returned values to where it is used, so tools can localize text users read and make compared values constants.

### Changed

- Dead code: parameter names inside function types (`bool Function(String name)`, `void callback(int count)`) are no longer reported as unused variables.
- **Hidden folders and `build/` are no longer walked.** They are still reported as excluded, but their contents (`.dart_tool`, `.git`, Flutter's `.symlinks` into the pub cache, build outputs) are no longer listed by `--excluded` or counted in "Excluded Files", which drops from e.g. 7,934 to 278. Analysis is up to 2.5× faster on projects with large build or cache folders, and unchanged on others.
- **Faster analysis (about 3× on real projects), with identical results.**
  - Secrets: regexes are compiled once instead of per line, with cheap literal pre-checks; high-entropy candidates use a linear scan.
  - Documentation, hardcoded-string and magic-number checks collect `// ignore:` lines once per file instead of once per AST node, and use a binary-search line lookup.
  - Directory scanning strips the root prefix instead of calling `path.relative` for every entry, and test analysis reuses the scan's test file list instead of walking the tree again.
  - Localization skips two costly key-usage regexes on files that lack their required literals.

### Fixed

- Hardcoded strings: the Flutter `Text("...")` regex scan is removed. It reported every interpolated `Text('Error: $e')` a second time under its raw source (e.g. 712 → 687 strings in one project). Files with syntax errors are still covered: the parser recovers them.
- Hardcoded strings: escapes in interpolated strings are resolved before checking them, so `'Version\n$v'` is no longer skipped as a Windows path and strings made only of escapes, like `'\n\n'`, are no longer reported.
- Hardcoded strings: identical strings on one line are each reported, as they already were in files the regex scan matched nothing in.

- Dart files under `build/`, such as plugin example tests copied into `build/ios/SourcePackages`, no longer count as project test files or test cases (e.g. a project reporting 1,086 test cases now correctly reports 1).

## [1.6.0] – 2026-10-30

### Added

- **Library API for tools embedding fcheck.** `package:fcheck/fcheck.dart` now exports the result models (`ProjectMetrics`, every `*Issue` type, `CodeSizeArtifact`, `FileMetrics`, `AnalyzerScoreBreakdown`, …) and `FcheckConfig`, so callers no longer import `package:fcheck/src/...`.
- `AnalyzeFolder.fromConfig(config)` builds an engine from a loaded `.fcheck` file exactly as the CLI does: analysis root, exclude patterns, enabled analyzers and thresholds. Optional `duplicateCodeSimilarityThreshold` / `duplicateCodeMinNonEmptyLineCount` arguments override the configured values, e.g. to surface near-duplicates for a review.
- `FcheckConfig.analysisDirectory` returns the absolute, normalized analysis root.

### Changed

- The CLI builds its engine through `AnalyzeFolder.fromConfig`.
- README: new "reuse fCheck in any app" section with [FIDE](https://github.com/vteam-com/FIDE) as a real-world embedding example.

## [1.5.1] – 2026-10-07

### Changed

- Magic-number validation now exempts const and typed final numeric declarations regardless of identifier length.

## [1.5.0] – 2026-08-20

### Changed

- **Upgraded to `analyzer` 14.** Dependency constraint moved from `^13.3.0` to `^14.1.0`, with source updated for the new API surface.
- **Raised the minimum Dart SDK to 3.13.0.** The constraint is now `>=3.13.0`; projects on Dart 3.12 or earlier must stay on 1.4.x.
- **Toolchain moved from `flutter` to `dart` commands.** CI (`.github/workflows/ci.yml`) and `tool/check.sh` now run `dart analyze` and `dart test` directly, since fcheck is a pure Dart package and never required the Flutter SDK.
- Enabled the `parameter_assignments` lint and excluded platform/build directories from analysis in `analysis_options.yaml`.
- Bumped `test` to 1.31.2.

### Added

- Package dependency SVG export now renders all derived dependency levels.

### Fixed

- Now builds on Windows 11 platform using BASH Terminal
- Removed duplicated helper logic flagged by fcheck's own duplicate-code analyzer:
  - `_isInDirective` was copy-pasted between the hardcoded-strings and metrics visitors; it is now the shared `isInDirective()` in `lib/src/analyzers/shared/directive_ast_utils.dart`.
  - The widget-lint ignore-comment patterns were duplicated between the hardcoded-string visitor and delegate; they are now `HardcodedStringUtils.containsWidgetLintIgnoreComment()`, with the regexes hoisted to a `static final` list instead of being rebuilt on every scanned line.

## [1.4.1] – 2026-06-22

### Added

- **Package Platform Warnings Analyzer** — New informational analyzer to inventory all packages using legacy iOS CocoaPods instead of Swift Package Manager (SPM).
  - Shows package version and source relationship for transitive dependencies.
  - Available in Console and JSON output (`--json`).
  - Does not affect compliance score — purely informational to help projects track down package owners and request SPM modernization.

## [1.4.0] – 2026-06-11

### Breaking

- Upward layer dependencies that are surfaced as `wrongFolderLayer` findings are no longer visual-only warnings in `fcheck_folders.svg`. They now impact the `Layers architecture` analyzer score and the overall compliance score.

### Changed

- Aligned the layers contract across SVG, CLI, JSON, and compliance scoring so the same upward dependencies are reported and scored consistently.

## [1.3.4] – 2026-06-09

### Fixed

- Fixed CocoaPods detection in package dependency SVG export.
- Added support for Dart 3.13 `primary-constructors` analysis option.

## [1.3.3] – 2026-06-06

### Fixed

- Dead code analyzer now correctly handles files with parse diagnostics (e.g. minor syntax warnings). Previously, files with diagnostics were skipped from dead-code analysis, which cascaded into false positive dead file/class/function warnings when intermediate files had parse issues.

## [1.3.2] – 2026-05-29

### Changed

- Improved `fcheck_packages.svg`
  - Added hover tooltips to package dependency edges and badge counters.
  - Reused the shared SVG tooltip rendering path so package diagrams stay consistent with the other generated SVG outputs.
  - Render edges warnings back to parent connections.

## [1.3.1] – 2026-05-28

### Changed

- Improved `fcheck_packages.svg`
  - Edge routing with lane-based paths for clearer dependency graphs.
  - Render one additional dependency hop below the existing derived package tier.
  - Display package supported platforms
  - Display package supported versions of Dart and Flutter
  - Render package and root-project Dart/Flutter SDK constraints as separate black outlined pills using the `Dart ...` and `Flutter ...` labels.
  - Highlighted Flutter plugin packages that are still rely on legacy CocoaPods iOS.

## [1.3.0]

### Added

- New package dependency SVG export from `pubspec.yaml` via `--svg-dependency` and `--output-svg-dependency`.

## [1.2.1] – 2026-05-01

### Changed

- update packages:
  - analyzer 13.0.0
  - test: 1.31.1

## [1.2.0] – 2026-04-13

### Added

- New CLI flag `--strict` to enforce 100% compliance in CI/CD pipeline environments.
- Score-based magnitude exit codes in strict mode: exits with `(100 - score)` for scores below 100%.
- Dynamic scorecard highlights: the score is rendered in bold bright red when `--strict` is active and the requirement is not met.

### Changed

- Simplified GitHub Actions CI integration documentation by replacing manual JSON grepping with the new `--strict` flag.
- Improved CLI help descriptions and scoring documentation for better clarity and professionalism.

## [1.1.3] – 2026-04-04

### Fixed

- Localization detection now reads `arb-dir` from `l10n.yaml` configuration instead of using hardcoded directory paths. This allows projects with custom localization directory structures (e.g., `lib/localization/`, `lib/i18n/`) to be correctly detected.

## [1.1.2] – 2026-03-27

### Changed

- Improve dead localized key member access pattern to support null assertions and null-safe access
- Improved SVG file-dependency edge routing for cleaner cross-column paths and more readable diagrams.

## [1.1.1] – 2026-03-22

### Fixed

- Improved localization key-usage detection to reduce false positives.
- Localization member access pattern now supports null assertions (`!`) and null-safe access (`?`).
- `--fix` mode now sorts ARB file content by keys for consistent formatting.

### Improved

- SVG file-dependency graph edge routing: elbow paths, lane staggering, and depth-sorted rendering for cleaner diagrams.

### Added

- Additional test coverage for localization analyzer (92% coverage).

## [1.1.0] – 2026-03-19

### Added

- Flutter localization coverage analysis based on ARB files under `lib/l10n/` or project-local ARB fallbacks.
- Detection for missing translations, duplicate top-level ARB keys, placeholder mismatches, empty translations, untranslated copies, and unused English base-locale keys.
- Dedicated localization console reporting with language coverage details and guidance for reviewed or intentionally untranslated entries.

## [1.0.9] – 2026-03-14

### Changed

- Broaden hardcoded-string detection:
  - Switch from a narrow, widget-text heuristic to a default opt-out model.
  - Surface many more inline string literals across app code, including those routed through helpers and wrappers.
  - Keep auto-skipping technical/diagnostic strings such as log/debug output, exception messages, `toString()` content, lookup keys, paths, URLs, query strings, and typed reusable `String` declarations.
  - Best practice: extract constants, localize user-facing copy, and treat the analyzer output as a clean-code quality pass.

### Added

- Orange right side edges when importing files in upper layers

## [1.0.8] 2026-03-06

### Added

- Dashboard now reports test inventory metrics including touched app source targets, test cases.

### Changed

- Reworked dashboard presentation to include platform support and test-metrics sections with clearer report grouping.
- Expanded literals reporting and console formatting for `--literals`, including full listing support and improved colorized output readability.
- Refined project metrics and pubspec parsing to improve release-facing report accuracy.

## [1.0.7] 2026-03-05

### Changed

- Updated `pubspec.yaml` description to a search-friendly length.
- Simplified ignore-inventory console formatting by replacing embedded newline literals with explicit blank-line prints.
  - removed text block `Type: Analyzer skips (legacy ignores.*: true)`
  - removed `legacyIgnores` from ignore-inventory JSON payload sections (`config`, `groupedByType`, `totals`)
- Fixed `--ignores` file discovery to respect default analysis exclusions (for example `.dart_tool/`) and configured `.fcheck` excludes.
- Auto-excluded generated localization root file `app_localizations.dart` from documentation and code-size analyzers.
- Simplified suppressions console output for ignore directives:
  - compact one-line output for ignore-only suppressions  
  - added inline guidance: `use arg --ignores for details`
- Suppressed passive hardcoded-strings summary when localization is `OFF` and detected count is `0` (omit `0 hardcoded strings detected ...` line).

## [1.0.6] 2026-03-05

### Changed

- Updated README.md description to highlight 0-100% compliance scoring system and improve marketing appeal for Pub.dev
- Enhanced main description to emphasize scoring system and CI/CD pipeline value for Flutter engineers

### Added

- **Ignore Inventory Analysis**: New `--ignores` CLI flag to inspect and analyze all ignore/suppression mechanisms in the project
- **Comprehensive Suppression Reporting**: Groups results by suppression type (`exclude`, analyzer skips, and Dart comment directive type) for better cleanup prioritization
- **JSON Support for Ignore Analysis**: Full JSON output support for ignore inventory with `--ignores --json`

## [1.0.5] 2026-03-02

### Added

- Dashboard now reports test coverage discovery metrics (test directories/files/Dart files/cases).
- Dashboard now reports detected platform support (`Android`, `iOS`, `macOS`, `Windows`, `Linux`, `Web`).

### Changed

- Reorganized dashboard layout to improve metrics readability.
- Improved dead-code detection to better handle interpolation usage and reduce false positives for exported library APIs.

## [1.0.4] 2026-03-01

### Added

- Dashboard now reports the total number of widgets (Stateless | Stateful)

### Changed

- Upgraded analyzer dependency to `analyzer: ^11.0.0`.
- Improved parsing for `// ignore: ... fcheck_* ...` directives.
- Increased overall automated test coverage.

## [1.0.3] 2026-02-27

### Added

- `--literals` CLI mode to print a focused literals inventory (console and JSON).

### Changed

- Literals console section was redesigned for readability:
  - Shows aligned summary rows for strings and numbers.
  - Uses "Unique strings found" and "Unique numbers found" headings for inventory lists.
  - Lists hardcoded strings first, including `file:line` locations.
- String literal inventory now ignores directive URIs (`import`, `export`, `part`, `library`).
- Duplicate-number ratio now excludes allowed values `-1`, `0`, and `1`.
- Number literal list ordering is now deterministic and numeric-aware for equal-frequency entries.

### Fixed

- Discovers more cases of Magic Numbers

## [1.0.2] 2026-02-26

### Changed

- Dead code analyzer now treats Flutter `@Preview` functions/methods (including prefixed annotations like `@ui.Preview`) as externally used, so they are not reported as dead functions.

## [1.0.1] 2026-02-25

### Changed

- Exclude app_localization*.dart from large code file analyzer.
- Softer Orange and Red overlay in the SVG diagrams.
- update package "analyzer 10.2.0"

## [1.0.0] 2026-02-24

### Changed

- 💥 **BREAKING CLI Arguments**: Replaced legacy graph/export flags with normalized names:
  - `--svgfiles` -> `--svg-files`
  - `--svgfolder` -> `--svg-folders`
  - `--svgloc` -> `--svg-loc`
  - `--out` -> `--output`
  - `--out-svg-files` -> `--output-svg-files`
  - `--out-svg-folders` -> `--output-svg-folders`
  - `--out-svg-loc` -> `--output-svg-loc`
  - `--out-mermaid` -> `--output-mermaid`
  - `--out-plantuml` -> `--output-plantuml`
- 📄 **Output Filenames**: Default generated artifact names are unchanged in `1.0.0`:
  - `fcheck_files.svg`
  - `fcheck_folders.svg`
  - `fcheck_loc.svg`
  - `fcheck.mmd`
  - `fcheck.puml`
- 📝 **Docs/Tests Alignment**: Updated README, RULES docs, and CLI parsing tests for the v1.0.0 contract.

## [0.9.17] 2026-02-23

### Changed

- 📥 **Source Sorting Auto-fix**: Improved import directive normalization during `--fix` by rewriting relative imports under `lib/` to `package:<current-package>/...` before sorting, while preserving directive suffixes.
- 🧭 **Layers Console Reporting**: Refined layers output so cycle issues remain failures while non-cycle folder-layer upward dependencies are reported as warnings with clearer, colorized path details.

## [0.9.16] 2026-02-21

### Added

- 🔧 **Source Sorting Auto-fix**: `--fix` now also reorders import directives using analyzer-style grouping and alphabetical ordering.

### Changed

- 🚫 **Generated Dart Handling**: `*.g.dart` files are now automatically excluded from non-actionable analyzer findings while still contributing where required for project-wide analysis.
- 📁 **Default Exclusions**: Added `integration_test` to default excluded directories for file discovery and metrics scanning.

## [0.9.15] 2026-02-19

### Added

- 📏 **Code Size Analyzer**: New analyzer for LOC threshold violations across files, classes, functions, and methods.
- ⚙️ **Configurable Code Size Thresholds**: Added `.fcheck` options under `analyzers.options.code_size`:
  - `max_file_loc` (default: `900`)
  - `max_class_loc` (default: `800`)
  - `max_function_loc` (default: `700`)
  - `max_method_loc` (default: `500`)
- 🖼️ **Code Size SVG Export**: Added `--svgsize` CLI flag to generate `fcheck_code_size.svg` treemap output.

### Changed

- 📈 **Compliance Scoring**: Code size now contributes to analyzer scoring and focus area suggestions.

## [0.9.14] 2026-02-18

### Added

- 📊 Dashboard now reports
  - class, method, and function counts.
  - pubspec dependency counts.

### Changed

- 🖥️ Improved CLI output readability with better path and filename coloring.
- 🔢 `--list` now accepts values from 0 to 999.

### Fixed

- 🐛 Corrected line reporting in "one class per file" output.
- 🧹 Resolved all fcheck warnings reported by fcheck on this codebase.

## [0.9.13] 2026-02-17

### Added

- 🧹 **Dead Code Method Detection**: Extended dead code analysis to detect unused methods in classes, mixins, enums, and extensions - not just top-level functions.
- 📝 **Documentation**: Updated README.md and RULES_DEAD_CODE.md to reflect the new method detection capability.

### Changed

- 🖼️ **SVG Folder Improvements**: Enhanced folder dependency visualization with snug gutters and improved edge positioning for cleaner graphs.

## [0.9.12] 2026-02-16

### Fixed

- 🐛 **Layers Analyzer False Positives**: Fixed incorrect folder layer violation detection that was flagging valid parent-child folder dependencies as violations.
  - Changed folder layer computation from MIN to MAX to represent the deepest position of any file in a folder
  - Added logic to allow parent folders to depend on their child subfolders without triggering violations
  - Removed false cross-layer dependency violations that were causing incorrect warnings

### Changed

- 📝 **Documentation**: Updated `RULES_LAYERS.md` to document the new folder layer assignment behavior and violation detection rules
- 🔄 **Terminology**: Changed "higher/lower layers" to "above/below" for clearer understanding of layer hierarchy

## [0.9.11] 2026-02-16

### Added

- 📊 **Enhanced Metrics Analyzer**: New `MetricsAnalyzer` class with scoring logic, focus area detection, and compliance score calculation.
- 📝 **App Strings Analysis**: New `AppStrings` class to extract and analyze application string constants for better code understanding.
- 🧪 **Improved Test Performance**: Optimized test execution with faster test setup and teardown.

### Changed

- 🖥️ **Console Layer Violations**: Improved console reporting for layer folder violations with detailed violation information.
- 🔧 **Hardcoded Strings Logic**: Improved hardcoded string detection to also work for Dart CLI applications (not just Flutter).
- 🛠️ **Publish Script**: Updated `tool/publish.sh` to use Flutter test instead of Dart test for better compatibility.
- ✅ **Code Coverage**: Increased test coverage to 87%.

## [0.9.10] 2026-02-12

### Added

- 📚 Added a documentation analyzer to detect missing docs for public APIs and complex private functions.

### Changed

- 🎨 Updated dashboard ordering and styling, including swapped duplicate-code/dependencies columns and red rendering for comment ratios below 10%.

## [0.9.9] 2026-02-12

### Added

- 🎯 Added a deterministic compliance scorecard with overall score, focus area, and suggested next investment area.
- 📊 Included compliance score details in JSON output (`summary.complianceScore` and `compliance` block).
- 🆘 Added `--help-score` CLI flag to show compliance scoring guidance.

### Changed

- 🖥️ Refined CLI console output layout to include a scorecard section and a denser dashboard summary.
- ✅ Expanded scoring-focused CLI and metrics test coverage.

### Fixed

- 📝 Corrected the dashboard typos.

## [0.9.8] 2026-02-10

### Added

- 🆘 Added `--help-ignore` CLI flag to show per-analyzer ignore directives and `.fcheck` ignore setup guidance.

### Changed

- ♻️ Reused layers analysis results from the main analysis pass when generating graph outputs, instead of running a second layers-analysis traversal.

### Fixed

- ⚡ Removed redundant CLI layers-analysis work during regular runs, reducing unnecessary overhead while preserving output behavior.

## [0.9.7] 2026-02-10

### Added

- 🧩 Shared dependency URI utilities for consistent project import/export resolution across analyzers.

### Changed

- 🖥️ Improved console list formatting for issue lines and duplicate-code alignment.
- 🔧 Refactored analyzer, graph, and config internals to remove duplicated logic and keep behavior consistent.

### Fixed

- 🧭 Project metadata resolution now correctly infers package name/version/type when analyzing from folders without a root `pubspec.yaml`, and returns `unknown` for ambiguous multi-pubspec workspaces.
- ✅ Updated duplicate-code output test expectations after formatting improvements.

## [0.9.6] 2026-02-10

### Added

- 🧬 **Code Duplication Detection**
  - Duplicate-code analysis for similar executable blocks (functions/methods/constructors) using normalized token comparison.
  - Added file-level ignore support with `// ignore: fcheck_duplicate_code`.
  - Support for `.fcheck` options for `similarity_threshold`, `min_tokens`, and `min_non_empty_lines`.

### Changed

- README positioning as an 8-in-1 deterministic workflow.

### Fixed

- removed remaining magic-number literals in duplicate-code analyzer utilities by introducing named constants

## [0.9.5] 2026-02-09

### Added

- support for .fcheck config file

### Fixed

- normalize input path

## [0.9.4] 2026-02-09

### Added

- ✅ Added more test, code coverage is now at 81%

### Changed

- 🧭 **Layers Analyzer** now runs through the unified single directory pass for more consistent dependency analysis.
- 📘 Updated `RULES_LAYERS.md` guidance to match the latest layers analysis behavior.
- 🖥️ Refactored CLI console input/output into focused modules and simplified output rendering paths.
- 🎨 SVG graph exports now use adaptive text sizing to keep labels and titles readable across different graph densities.

## [0.9.3] 2026-02-08

### Added

- 🧾 Control list output (console only)

```bash
fcheck --list none       # summary only
fcheck --list partial    # top 10 per list (default)
fcheck --list full       # full lists
fcheck --list filenames  # unique file names only
```

### Changed

- 📚 Test Code Coverage now at 76%

## [0.9.2] 2026-02-08

### Fixed

- 🧰 **Dead Code Analyzer**: Treat generic class declarations (e.g. `class Box<T>`) as their base class name so usages like `Box<int>` no longer get flagged as dead classes.

## [0.9.1] 2026-02-08

### Fixed

- 🧰 **Dead Code Analyzer**: Avoid flagging constructor field parameters (`this.foo`) as unused when they initialize class properties.
- 🧩 **Dead Code Analyzer**: Avoid flagging parameters in `@override` methods or abstract/external signatures with empty bodies.

## [0.9.0] 2026-02-08

### Added

- 🧹 **Dead Code Analyzer**: Detects dead files, unused top-level classes/functions, and unused local variables using dependency reachability and symbol usage tracking.
- 🚫 **Dead Code Ignore**: New `// ignore: fcheck_dead_code` directive for file-level and node-level suppression.
- 📚 **Rules**: Added `RULES_DEAD_CODE.md` documentation.

### Changed

- 🧩 **Layers Dependency Graph**: Conditional imports/exports (`if (dart.library...)`) are now included in dependency resolution.
- 📊 **Metrics Output**: Added dead code counts and issue lists to CLI and JSON reports.

## [0.8.6] 2026-02-07

### Added

- 🧵 **Hardcoded Strings**: Added support for additional ignore comments (`hardcoded.string`, `hardcoded.ok`, and `avoid_hardcoded_strings_in_widgets`) to suppress specific string literals.

### Changed

- 🔢 **CLI Output**: Counts now use comma separators for thousands grouping.

## [0.8.5] 2026-02-06

### Changed

- 🔐 **Secrets Detection**: Generic secrets now extract assignment values (including triple-quoted strings) and apply entropy/length checks to the value, reducing false positives on full-line scans.
    GH <https://github.com/vteam-com/fCheck/issues/2>
- 🧾 **CLI Output**: Standardized status markers (`[✓]`, `[!]`, `[✗]`) and clarified report messaging, including explicit secrets counts and always showing excluded file counts.
- 📚 **Docs**: Updated rules and comments.

### Removed

- 🧹 **Dead Code**: Dropped legacy per-analyzer classes now superseded by the unified delegate-based analyzer runner.

## [0.8.4] 2026-02-06

### Added

- 📚 **Rules**: Added per-domain rule documents for:
  - hardcoded strings,
  - magic numbers,
  - secrets,
  - code sorting,
  - layers

### Changed

- 🧠 **Hardcoded String Detection**: Improved Flutter vs Dart project handling to make string detection rules project-aware
- 🧹 **Analyzer Refactor**: Reduced duplication across analyzers and utilities.

## [0.8.3] 2026-02-04

### Added

- 🔍 **Hidden Folder Filtering**: Automatically exclude files in hidden directories (starting with '.') from analysis
- 📊 **Excluded Files Listing**: New `--excluded`/`-x` CLI flag to list all excluded files and directories
- 📋 **Comprehensive Exclusion Reporting**: Display excluded Dart files, non-Dart files, and directories separately
- 🎯 **JSON Support for Exclusions**: Full JSON output support for excluded files listing
- 📚 **Enhanced Documentation**: Updated README.md with comprehensive documentation for excluded files functionality

### Changed

- ⚡ **Unified Directory Scanning**: Enhanced `scanDirectory` method to return excluded file/folder counts in addition to regular metrics
- 🏗️ **File Enumeration Logic**: Updated `listDartFiles` method to skip hidden directories consistently
- 📊 **Performance Optimization**: Maintained 67-72% performance improvement while adding new exclusion tracking

## [0.8.2] 2026-02-03

### Changed

- 📘 Clarified the README "Magic Numbers" guidance so it now explains the new definition, outlines when literals are allowed (descriptive const/static/final declarations and annotations/const expressions), and shows how to fix detections by replacing inline literals with named constants before referencing the opt-out directive.

## [0.8.1] 2026-02-02

### Added

- ⏱️ **Execution Timing**: Added elapsed time display in the footer showing how long the analysis took to run
- 📊 **Performance Visibility**: Footer now shows "fCheck completed (X.XXs)" to help users track analysis performance
- 🎯 **JSON Compatibility**: Timing display is automatically suppressed in JSON output mode to maintain clean format

## [0.8.0] 2026-02-02

### ⚡ **Major Performance Optimization**

- 🚀 **Unified Analysis Architecture**: Implemented single-pass file traversal with delegate pattern, eliminating redundant file operations and AST parsing
- 📈 **67-77% Performance Improvement**: Analysis now runs 67-77% faster by performing one file discovery and one AST parse per file shared across all analyzers
- 🔄 **Delegate Pattern**: All analyzers (HardcodedString, MagicNumber, SourceSort, Layers, Secrets) now work from shared parsed file context
- 🎯 **Zero Breaking Changes**: All existing functionality preserved with dramatic performance improvements

### 🏗️ **Architecture Refactoring**

- 📁 **Reorganized Analyzer Structure**: Moved all analyzers to `src/analyzers/` directory for better organization
- 🔧 **AnalyzerRunner**: New unified analysis engine replaces individual analyzer traversals
- 📋 **AnalysisFileContext**: Shared file context eliminates redundant I/O operations
- 🎨 **Cleaner Codebase**: Removed old individual analyzer strategy, fully migrated to unified approach

### 🔍 **Secret Detection**

- 🛡️ **Advanced Secret Analyzer**: Comprehensive secret detection rules
- 🔑 **Multiple Secret Types**: AWS keys, GitHub PATs, Stripe keys, Bearer tokens, Private keys, Email PII, High entropy strings
- 📊 **Entropy-Based Detection**: Advanced entropy calculation for unknown secret patterns
- 🎯 **Improved Accuracy**: Better false positive reduction with configurable thresholds

### 🧹 **Code Quality Improvements**

- ✅ **One Class Per File**: Fixed violations in analyzer files by proper separation
- 📝 **Documentation**: Added comprehensive documentation for all new unified analysis components

### Changed

- ⚡ **Default Analysis Method**: `analyze()` now uses unified high-performance approach automatically
- 🗂️ **File Organization**: Restructured analyzer directories for better maintainability
- 📊 **Result Processing**: Optimized result aggregation with type-safe handling

---

## [0.7.3] 2026-02-01

### Added

- 🔍 **Enhanced pubspec.yaml Detection**: Implemented parent directory traversal to find pubspec.yaml when analyzing from subdirectories, ensuring project name and version are always available regardless of analysis starting point
- 📊 **Improved SVG Folder Display**: Enhanced folder-based SVG visualization to show project name, version, and input folder information instead of generic "." root folder
- 🎨 **Smart Folder Title Formatting**: Implemented intelligent title display - shows only "Project vVersion" when folder name matches project name, or multi-line format "Folder\nProject vVersion" when they differ

### Changed

- 📁 **Folder Name Extraction**: Improved folder name detection logic using proper path handling to ensure accurate folder names in SVG outputs
- 🎯 **SVG Text Rendering**: Enhanced SVG text rendering with proper multi-line support using `<tspan>` elements for better visual hierarchy

## [0.7.2] 2026-01-31

### Changed

- 🛡️ **Default Localization Filtering**: Automatically hide generated localization files (`app_localizations_*.dart`) from analysis and dependency graphs by default while keeping the main entry point to avoid cyclic dependency noise.
- 🧹 **Code Cleanup**: Removed magic number violations across the codebase by introducing named constants for better maintainability.

## [0.7.1] 2026-01-31

### Added

- 🎨 **SVG Style Improvements**: Enhanced CSS styles for SVG exports
- 🏷️ **Badge Tooltips**: Improved tooltip text for better clarity
- 📁 **Folder Layout**: Refined virtual sub-folder logic for folder dependency graphs
- 📝 **Code Documentation**: Updated internal comments for better maintainability

## [0.7.0] 2026-01-30

### Breaking change

- **Unified Ignore Directive System**: Replaced inconsistent ignore patterns with a standardized `// ignore: fcheck_<domain>` format across all analysis domains

### Added

- 🎯 **Generic Ignore Pattern**: New standardized format `// ignore: fcheck_<domain>` for all ignore directives
- 🔧 **One Class Per File Ignore**: Support for `// ignore: fcheck_one_class_per_file` to skip one-class-per-file rule for individual files
- 🧮 **Magic Number Ignore**: Enhanced support for `// ignore: fcheck_magic_numbers` with consistent pattern matching
- 📝 **Hardcoded String Ignore**: Improved `` directive handling
- 🏗️ **Layers Ignore**: Added `// ignore: fcheck_layers` for layer architecture violations
- 📚 **Comprehensive Documentation**: Updated all ignore directive examples and documentation

## [0.6.2] 2026-01-29

### Added

- 🧮 **Magic Number Ignore**: Support for `// fcheck - ignore magic numbers` comment directive to skip magic number analysis for individual files.

## [0.6.1] 2026-01-29

### Added

- 🏷️ **Tooltip Consistency**: Standardized all edge tooltips to use "Source ▶ Target" format across all graph export formats

### Changed

- ⚡ **Performance**: Reduced code duplication and improved maintainability of edge rendering logic

## [0.6.0] 2026-01-29

### Added

- 🔺 **Triangular Directional Badges**: New BadgeModel class with triangular badges that indicate dependency direction (incoming blue pointing west, outgoing green pointing east)
- 📐 **Enhanced Badge Design**: Triangular badges with rounded corners, improved text positioning, and better visual alignment with dependency edges
- 📚 **Comprehensive Documentation**: Added detailed DartDoc comments to BadgeModel class and all its methods
- 🔄 **Edge Alignment Fix**: Updated SVG edge rendering to properly connect to triangular badge centers instead of old circular badge positions

### Changed

- 🎯 **Badge System Refactor**: Complete refactor from circular badges to directional triangular badges with improved visual design
- ⚡ **Performance Improvements**: Optimized badge rendering and edge calculations for better SVG generation

## [0.5.2] 2026-01-29

### Added

- 🧮 **Magic Number Detection**: New feature to detect numeric literals that should be expressed as named constants to make intent clearer

### Changed

- 🔧 Replaced the build_runner-based version builder with a simple bash script that generates `lib/src/models/version.dart` from `pubspec.yaml`.

### Added

- you can optionally add  ```// fcheck: ignore-one-class-per-file``` to a file to ignore the one-class-per-file rule

## [0.5.1] 2026-01-28

### Changed

- 🔧 Replaced the build_runner-based version builder with a simple bash script that generates `lib/src/models/version.dart` from `pubspec.yaml`.

### Added

- you can optionally add  ```// fcheck: ignore-one-class-per-file``` to a file to ignore the one-class-per-file rule

## [0.5.0] 2026-01-27

### Breaking

- 📦 **Library API rename**: `package:fcheck/fcheck.dart` now exposes `AnalyzeFolder` (old `FCheck` is deprecated alias). CLI flags/behavior are unchanged.

### Changed

- 📚 Docs updated to reflect the public API and current source layout.
- 🧹 Shared SVG helpers consolidated in `svg_common.dart` for both SVG generators (no CLI impact).

## [0.4.5] 2026-01-27

### Added

- 📋 **Version Display**: Added `--version` / `-v` flag to show fCheck CLI version
- 🏷️ **Project Metadata**: Analysis reports now include the project name and version from pubspec.yaml
- 🎯 **Enhanced CLI**: Improved argument parsing with better positional vs named argument handling

## [0.4.4] 2026-01-27

### Changed

- ⚠️/❌ **Localization-Aware Hardcoded Strings**: Hardcoded strings now surface as errors (❌ with sample listings) only when a project uses localization (l10n/AppLocalizations/.arb). Non-localized projects show a caution count (⚠️) without listing individual strings.
- 📄 **Docs**: README documents the new localization-aware hardcoded string behavior.

## [0.4.3] 2026-01-26

### Added

- **Shared Diagram Helpers**: Introduced `graph_format_utils.dart` to centralize label normalization, edge counts, and empty-graph stubs used by all diagram generators.

### Changed

- **Refactor**: Mermaid and PlantUML generators now consume the shared helpers, reducing duplication and keeping node IDs/counters consistent.
- **Docs Refresh**: Update comments and README visualization options for Mermaid/PlantUML outputs.

## [0.4.2] 2026-01-24

### Fixed

- 🐛 **Dependency Detection**: Fixed generator import dependencies not showing in `bin/fcheck.dart` by properly qualifying generator function calls with package prefixes.
- 🔗 **SVG Visualization**: Ensured all dependencies from `fcheck.dart` to graph exporters (`export_mermaid.dart`, `export_plantuml.dart`, `export_svg.dart`) are properly displayed in the dependency graph.

### Changed

- 📦 **Import Structure**: Updated generator imports in `bin/fcheck.dart` to use proper package prefixes for better code organization and dependency tracking.

## [0.4.1] 2026-01-23

### Fixed

- 🐛 **Subdirectory Analysis**: Fixed package import resolution when running analysis on a subdirectory (e.g., `lib/`) by correctly identifying the project root.
- 📐 **SVG Layout**: Optimized column-based layout to ensure consistent grouping and correct layer ordering (Layer 1 on the left).
- 🎨 **SVG Z-Order**: Refined drawing order (Layers -> Nodes -> Edges -> Badges -> Labels) so edges are drawn on top of nodes, but behind text.
- ✨ **Visual Polish**: Added outline dilate filter to node labels for superior readability against edges.
- ✨ **Visual Polish**: Added white shadow filter to nodes to improve legibility against background edges.

- 📐 **Node Sorting**: Updated intra-column sorting to prioritize Incident dependencies (Incoming descending, then Outgoing descending), and finally alphabetical.

### Added

- ✨ **JSON Output Mode**: New `--json` flag to output all analysis results in structured JSON format.
- 🏗️ **Robust Layering Analysis**: Implemented Tarjan's SCC algorithm to correctly handle circular dependencies.
- 📐 **Top-Down Layering Logic**: Improved layering algorithm for consistent "cake" layout.

### Changed

- 📝 **Documentation**: Major improvements to layers layout documentation and `README.md`.
- ⚡ **Model Updates**: Metrics and issues now support JSON serialization.

## [0.3.5] 2026-01-21

### Added

- 📚 Comprehensive API documentation for all public constructors and methods
- 🏗️ Private constructor for `FileUtils` utility class to prevent instantiation
- 📖 Enhanced documentation for `ClassVisitor.visitClassDeclaration` method
- 🔧 Added explicit constructor documentation for hardcoded string analysis
- 📋 Complete documentation for all `@override` methods across the codebase

## [0.3.4] 2026-01-21

### Added

- 🛠️ Global CLI executable support via `executables` configuration
- 📦 Users can now install fcheck globally: `dart pub global activate fcheck`
- 🖥️ Direct command execution: `fcheck ./path/` (after global activation)

## [0.3.3] 2026-01-20

### Added

- ✨ Support for positional path arguments (e.g., `dart run fcheck ./path/`)
- 🆕 `--input/-i` option replacing `--path/-p` for better CLI design
- 📚 `--help/-h` flag with comprehensive usage information
- 🎯 'Explicit option wins' logic when both named and positional arguments provided

### Changed

- 🔄 CLI argument parsing to support both positional and named arguments
- 📝 Improved usage messages and help text

### Fixed

- 🐛 Positional arguments now work correctly (original issue resolved)

## [0.3.2] 2026-01-20

- ✨ Added `--fix` / `-f` flag for automatic sorting fixes
- 🔧 Automatically fixes sorting issues by writing properly sorted code back to files
- Refactored sort_source.dart into separate files: source_sort_issue.dart, class_visitor.dart, member_sorter.dart, source_sort_analyzer.dart
- Added silent mode to ProjectMetrics.printReport() to suppress console output during testing

## [0.3.1] 2026-01-20

- Improved pubspec.yaml description with detailed package information (168 characters)
- Added comprehensive documentation for all public APIs in sort_source.dart

## [0.3.0] 2026-01-20

### Added

- ✨ **Source Code Sorting**: New feature to check if Flutter class members are properly sorted
- 📋 **Member Organization Validation**: Ensures Flutter classes follow consistent member ordering
- 🔧 **Automatic Member Sorting**: Detects when class members need reordering for better code organization

### Technical Details

- Added sorting analyzer for analyzing class member ordering
- Added `MemberSorter` class for sorting class members according to Flutter best practices
- Integrated sorting checks into the main analysis pipeline
- Supports proper ordering: constructors → fields → getters/setters → methods → lifecycle methods

## [0.2.0] 2026-01-20

### Changed

- Upgraded analyzer package to ^10.0.1 for better compatibility
- Updated code to use new analyzer API methods (replaced deprecated name.lexeme with toString())
- Modified file analysis to exclude example/, test/, tool/, and build directories from production code metrics
- Migrated sort_source.dart to work with analyzer ^10.0.1 API changes
- Updated sorting analyzer to use consistent directory exclusion filtering

### Fixed

- Removed unused _classNode field from MemberSorter class
- Fixed compatibility issues with analyzer package version 10.x
- Resolved issue where example directory with intentional "bad code" was being analyzed
- Updated deprecated analyzer API usage in sort_source.dart with appropriate ignore comments
- Fixed dangling library doc comments in bin/fcheck.dart and project_metrics.dart

## [0.1.0] 2026-01-20

### Added

- Initial release of fcheck - a Flutter/Dart code quality analysis tool
- Project structure analysis (folders, files, lines of code, comment ratios)
- One class per file rule enforcement
- Hardcoded string detection
- Command-line interface with path options
- Comprehensive test suite
- MIT license
- Repository information in pubspec.yaml

### Features

- Analyze Flutter and Dart projects for code quality metrics
- Detect violations of one class per file rule
- Identify potential hardcoded strings
- Generate detailed quality reports
- CLI support with customizable paths

### Technical Details

- Built with Dart SDK >=3.0.0 <4.0.0
- Uses analyzer package for AST parsing
- Supports both individual file and directory analysis
- Cross-platform command-line tool
