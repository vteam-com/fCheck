import 'dart:io';

import 'package:fcheck/src/analyzer_runner/analysis_file_context.dart';
import 'package:fcheck/src/analyzer_runner/analyzer_delegate_abstract.dart';
import 'package:fcheck/src/analyzers/dead_code/dead_code_file_data.dart';
import 'package:fcheck/src/analyzers/dead_code/dead_code_visitor.dart';
import 'package:fcheck/src/analyzers/shared/generated_file_utils.dart';
import 'package:fcheck/src/models/ignore_config.dart';

/// Delegate adapter for dead code analysis.
class DeadCodeDelegate implements AnalyzerDelegate {
  /// The project root directory (containing pubspec.yaml).
  final Directory projectRoot;

  /// Package name from pubspec.yaml.
  final String packageName;

  /// Creates a new dead code delegate.
  DeadCodeDelegate({required this.projectRoot, required this.packageName});

  /// Collects dead code metadata for a single file.
  ///
  /// Returns [DeadCodeFileData] or null if the file should be skipped.
  @override
  DeadCodeFileData? analyzeFileWithContext(AnalysisFileContext context) {
    if (context.compilationUnit == null) {
      return null;
    }
    final ignoredForDeadCode = context.hasIgnoreForFileDirective(
      IgnoreConfig.ignoreDirectiveForDeadCode,
    );
    final suppressDeclarationsAndIssues =
        ignoredForDeadCode || isGeneratedDartFilePath(context.file.path);

    final visitor = DeadCodeVisitor(
      filePath: context.file.path,
      rootPath: projectRoot.path,
      packageName: packageName,
      lineNumberForOffset: context.getLineNumber,
      ignoredLineNumbers: IgnoreConfig.collectIgnoredLineNumbers(
        context.lines,
        'dead_code',
      ),
    );

    context.compilationUnit!.accept(visitor);

    return DeadCodeFileData(
      filePath: context.file.path,
      hasMain: visitor.hasMain,
      dependencies: visitor.dependencies,
      exports: visitor.exports,
      parts: visitor.parts,
      classes: suppressDeclarationsAndIssues ? const [] : visitor.classes,
      functions: suppressDeclarationsAndIssues ? const [] : visitor.functions,
      methods: suppressDeclarationsAndIssues ? const [] : visitor.methods,
      // Ignored and generated declarations are never reported, so their
      // self-references count as usages.
      usedIdentifiers: suppressDeclarationsAndIssues
          ? <String>{
              ...visitor.usedIdentifiers,
              ...visitor.selfReferencedIdentifiers,
              for (final names in visitor.classSelfReferences.values) ...names,
            }
          : visitor.usedIdentifiers,
      selfReferencedIdentifiers: suppressDeclarationsAndIssues
          ? const <String>{}
          : visitor.selfReferencedIdentifiers,
      classSelfReferences: suppressDeclarationsAndIssues
          ? const <String, Set<String>>{}
          : visitor.classSelfReferences,
      supertypeNames: visitor.supertypeNames,
      typeAliases: visitor.typeAliases,
      unusedVariableIssues: suppressDeclarationsAndIssues
          ? const []
          : visitor.unusedVariableIssues,
    );
  }
}
