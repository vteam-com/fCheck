import 'package:fcheck/src/analyzers/dead_code/dead_code_issue.dart';
import 'package:fcheck/src/analyzers/dead_code/dead_code_symbol.dart';

/// Per-file data collected for dead code analysis.
class DeadCodeFileData {
  /// The file path for this data.
  final String filePath;

  /// Whether this file contains a main() function.
  final bool hasMain;

  /// Dependencies (imports/exports/parts) resolved to file paths.
  final List<String> dependencies;

  /// Files re-exported through `export`, resolved to file paths.
  final List<String> exports;

  /// Files included through `part`, resolved to file paths.
  final List<String> parts;

  /// Top-level class declarations in the file.
  final List<DeadCodeSymbol> classes;

  /// Top-level function declarations in the file.
  final List<DeadCodeSymbol> functions;

  /// Method declarations in classes/mixins/enums/extensions.
  final List<DeadCodeSymbol> methods;

  /// All identifiers used in the file (excluding declarations).
  final Set<String> usedIdentifiers;

  /// Identifiers used only inside a function/method of the same name whose
  /// self-references do not count. They count as used only in public API
  /// files, whose declarations are assumed used.
  final Set<String> selfReferencedIdentifiers;

  /// Self-references inside instance methods of classes without supertypes,
  /// by class name. They count as usages when another type extends, mixes in
  /// or implements that class, or in public API files.
  final Map<String, Set<String>> classSelfReferences;

  /// Type names used in `extends`, `with`, `implements` and `on` clauses,
  /// and as the superclass of a class alias.
  final Set<String> supertypeNames;

  /// Type aliases declared in the file, as alias name to target type names.
  final Map<String, Set<String>> typeAliases;

  /// Unused local variable issues found in the file.
  final List<DeadCodeIssue> unusedVariableIssues;

  /// Creates a per-file data snapshot for dead code analysis.
  const DeadCodeFileData({
    required this.filePath,
    required this.hasMain,
    required this.dependencies,
    required this.exports,
    required this.parts,
    required this.classes,
    required this.functions,
    required this.methods,
    required this.usedIdentifiers,
    required this.selfReferencedIdentifiers,
    required this.classSelfReferences,
    required this.supertypeNames,
    required this.typeAliases,
    required this.unusedVariableIssues,
  });
}
