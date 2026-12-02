# Rule: Magic Numbers

## Overview

Detects numeric literals that should likely be expressed as named constants.

Shared analysis/exclusion conventions are defined in `RULES.md`.

## What It Flags

- Integer and double literals other than 0, 1, or -1.
- Any literal not covered by the skip rules below.

## Skips

- Literals inside annotations.
- Literals inside declarations annotated `@Preview` (Flutter widget previews, including prefixed forms such as `@ui.Preview`): their arguments are sample data only the IDE shows.
- Literals in const declarations or static const fields, regardless of name length.
- Literals in final int/double/num declarations, regardless of name length.
- Literals inside const collection literals (`const []`, `const {}`, `const {k: v}`).
- Nodes with `// ignore: fcheck_magic_numbers` on the same line or an ancestor line.
- Files in `lib/l10n/` and generated files ending in `.g.dart`.
- Files with a top-of-file `// ignore: fcheck_magic_numbers` directive.

## How It Works

- `MagicNumberDelegate` uses the pre-parsed AST and runs `MagicNumberVisitor`.
- `MagicNumberVisitor` inspects `IntegerLiteral` and `DoubleLiteral` AST nodes and emits `MagicNumberIssue`.

## Output

- `MagicNumberIssue` contains `filePath`, `lineNumber`, `value`.

## Related Files

- `lib/src/analyzers/magic_numbers/magic_number_visitor.dart`
- `lib/src/analyzers/magic_numbers/magic_number_issue.dart`
- `lib/src/models/ignore_config.dart`
- `lib/src/analyzer_runner/analyzer_delegates.dart`

## Notes

Variable name length does not affect declaration exemptions.
Names of any length are accepted for these declarations.
