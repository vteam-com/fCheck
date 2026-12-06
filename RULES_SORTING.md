# Rule: Sorting

## Overview

This rule checks ordering of members inside Flutter widget classes and can optionally auto-fix the ordering. In fix mode, it also sorts import directives and the dependencies of `pubspec.yaml`.

Shared analysis/exclusion conventions are defined in `RULES.md`.

## Scope

- Only classes that extend `StatelessWidget`, `StatefulWidget`, `State`, or `State<...>`.
- Only Dart files discovered by `FileUtils.listDartFiles`, so hidden folders and default excluded directories are skipped.

## Ordering Rules

- Non-method members (constructors, fields, etc.) first, preserving their original order.
- Fields are grouped with their getters/setters and sorted alphabetically by field name.
- Lifecycle methods in this fixed order: `initState`, `dispose`, `didChangeDependencies`, `didUpdateWidget`, `build`.
- Public methods alphabetically.
- Private methods alphabetically.
- Member spacing is compacted to single-line separation (no extra blank lines between sorted members).
- In `--fix` mode, import directives are sorted by domain and ascending order:
  - `dart:*`
  - all `package:*` imports (including `flutter` and current package), alphabetical
  - other absolute URIs (for example `http:`)
  - relative imports
- In `--fix` mode, relative imports that resolve under `lib/` are rewritten to
  `package:<this-package>/...` before sorting.
- A single blank line is inserted between distinct import groups.
- In `--fix` mode, when the project's analysis options turn on the Dart
  `sort_pub_dependencies` lint (`dart fix` has no fix for it), the
  `dependencies`, `dev_dependencies` and `dependency_overrides` sections of
  its `pubspec.yaml` are sorted by package name; a project not linting it
  keeps its order:
  - the lint counts as on when the nearest `analysis_options.yaml` (in the
    project folder or, as in a monorepo, the first parent folder holding
    one) or a file it `include`s lists it under `linter: rules:` or sets it
    to true, the including file overriding its includes and a file included
    from two branches applying each time; `package:` includes resolve
    through the nearest `.dart_tool/package_config.json`
    (`AnalysisOptionsLints`); an options file that can't be read counts as
    not linting it;
  - each entry moves with the comment lines right above it and the lines
    nested under it (`sdk: flutter`, `path: ...`), comments indented under
    it included;
  - quoted names (`"name":`) sort without their quotes;
  - CRLF line breaks are kept, even when the file's last line, which has
    none, moves;
  - in a reordered section, blank lines right under the section key stay,
    blank lines before the last entry (which close the section, as after
    moving an entry below them) move to the end of the section, and blank
    lines between other entries are dropped;
  - sections in flow style (`dependencies: {}`) are left alone;
  - the file is written only when it still parses to the same values;
  - the CLI reports the rewrite (`ProjectMetrics.pubspecDependenciesSorted`).

## How It Works

- `SourceSortDelegate` runs inside `AnalyzerRunner`, picks the target classes from the unit's top-level class declarations, then `MemberSorter` builds a sorted class body.
- It compares the sorted body to the original body with whitespace normalization.
- If different and `fix` is false, it emits `SourceSortIssue`.
- If `fix` is true (CLI `--fix`), it rewrites unsorted class bodies and reorders import directives.
- If `fix` is true, `AnalyzeFolder.analyze` also runs `PubspecDependencySorter.sortProject`, which sorts the project's `pubspec.yaml` only when its analysis options lint it. Tools can call `PubspecDependencySorter.sort` (text in, text out) or `sortFile` themselves; it is exported from `package:fcheck/fcheck.dart`.
- Pubspec dependency order is fixed only, never reported: `dart analyze` reports it when the `sort_pub_dependencies` lint is enabled.

## Ignores and Exclusions

- There is no per-file ignore directive for sorting.
- Generated Dart files ending with `*.g.dart` are skipped.
- CLI/project excludes and default directory excludes follow `RULES.md`.

## Output

- `SourceSortIssue` contains `filePath`, `className`, `lineNumber`, `description`.

## Related Files

- `lib/src/analyzers/sorted/sort_members.dart`
- `lib/src/analyzers/sorted/sort_issue.dart`
- `lib/src/analyzers/sorted/pubspec_dependency_sorter.dart`
- `lib/src/analyzers/shared/analysis_options_lints.dart`
- `lib/src/analyzer_runner/analyzer_delegates.dart`

## Notes

- Sorting rewrites the class body and normalizes spacing between groups.
- Non-widget classes are ignored.
