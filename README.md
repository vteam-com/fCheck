# fCheck

fCheck provides fast local quality analysis for Flutter and Dart projects with 0-100% compliance scoring. Single analysis pass covering architecture, maintainability, and safety issues beyond standard linting, with deterministic CLI/JSON reports for CI/CD pipelines and fully private execution: it does not require any AI service, no network calls are needed, and no source code is sent to external services.

## New in 1.6.0: reuse fCheck in any app

fCheck is no longer just a CLI. `package:fcheck/fcheck.dart` now exports the full result model (`ProjectMetrics`, every `*Issue` type, `CodeSizeArtifact`, `FileMetrics`, …) and `AnalyzeFolder.fromConfig(config)` runs the exact same analysis as the CLI, honoring the project's `.fcheck` file. Build fCheck into your own IDE, dashboard, bot, or AI review pipeline. See [Use as a Dart package](#option-3-use-as-a-dart-package-in-your-apptool).

**Showcase: [FIDE](https://github.com/vteam-com/FIDE)**, the open-source Flutter Integrated Developer Environment, uses fCheck under the hood to power its AI code reviews: fCheck finds the largest classes, the most coupled files, layer violations, and near-duplicate code, and FIDE hands only that focused context to the AI instead of the whole `lib` folder.

👉 **Building Flutter apps? Give [FIDE](https://github.com/vteam-com/FIDE) a try for all your Flutter projects**: a Flutter-first IDE, built in Flutter, with fCheck quality insights built in. Stars, issues, and contributions are welcome.

## Why fCheck

- Single local run for multiple quality domains
- Deterministic output for CI and code review
- 100% private local execution (no AI service, no code sent externally)
- Console, JSON, and diagram outputs
- Includes test discovery metrics (`hasTests`, `testDirectories`, `testFiles`, `testDartFiles`, `testCases`)
- Works as a CLI tool
- Works as a Dart package in your own app/tooling

## Checks Included

- `code_size`
- `dead_code`
- `documentation`
- `duplicate_code`
- `hardcoded_strings`
- `layers`
- `localization`
- `magic_numbers`
- `one_class_per_file`
- `secrets`
- `source_sorting`
- `widget_state`

Informational, not scored: app icons of each platform folder (Android `mipmap` densities and `android:icon`, iOS/macOS asset catalog icon sets including an opaque iOS App Store icon, web favicon and manifest icons, the Windows `.ico` sizes, the Linux GTK window icon), and legacy CocoaPods iOS packages.

Detailed behavior and edge cases are documented in `RULES*.md`.

### Layers scoring

- Since `1.4.0`, upward folder-layer dependencies emitted as `wrongFolderLayer` are not visual-only warnings anymore. They still render as warnings in reports, but they now reduce the `Layers architecture` analyzer score and the overall compliance score.

### Hardcoded strings: how it works

- Flutter projects use opt-out hardcoded-string detection: most string literals are analyzed by default, then technical, diagnostic, declaration, and framework-specific cases are excluded.
- If project localization is `OFF`, hardcoded-strings runs in passive mode (`[-]`), reports only the total count, and does not affect compliance score/focus area.
- If project localization is `OFF`, hardcoded-string findings are also excluded from SVG warning tint/counters (`fcheck_files.svg`, `fcheck_folders.svg`, `fcheck_loc.svg`).
- If localization is `ON`, hardcoded-strings is active and reports detailed issue entries.

- Flutter projects: fcheck scans most string literals, then skips known non-user-facing categories such as imports, annotations, `@Preview` widget preview code, const declarations, explicit typed `String` declarations used as reusable identifiers/constants, localization calls, generated files, logger/debug output, `throw` diagnostics, `toString()` bodies, technical strings, paths, URLs, query strings, lookup keys, and similar infrastructure values.
- Dart projects: fcheck keeps a narrower focus and primarily reports strings passed to `print()`.
- Localization-aware behavior still applies:
  - localization `OFF`: summary count only, passive mode
  - localization `ON`: detailed issue list

### Hardcoded strings: what to do with findings

- Move repeated UI copy into named constants when the text is internal to the codebase and not part of a localization workflow.
- Move user-facing product text into your localization system (`.arb`, `AppLocalizations`, or equivalent) when the app already supports localization or is expected to.
- Keep technical strings technical: paths, route fragments, query strings, identifiers, analytics keys, backend field names, logger text, exception diagnostics, and reusable typed declarations should remain non-user-facing and are increasingly auto-excluded by fcheck.
- Prefer a named constant even when localization is not needed. A constant gives one source of truth, reduces typo drift, simplifies refactors, and makes intent obvious during review.

### Hardcoded strings: industry best practice

- Avoid scattering raw literals through business logic, widgets, services, and backend adapters.
- Use `const` where possible for stable reusable values.
- Use typed named declarations for reusable non-localized identifiers.
- Use localization for customer-facing copy instead of embedding text inline.
- Treat every new hardcoded-string finding as a clean-code prompt: either extract it, localize it, or explicitly justify and suppress it.

### Hardcoded strings: opt out and suppression

- Disable the analyzer globally in `.fcheck`:

```yaml
analyzers:
  disabled:
    - hardcoded_strings
```

- Use opt-in mode and omit `hardcoded_strings`:

```yaml
analyzers:
  default: off
  enabled:
    - magic_numbers
    - secrets
```

- Suppress a specific source line or file only when the literal is intentionally technical/non-user-facing:

```dart
// ignore: fcheck_hardcoded_strings
final debugLabel = 'ContactsNotifier';
```

Use suppression sparingly. The preferred path is to extract or localize the string rather than silence the rule.

### Localization: how it works

- fCheck automatically detects when a project uses Flutter localization and analyzes translation completeness.
- Reads `arb-dir` from `l10n.yaml` configuration to locate ARB files (defaults to `lib/l10n/` when not specified).
- Scans for ARB files (`.arb`) in the configured directory and analyzes translation coverage across all supported languages.
- Falls back to project-wide ARB file search when the configured directory has none, and prefers English as the base language when available.
- Identifies missing translations by comparing each language file against the base language.
- Reports coverage percentage and missing translation count for each incomplete language.
- Supports common ARB file naming patterns: `app_en.arb`, `messages_es.arb`, `l10n_fr.arb`, etc.
- Supports locale variants such as `app_pt_BR.arb` and `app_zh_Hans.arb`.
- Handles metadata keys (starting with `@` or `@@`) appropriately by excluding them from translation analysis.
- Respects `@key.description` hints such as `DO NOT TRANSLATE`, `ignore`, or `reviewed` in either the base ARB or translated ARB and excludes those keys from coverage checks.
- Treats empty strings, untranslated copies, and placeholder mismatches as incomplete translations.
- Warns on duplicate top-level ARB keys so overwritten entries do not go unnoticed.
- Warns when an English base-locale key exists in ARB but is never referenced from app Dart source under `lib/`, helping catch orphan/dead strings.

### Localization: what it reports

For each language with incomplete translations:

- Language code (e.g., 'es', 'fr', 'de')
- Language display name (e.g., 'Spanish', 'French', 'German')
- Number of missing translations
- Total number of strings in base language
- Coverage percentage (0.0% to 100.0%)

### Localization: best practices

- Ensure all user-facing strings are translated before releasing new features.
- Use descriptive keys in ARB files to maintain translation context.
- Regularly review translation completeness, especially when adding new features.
- Consider using translation management tools for large-scale projects.
- Test your app with different locales to ensure proper fallback behavior.

### Localization false positives

Use the localization guidance from `fcheck --help-ignore` to handle findings that are intentional or project-specific:

- Intentional identical text or brand names: add ARB metadata such as `@key.description: "reviewed"` or `DO NOT TRANSLATE`
- Expected non-translations: use `ignore` in the key description when you want fCheck to skip the entry
- Duplicate keys: fix the ARB file so each top-level key appears only once; the analyzer warns because later entries overwrite earlier ones
- Placeholder drift or empty strings: correct the translation, do not suppress unless the value is intentionally exempted
- Unused English keys: remove orphan ARB entries that are no longer referenced from app code, or wire the key back into the UI if it is still needed

Example:

```arb
"anapayTitle": "anapay",
"@anapayTitle": {
  "description": "reviewed"
}
```

Code-size LOC note:

- Localization Dart files are excluded from LOC code-size evaluation (`lib/l10n/**`, `app_localization.dart`, `app_localizations.dart`, and generated locale variants such as `app_localizations_<locale>.dart`).

## Install

### Option 1: Global CLI

```bash
dart pub global activate fcheck
fcheck .
```

### Option 2: Project Dev Dependency

```bash
dart pub add fcheck -d
dart run fcheck .
```

### Option 3: Use as a Dart package in your app/tool

```bash
dart pub add fcheck
```

```dart
import 'dart:io';
import 'package:fcheck/fcheck.dart';

void main() {
  // Honors the project's .fcheck file, like the CLI
  final config = FcheckConfig.loadForInputDirectory(Directory('.'));
  final metrics = AnalyzeFolder.fromConfig(config).analyze();
  print('Score: ${metrics.complianceScore}%');
  for (final issue in metrics.duplicateCodeIssues) {
    print(issue);
  }
}
```

`analyze()` is synchronous and parses every file; in a Flutter app run it off the UI thread, e.g. `await Isolate.run(() => AnalyzeFolder.fromConfig(config).analyze())`.

To check a planned change before making it, such as moving files between folders, give `validateLayers` the dependency graph it would make: it returns the Layers issues fCheck would then report, the same as `metrics.layersIssues` for the current graph (`metrics.dependencyGraph`).

To draw the folders diagram your own way, `folderLayersOf(metrics.dependencyGraph, issues: metrics.layersIssues)` returns what `fcheck_folders.svg` shows: the folders nested as in the file tree with their levels and files, and the dependencies between sibling folders with the imports making them, flagged upward or in a cycle.

#### Real-world example: FIDE

[FIDE](https://github.com/vteam-com/FIDE) runs fCheck on a background isolate and loosens duplicate detection to catch code that was copied and has since drifted, before feeding the findings to its AI review:

```dart
import 'dart:io';
import 'dart:isolate';

import 'package:fcheck/fcheck.dart' as fcheck;

Future<fcheck.ProjectMetrics> analyze(
  String projectPath, {
  bool nearDuplicates = false,
}) => Isolate.run(
  () => fcheck.AnalyzeFolder.fromConfig(
    fcheck.FcheckConfig.loadForInputDirectory(Directory(projectPath)),
    duplicateCodeSimilarityThreshold: nearDuplicates ? 0.75 : null,
    duplicateCodeMinNonEmptyLineCount: nearDuplicates ? 6 : null,
  ).analyze(),
);

// Then use the typed results, e.g. the largest classes:
// final classes = [...metrics.codeSizeClassArtifacts]
//   ..sort((a, b) => b.linesOfCode.compareTo(a.linesOfCode));
```

See the full integration in FIDE's [`lib/providers/code_review.dart`](https://github.com/vteam-com/FIDE/blob/main/lib/providers/code_review.dart).

## Quick Start (CLI)

```bash
# Analyze current folder
fcheck .

# Analyze another folder
fcheck ../my_app
fcheck --input ../my_app

# JSON output
fcheck --json

# Full list output
fcheck --list full

# Generate diagrams
fcheck --svg --mermaid --plantuml

# Auto-fix source sorting issues (class members, import directives, pubspec dependencies)
fcheck --fix

# Enforce 100% compliance (exits with non-zero code if score < 100)
fcheck --strict
```

### What `--fix` does

- Rewrites Dart source files and `pubspec.yaml` in place.
- Applies only `source_sorting` auto-fixes:
  - Reorders Flutter widget class members to match fCheck sorting rules.
  - Reorders `import` directives with these groups:
    - `dart:*`
    - all `package:*` imports (including `flutter` and your own package), alphabetical
    - other absolute URIs (for example `http:`)
    - relative imports
  - Inserts one blank line between import groups.
  - Rewrites relative imports that resolve under `lib/` to `package:<this-package>/...`.
  - Sorts the `dependencies`, `dev_dependencies` and `dependency_overrides` of `pubspec.yaml` by package name, only when the project's nearest `analysis_options.yaml` (in the project or a parent folder, as in a monorepo; or a file it includes, such as `package:very_good_analysis/...`) turns on the Dart `sort_pub_dependencies` lint, which `dart fix` cannot fix; a project not linting it keeps its order. Each entry keeps the comments above it and its nested lines; in a reordered section, blank lines under its key stay, those closing it stay at its end, and those between entries are dropped.
- Does not auto-fix other analyzers; it only reports their issues.

## Sample Bash Output

```bash
$ fcheck .
↓------------------------------ fCheck 1.6.9 -------------------------------↓
Input              : /path/to/project
Dart Project       : my-cool-app (version: 9.0.0)
Platforms          : [✓Android] [✓iOS]  [✓MacOS] [✓Windows] [✓Linux]   [✓Web]
--------------------------------- Dashboard ---------------------------------
Dependencies       :               5  |  DevDependencies    :               2
Folders            :              21  |  Classes            :              66
Files              :             120  |  Widgets: Stateful  :              26
Excluded Files     :              39  |  Widgets: Stateless :              40
Dart Files         :              91  |  Methods            :             357
Lines of Code      :       15.0 KLoC  |  Functions          :             179
Comments           :     2,145 (14%)  |
----------------------------------- Tests -----------------------------------
Test Dart Files    :              35  |  Touched Dart Files :         41 (45%)
Test Cases         :             392  |  Touched Classes    :         31 (47%)
                                      |  Touched Methods    :        144 (40%)
                                      |  Touched Functions  :         73 (41%)
--------------------------------- Literals ----------------------------------
Strings            : 1,203 (64% dupe)
Numbers            :   842 (74 hardcoded)
--------------------------------- Analyzers ---------------------------------
[✓] Checks bypassed
[✓] Code size
[✓] Dead code
[✓] Documentation
[✓] Duplicate code
[✓] Hardcoded strings
[✓] Layers architecture
[✓] Localization  : OFF
[✓] Magic numbers
[✓] One class per file
[✓] Secrets
[✓] Source sorting
[✓] Widget states
--------------------------------- Scorecard ---------------------------------
Total Score        : 100%
Invest Next        : Maintain this level by enforcing fcheck in CI on every pull request.
↑------------------------ fCheck completed (1.73s) -------------------------↑
```

The `Touched ...` rows are a static inventory derived from test-file imports plus transitive project-local Dart dependencies. They indicate source reached by test dependency graphs, not code coverage.

## Configuration (`.fcheck`)

Create `.fcheck` in the input directory (`--input`) or current directory.

```yaml
input:
  root: app
  exclude:
    - "**/generated/**"
    - "**/*.g.dart"

analyzers:
  default: on
  disabled:
    - hardcoded_strings
    - source_sorting
  options:
    duplicate_code:
      similarity_threshold: 0.85 # 0.0..1.0
      min_tokens: 20
      min_non_empty_lines: 10
    code_size:
      max_file_loc: 900
      max_class_loc: 800
      max_function_loc: 700
      max_method_loc: 500
```

Notes:

- `analyzers.default` accepts `on|off` and `true|false`
- Opt-in mode:

```yaml
analyzers:
  default: off
  enabled:
    - magic_numbers
    - secrets
```

- Config precedence: built-in defaults < `.fcheck` < CLI flags
- `input.root` is resolved relative to the `.fcheck` file location
- `--exclude` adds patterns on top of `.fcheck` `input.exclude`

## Ignore Directives

Use top-of-file or line-level ignore directives:

```dart
// ignore: fcheck_dead_code
// ignore: fcheck_documentation
// ignore: fcheck_duplicate_code
// ignore: fcheck_hardcoded_strings
// ignore_for_file: avoid_hardcoded_strings_in_widgets
// ignore: fcheck_layers
// ignore: fcheck_magic_numbers
// ignore: fcheck_one_class_per_file
// ignore: fcheck_secrets
// ignore: fcheck_widget_state
```

CLI help to guide you on how to exclude some of checks

```bash
fcheck --help-ignore
```

Dead-code note:

- `// ignore: fcheck_dead_code` suppresses dead-code findings for that file's declarations, while keeping its dependencies/usages in global dead-code analysis.
- Dead-code usage tracking includes property-style getter/setter access and operator usage (`+`, `-`, `[]`, etc.) inferred from expression syntax.
- Declarations annotated with `@Preview` (including prefixed forms such as `@ui.Preview`) or `@pragma('vm:entry-point')` (plain or prefixed, or with a constant argument, which may be that pragma; on a class it also covers its methods) are treated as externally used and are not reported as dead (their file is still reported as dead when nothing imports it).
- A function or method whose name is only used inside itself (recursion, or a same-named wrapper such as `int foo() => utils.foo();`) is reported as dead, and so is the target it delegates to when nothing else uses it. This only applies where a framework cannot call the method without naming it: top-level functions other than `main`, static methods, extension methods, and instance methods of classes, enums and extension types without `extends`/`with`/`implements` (not mixins or mixin classes), except `toString`, `hashCode`, `==`, `noSuchMethod`, `call`, `toJson`, `iterator`, `moveNext`, `current`, `compareTo` and `runtimeType`, and declarations, or methods of a type, where the declaration or its type has an annotation other than a known SDK/`package:meta` one (it may mark code called from outside Dart, such as `@JSExport()`, or alias the entry-point pragma, such as `@vmEntryPoint`). A class that another type in reachable code extends (also through a class alias such as `class A = Base with M;`, or a `typedef` that a type extends), mixes in, implements, or constrains a mixin with `on` keeps its methods' self-references, since a subclass may expose them to a framework; types are matched by name. Inside public API files (in a package without `main()`: public `lib/` files and the files they `export`, whole, or include as a `part`), public-named self-references still count (private `_` ones never do). Only direct self-references are detected: mutual recursion, code only called from dead code, and classes only naming themselves are not.
- Getters read through object pattern fields (`Pt(x: final a)`, `Pt(:final x)`) and names in symbol literals (`#name`) count as used. In a package without `main()`, `part` files of public `lib/` libraries are public API like their library, and private (`_`) declarations in public files and their parts are still reported, since they can only be used inside their library (public-named members of a private class are not, since a public subclass may expose them, and neither is anything in a public file no entry point reaches or in a part with a second extension, as generated code is named, such as `user.freezed.dart`).

## Visual Outputs

Adjacent file-level SVG routing rule for nodes on the same row in adjacent columns:

- If the source node has exactly one outgoing edge, the edge is rendered as a straight line.
- If the source node has multiple outgoing edges, the same-row adjacent edge is rendered as a single arch (no elbows).

```bash
fcheck --svg            # shortcut: fcheck_packages.svg + fcheck_files.svg + fcheck_folders.svg + fcheck_loc.svg
fcheck --svg-dependency # fcheck_packages.svg (pubspec dependencies + dev_dependencies)
fcheck --svg-files      # fcheck_files.svg (file architecture graph)
fcheck --svg-folders  # fcheck_folders.svg
fcheck --svg-loc      # fcheck_loc.svg
fcheck --mermaid      # fcheck.mmd
fcheck --plantuml     # fcheck.puml

# Custom output base directory
fcheck --svg --mermaid --plantuml --output ./reports/fcheck

# Per-artifact file overrides
fcheck --svg --output-svg-dependency ./artifacts/graph/dependencies.svg
fcheck --svg --output-svg-files ./artifacts/graph/files.svg
fcheck --svg-folders --output-svg-folders ./artifacts/graph/folders.svg
fcheck --svg-loc --output-svg-loc ./artifacts/graph/loc.svg
fcheck --mermaid --output-mermaid ./artifacts/graph/fcheck.mmd
fcheck --plantuml --output-plantuml ./artifacts/graph/fcheck.puml
```

`fcheck_packages.svg` visualizes package edges from your `pubspec.yaml`:
project -> `dependencies` and project -> `dev_dependencies`.
Each package node includes the resolved lockfile version in smaller text and
an extended all-depth transitive dependency preview sourced from `dart pub deps`.

Package dependency badge rules:

- Direct package badges show the number of visible one-hop derived packages
  connected in this diagram.
- Package dependency count badges expose hover tooltips listing the visible
  peer packages represented by each count.
- First-hop derived package badges show incoming counts only for visible edges
  rendered in this diagram, not full-tree totals from `dart pub deps`.
- First-hop derived package badges are split by source column:
  - left badge = incoming edges from `dependencies`
  - right badge = incoming edges from `dev_dependencies`
- Shared first-hop derived packages can therefore render two separate incoming
  badges, one on each side, when both columns depend on the same package.
- First-hop derived packages connect to all deeper transitive package tiers
  using the same routed SVG edge style.
- Runtime badges are centered in the node footer below the version label.
- Flutter packages that declare platform metadata render compact node badges:
  `I` = iOS, `A` = Android, `W` = Windows, `M` = macOS, `L` = Linux,
  `B` = Browser.
- Plugin packages with native iOS support that still fall back to legacy
  CocoaPods render the package node in warning orange and the `I` badge in
  red; the node tooltip explains that no Swift Package Manager manifest was
  found. Packages with a Swift Package Manager manifest keep the standard
  styling. A federated iOS implementation the app replaced is not flagged:
  when a package under `dependencies` declares `flutter.plugin.implements` for
  the same plugin on iOS (e.g. `google_maps_flutter_ios_sdk10` next to
  `google_maps_flutter`), Flutter builds that one instead of the endorsed
  default. A CocoaPods plugin the app lists directly is always flagged,
  whatever the Flutter version.
- Package dependency edges expose hover tooltips with source package, target
  package, and resolved version.
- Pure Dart packages render a `Dart` badge instead of platform letters.
- The exporter reads package declarations from `platforms:`,
  `flutter.plugin.platforms` and `flutter.plugin.implements`, and falls back to `Dart` when a package pubspec
  is runtime-agnostic and does not depend on the Flutter SDK.

### Package Dependencies diagram

![fcheck package dependencies diagram](https://raw.githubusercontent.com/vteam-com/fCheck/main/fcheck_packages.svg)

### Layers Files diagram

![fcheck layers files diagram](https://raw.githubusercontent.com/vteam-com/fCheck/main/fcheck_files.svg)

### Layers Folder diagram

![fcheck Layer folders diagram](https://raw.githubusercontent.com/vteam-com/fCheck/main/fcheck_folders.svg)

Orange upward dependencies in `fcheck_folders.svg` are rendered from the final visual direction and are also emitted in CLI/JSON/report output as layers warnings (`wrongFolderLayer`) with the source Dart file path. That now includes the orange right-lane file edges, even inside folder cycles, so the reported findings match the folders SVG. As of `1.4.0`, those warnings also participate in compliance scoring instead of staying visual-only.

Warning/error-highlighted file and folder nodes in layers SVGs now use a softer transparent gradient tint (instead of opaque flat fills) to preserve node text/details readability.

### Code size diagram

![fcheck code size diagram](https://raw.githubusercontent.com/vteam-com/fCheck/main/fcheck_loc.svg)

`fcheck_loc.svg` uses a unified treemap hierarchy:
`Folders > Files > Classes > Functions`.

Warning highlighting in `fcheck_loc.svg`:

- Artifacts with analyzer findings are tinted on a red transparency spectrum
  (low warnings => light pink, high warnings => stronger red).
- Dead artifacts are treated as maximum severity tint.
- SVG tooltips include warning counts and sampled issue details for each
  affected file/class/function tile.

## Exclusions

```bash
# Add custom excludes
fcheck --exclude "**/generated/**" --exclude "**/*.g.dart"

# Inspect excluded items
fcheck --excluded
fcheck --excluded --json

# Inspect ignore/suppression inventory (.fcheck + Dart directives)
fcheck --ignores
fcheck --ignores --json

# Inspect literals inventory only
fcheck --literals
fcheck --literals --json
```

`--ignores` groups results by suppression type (`exclude`, analyzer skips, and Dart comment directive type) so cleanup work can be prioritized.
`--literals` full list text output od all the literals in your project.

By default, two kinds of folders are excluded from analysis:

- Hidden folders (any name starting with `.`, such as `.git` and `.dart_tool`) and `build` folders are not walked at all: they are reported as excluded, but their contents are not listed or counted.
- `example`, `test`, `integration_test`, `tool` and the platform folders (`android`, `ios`, `macos`, `windows`, `linux`, `web`) are walked, so their files are listed as excluded (and test files are counted as tests), but not analyzed.

Generated Dart files ending with `*.g.dart` are analyzed for dependency/usage flow, but non-actionable checks are suppressed (for example code size, one-class-per-file, dead-code declarations, hardcoded strings, magic numbers, sorting, duplicate code, and documentation).

## CI Example (GitHub Actions)

```yaml
name: CI
on:
  pull_request:
  push:
    branches: [main]

jobs:
  quality:
    name: Build, test, and self-check (100%)
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
      - run: flutter pub get
      - run: ./tool/generate_version.sh
      - run: dart format --output=none --set-exit-if-changed .
      - run: dart analyze lib test
      - run: dart test --reporter=compact
      - run: dart run ./bin/fcheck.dart --strict --exclude "**/example" .
      - uses: actions/upload-artifact@v4
        with:
          name: fcheck-report
          path: fcheck-report.json
```

This repository already includes this workflow at `.github/workflows/ci.yml`.
The CI gate fails unless fcheck's self-analysis score is exactly `100%`.

## License

MIT
