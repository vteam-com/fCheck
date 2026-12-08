# Rule: Dead Code

## Overview

Detects unused or unreachable Dart code by combining a dependency graph with
symbol usage tracking.

Shared analysis/exclusion conventions are defined in `RULES.md`.

## What It Flags

- **Dead files**: files not reachable from any entry point.
- **Dead classes**: top-level classes never referenced.
- **Dead functions**: top-level functions never referenced.
- **Dead methods**: class/mixin/enum/extension methods never referenced.
- **Unused variables**: local variables or parameters never referenced.

## Skips

- Files with a top-of-file `// ignore: fcheck_dead_code` directive do not emit
  dead-code declarations/issues, but still contribute dependencies and symbol
  usages to project-wide reachability/usage analysis.
- Generated Dart files ending with `*.g.dart` follow the same behavior as file-level dead-code ignore:
  declarations/issues are suppressed, while dependencies/usages are still collected.
- Nodes with `// ignore: fcheck_dead_code` on the same line as the node or an
  ancestor declaration line.
- Declarations annotated with `@Preview` (including prefixed forms such as
  `@ui.Preview`) or `@pragma('vm:entry-point')` (plain or prefixed, or with a
  constant argument, which may be that pragma; called by native code or a
  background isolate) are treated as externally used and are
  not reported as dead. The methods of a class annotated
  `@pragma('vm:entry-point')` are not reported either. This covers the
  declarations only: a file nothing imports is still reported as a dead file.
- Files with parse errors or missing compilation units.
- Files excluded by the default directory exclusions or custom `--exclude` patterns.

## How It Works

- `DeadCodeDelegate` runs `DeadCodeVisitor` per file to collect:
  - dependencies (imports/exports/parts resolved to paths), and the exported
    and part files separately
  - top-level classes and functions
  - methods in classes/mixins/enums/extensions/extension types (except
    `@override`, `@Preview`, `@pragma('vm:entry-point')`, and abstract
    signatures)
  - identifiers used in the file, including type names, getter/setter
    property names, getters read through object pattern fields
    (`Pt(x: final a)`, `Pt(:final x)`; record pattern fields read no getter),
    symbol literals (`#name`), and operator tokens inferred from
    expressions
  - self-references: an identifier or operator used inside a reportable
    function/method of the same name (recursion, or a same-named wrapper such
    as `int foo() => utils.foo();`) does not make that name used. This only
    applies where a framework cannot call the method without naming it:
    top-level functions other than `main`, static methods, extension methods,
    and instance methods of classes, enums and extension types without
    `extends`/`with`/`implements` (not mixins or mixin classes). Members the
    SDK may call implicitly (`toString`, `hashCode`, `==`, `noSuchMethod`,
    `call`, `toJson`, `iterator`, `moveNext`, `current`, `compareTo`,
    `runtimeType`) keep their self-references, as do declarations, and
    methods of a class, mixin, enum, extension or extension type, where the
    declaration or its type has an annotation other than a known
    SDK/`package:meta` one (it may mark code called from outside Dart, such
    as `@JSExport()`, or alias the entry-point pragma, such as
    `@vmEntryPoint`), and so do the instance methods of a class that another type in reachable code extends (also through a class alias such
    as `class A = Base with M;`, or a `typedef` that a type extends), mixes
    in, implements, or constrains a mixin with `on`, matched by name (a
    subclass may expose them
    to a framework). Self-references inside ignored/generated files and
    public API files (see Public API Handling) count as usages. Only direct
    self-references are detected: mutual recursion, code only called from
    dead code, and classes only naming themselves are not.
  - unused local variables/parameters (per-scope)
- `DeadCodeAnalyzer` builds a dependency graph, resolves entry points, and
  determines reachability and unused symbols.

## Reporting Contract

- Dead code must be reported unless an explicit dead-code ignore directive applies:
  - file-level: top-of-file `// ignore: fcheck_dead_code`
  - node-level: `// ignore: fcheck_dead_code` on the declaration line (or ignored ancestor declaration line)

## Entry Points

- If any file defines `main()`, those files are entry points.
- If no `main()` exists:
  - For **Dart** projects, `lib/<package>.dart` and top-level files in `lib/`
    are treated as entry points.
  - For **Flutter** projects, no implicit entry points are assumed.

## Public API Handling

- For package-style analysis with no `main()`, public API in `lib/` is treated
  as used to avoid false positives on externally consumed package members.
- Public API handling applies to top-level classes/functions and class members
  (methods/getters/setters/operators).
- Internal implementation files under `lib/src/**` are excluded from this
  public-API assumption (their unused declarations are reported, even when a
  public file re-exports them), except `part` files of public `lib/`
  libraries, which are public API like their library.
- Private (`_`) declarations are never public API: in public `lib/` files
  and their parts they are still reported when unused, since they can only
  be used inside their library, and their self-references never count as
  usages. Public-named members of a private class stay public API, since a
  public subclass may expose them. A public file that no entry point reaches
  keeps all its declarations, since its usages are not recorded, and so does
  a part named like generated code, with a second extension
  (`user.freezed.dart`). Self-references inside public `lib/` files and
  the files they `export` or include as a `part` (transitively) still count
  as usages, so a public wrapper does not make the method it delegates to
  look dead. An exported file counts as a whole, whatever its `show`/`hide`
  combinators, so a dead same-named wrapper hidden by them is not reported.

## Output

- `DeadCodeIssue` fields: `type`, `filePath`, `lineNumber`, `name`, `owner`.
- Display labels:
  - `dead file`, `dead class`, `dead function`, `unused variable`

## Related Files

- `lib/src/analyzers/dead_code/dead_code_analyzer.dart`
- `lib/src/analyzers/dead_code/dead_code_visitor.dart`
- `lib/src/analyzers/dead_code/dead_code_file_data.dart`
- `lib/src/analyzers/dead_code/dead_code_issue.dart`
- `lib/src/analyzer_runner/analyzer_delegates.dart`
- `lib/src/models/ignore_config.dart`
