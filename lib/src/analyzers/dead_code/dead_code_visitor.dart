// ignore_for_file: deprecated_member_use

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:fcheck/src/analyzers/dead_code/dead_code_issue.dart';
import 'package:fcheck/src/analyzers/dead_code/dead_code_symbol.dart';
import 'package:fcheck/src/analyzers/shared/annotation_ast_utils.dart';
import 'package:fcheck/src/analyzers/shared/dependency_uri_utils.dart';
import 'package:fcheck/src/models/ignore_config.dart';

/// Members the SDK may call implicitly (`Object` members, `obj()`,
/// `jsonEncode`, `for-in`, `List.sort`): a reference to their own name inside
/// them always counts as a usage.
const Set<String> _implicitlyInvokedMemberNames = <String>{
  'toString',
  'hashCode',
  '==',
  'noSuchMethod',
  'call',
  'toJson',
  'iterator',
  'moveNext',
  'current',
  'compareTo',
  'runtimeType',
};

/// Collects dead code inputs and unused variable issues for a single file.
class DeadCodeVisitor extends GeneralizingAstVisitor<void> {
  /// Creates a visitor for collecting dead code data in a single file.
  DeadCodeVisitor({
    required this.filePath,
    required this.rootPath,
    required this.packageName,
    required this.lineNumberForOffset,
    required this.ignoredLineNumbers,
  });

  /// Absolute path of the file being analyzed.
  final String filePath;

  /// Root directory used to resolve relative imports.
  final String rootPath;

  /// Package name used to resolve package: imports.
  final String packageName;

  /// Maps AST offsets to 1-based line numbers.
  final int Function(int offset) lineNumberForOffset;

  /// Cached line numbers containing `// ignore: fcheck_dead_code`.
  final Set<int> ignoredLineNumbers;

  /// Resolved Dart file dependencies for this file.
  final List<String> dependencies = <String>[];

  /// Resolved Dart files re-exported by this file through `export`.
  final List<String> exports = <String>[];

  /// Resolved Dart files included by this file through `part`.
  final List<String> parts = <String>[];

  /// Top-level class declarations found in the file.
  final List<DeadCodeSymbol> classes = <DeadCodeSymbol>[];

  /// Top-level function declarations found in the file.
  final List<DeadCodeSymbol> functions = <DeadCodeSymbol>[];

  /// Method declarations found in classes/mixins/enums/extensions.
  final List<DeadCodeSymbol> methods = <DeadCodeSymbol>[];

  /// Unused local variable issues found in the file.
  final List<DeadCodeIssue> unusedVariableIssues = <DeadCodeIssue>[];

  /// Identifiers used in the file (excluding declarations).
  final Set<String> usedIdentifiers = <String>{};

  /// Identifiers used only inside a function/method of the same name that a
  /// framework cannot call implicitly (recursion, or a same-named wrapper
  /// such as `foo() => utils.foo()`). They do not make that name used.
  final Set<String> selfReferencedIdentifiers = <String>{};

  /// Self-references inside instance methods of classes without supertypes,
  /// by class name. They count as usages when another type extends, mixes in
  /// or implements that class: a subclass may expose its methods to a
  /// framework.
  final Map<String, Set<String>> classSelfReferences = <String, Set<String>>{};

  /// Type names this file uses in `extends`, `with`, `implements` and `on`
  /// clauses, and as the superclass of a class alias.
  final Set<String> supertypeNames = <String>{};

  /// Type aliases (`typedef Alias = Target;`) declared in this file, as alias
  /// name to target type names.
  final Map<String, Set<String>> typeAliases = <String, Set<String>>{};

  /// Whether the file defines a `main()` entry point.
  bool hasMain = false;

  final List<_VariableScope> _scopes = <_VariableScope>[];

  /// Enclosing functions/methods whose self-references do not count as
  /// usages.
  final List<_SelfReferenceScope> _selfReferenceScopes =
      <_SelfReferenceScope>[];

  @override
  void visitImportDirective(ImportDirective node) {
    _addDirectiveDependencies(node.uri.stringValue, node.configurations);
    super.visitImportDirective(node);
  }

  @override
  void visitExportDirective(ExportDirective node) {
    final int firstExport = exports.length;
    _addDirectiveDependencies(
      node.uri.stringValue,
      node.configurations,
      into: exports,
    );
    dependencies.addAll(exports.skip(firstExport));
    super.visitExportDirective(node);
  }

  @override
  void visitPartDirective(PartDirective node) {
    final int firstPart = parts.length;
    _addDirectiveDependencies(node.uri.stringValue, const [], into: parts);
    dependencies.addAll(parts.skip(firstPart));
    super.visitPartDirective(node);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    final functionName = node.name.lexeme;
    final bool isTopLevel = node.parent is CompilationUnit;
    if (isTopLevel && functionName == 'main') {
      hasMain = true;
    }

    final bool isReportable =
        isTopLevel &&
        !_isNodeIgnored(node) &&
        !_isExternallyInvoked(node.metadata);
    if (isReportable) {
      functions.add(
        DeadCodeSymbol(
          name: functionName,
          lineNumber: lineNumberForOffset(node.offset),
        ),
      );
    }

    final treatParametersAsUsed =
        node.functionExpression.body is EmptyFunctionBody;
    _pushScope(functionName, treatParametersAsUsed: treatParametersAsUsed);
    _visitWithSelfReferenceScope(
      isReportable &&
              functionName != 'main' &&
              !hasUnknownAnnotation(node.metadata)
          ? _SelfReferenceScope(functionName)
          : null,
      () => super.visitFunctionDeclaration(node),
    );
    _popScope();
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final String methodName = node.name.lexeme;
    final bool isReportable =
        !_isNodeIgnored(node) &&
        !_hasOverrideAnnotation(node.metadata) &&
        !_isExternallyInvoked(node.metadata) &&
        !_isInEntryPointType(node) &&
        !_isAbstractMethod(node);
    if (isReportable) {
      methods.add(
        DeadCodeSymbol(
          name: methodName,
          lineNumber: lineNumberForOffset(node.offset),
          owner: _resolveMethodOwner(node),
        ),
      );
    }

    final treatParametersAsUsed =
        _hasOverrideAnnotation(node.metadata) || node.body is EmptyFunctionBody;
    _pushScope(methodName, treatParametersAsUsed: treatParametersAsUsed);
    // A method a framework may call without naming it (an override without
    // `@override`, an implicitly invoked member, an unknown annotation on it
    // or its type) keeps its self-references.
    final AstNode? owner = _enclosingType(node);
    final bool ignoresSelfReferences =
        isReportable &&
        !_implicitlyInvokedMemberNames.contains(methodName) &&
        !hasUnknownAnnotation(node.metadata) &&
        !(owner is AnnotatedNode && hasUnknownAnnotation(owner.metadata)) &&
        (node.isStatic || !_mayOverride(node));
    _visitWithSelfReferenceScope(
      ignoresSelfReferences
          ? _SelfReferenceScope(
              methodName,
              ownerClass: !node.isStatic && owner is ClassDeclaration
                  ? owner.namePart.typeName.lexeme
                  : null,
            )
          : null,
      () => super.visitMethodDeclaration(node),
    );
    _popScope();
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    final treatParametersAsUsed = node.body is EmptyFunctionBody;
    _pushScope(
      node.name?.lexeme ?? 'constructor',
      treatParametersAsUsed: treatParametersAsUsed,
    );
    super.visitConstructorDeclaration(node);
    _popScope();
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    _pushScope('anonymous');
    super.visitFunctionExpression(node);
    _popScope();
  }

  @override
  void visitBlock(Block node) {
    _pushScope(_currentOwnerName());
    super.visitBlock(node);
    _popScope();
  }

  @override
  void visitForStatement(ForStatement node) {
    _pushScope(_currentOwnerName());
    super.visitForStatement(node);
    _popScope();
  }

  @override
  void visitCatchClause(CatchClause node) {
    _pushScope('catch');
    final exception = node.exceptionParameter;
    if (exception != null) {
      _declareVariable(exception.name.lexeme, exception, isParameter: true);
    }
    final stackTrace = node.stackTraceParameter;
    if (stackTrace != null) {
      _declareVariable(stackTrace.name.lexeme, stackTrace, isParameter: true);
    }
    super.visitCatchClause(node);
    _popScope();
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    if (!_isNodeIgnored(node) && !_isExternallyInvoked(node.metadata)) {
      classes.add(
        DeadCodeSymbol(
          name: node.namePart.typeName.lexeme,
          lineNumber: lineNumberForOffset(node.offset),
        ),
      );
    }
    super.visitClassDeclaration(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    if (_isLocalVariable(node) && !_isNodeIgnored(node)) {
      _declareVariable(node.name.lexeme, node);
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitDeclaredIdentifier(DeclaredIdentifier node) {
    if (!_isNodeIgnored(node)) {
      _declareVariable(node.name.lexeme, node);
    }
    super.visitDeclaredIdentifier(node);
  }

  @override
  void visitRegularFormalParameter(RegularFormalParameter node) {
    final identifier = node.name;
    // Names in function types, like `bool Function(String name)`, only
    // document the type and declare no variable.
    final owner = node.parent?.parent;
    final isTypeOnly =
        owner is GenericFunctionType ||
        owner is FunctionTypedFormalParameterSuffix;
    if (identifier != null && !isTypeOnly && !_isNodeIgnored(node)) {
      _declareVariable(identifier.lexeme, node, isParameter: true);
    }
    super.visitRegularFormalParameter(node);
  }

  @override
  void visitFieldFormalParameter(FieldFormalParameter node) {
    if (!_isNodeIgnored(node)) {
      _declareVariable(
        node.name.lexeme,
        node,
        isParameter: true,
        markUsed: true,
      );
    }
    super.visitFieldFormalParameter(node);
  }

  @override
  void visitSuperFormalParameter(SuperFormalParameter node) {
    if (!_isNodeIgnored(node)) {
      _declareVariable(
        node.name.lexeme,
        node,
        isParameter: true,
        markUsed: true,
      );
    }
    super.visitSuperFormalParameter(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (!node.inDeclarationContext()) {
      _recordIdentifierUsage(node.name);
      if (_isVariableUsage(node)) {
        _markUsed(node.name);
      }
    }
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitNamedType(NamedType node) {
    _recordIdentifierUsage(node.name.lexeme);
    super.visitNamedType(node);
  }

  @override
  void visitPatternField(PatternField node) {
    // `Pt(x: final a)` and `Pt(:final x)` read the getter `x`; a record
    // pattern field reads no getter.
    final String? fieldName = node.effectiveName;
    if (fieldName != null && node.parent is ObjectPattern) {
      _recordIdentifierUsage(fieldName);
    }
    super.visitPatternField(node);
  }

  @override
  void visitSymbolLiteral(SymbolLiteral node) {
    for (final component in node.components) {
      _recordIdentifierUsage(component.lexeme);
    }
    super.visitSymbolLiteral(node);
  }

  @override
  void visitBinaryExpression(BinaryExpression node) {
    _recordOperatorUsage(node.operator.lexeme);
    super.visitBinaryExpression(node);
  }

  @override
  void visitPrefixExpression(PrefixExpression node) {
    _recordOperatorUsage(node.operator.lexeme);
    super.visitPrefixExpression(node);
  }

  @override
  void visitPostfixExpression(PostfixExpression node) {
    _recordOperatorUsage(node.operator.lexeme);
    super.visitPostfixExpression(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _recordCompoundAssignmentUsage(node.operator.lexeme);
    if (node.leftHandSide is IndexExpression) {
      _recordIdentifierUsage('[]=');
    }
    super.visitAssignmentExpression(node);
  }

  @override
  void visitIndexExpression(IndexExpression node) {
    _recordIdentifierUsage('[]');
    super.visitIndexExpression(node);
  }

  /// Runs [visit] with [scope], when not null, as a function/method whose
  /// self-references do not count as usages.
  void _visitWithSelfReferenceScope(
    _SelfReferenceScope? scope,
    void Function() visit,
  ) {
    if (scope == null) {
      visit();
      return;
    }
    _selfReferenceScopes.add(scope);
    visit();
    _selfReferenceScopes.removeLast();
  }

  /// Records a usage of [name], or a self-reference when made inside a
  /// function/method of that name whose self-references do not count.
  void _recordIdentifierUsage(String name) {
    for (final scope in _selfReferenceScopes) {
      if (scope.name != name) {
        continue;
      }
      final String? ownerClass = scope.ownerClass;
      if (ownerClass == null) {
        selfReferencedIdentifiers.add(name);
      } else {
        classSelfReferences.putIfAbsent(ownerClass, () => <String>{}).add(name);
      }
      return;
    }
    usedIdentifiers.add(name);
  }

  @override
  void visitExtendsClause(ExtendsClause node) {
    supertypeNames.add(node.superclass.name.lexeme);
    super.visitExtendsClause(node);
  }

  @override
  void visitWithClause(WithClause node) {
    supertypeNames.addAll(node.mixinTypes.map((type) => type.name.lexeme));
    super.visitWithClause(node);
  }

  @override
  void visitImplementsClause(ImplementsClause node) {
    supertypeNames.addAll(node.interfaces.map((type) => type.name.lexeme));
    super.visitImplementsClause(node);
  }

  @override
  void visitClassTypeAlias(ClassTypeAlias node) {
    // `class Alias = Base with M;` extends `Base` without an `extends` clause.
    supertypeNames.add(node.superclass.name.lexeme);
    super.visitClassTypeAlias(node);
  }

  @override
  void visitGenericTypeAlias(GenericTypeAlias node) {
    // `typedef Alias = Base;` lets `class Sub extends Alias` extend `Base`.
    final TypeAnnotation aliasedType = node.type;
    if (aliasedType is NamedType) {
      typeAliases
          .putIfAbsent(node.name.lexeme, () => <String>{})
          .add(aliasedType.name.lexeme);
    }
    super.visitGenericTypeAlias(node);
  }

  @override
  void visitMixinOnClause(MixinOnClause node) {
    supertypeNames.addAll(
      node.superclassConstraints.map((type) => type.name.lexeme),
    );
    super.visitMixinOnClause(node);
  }

  /// Pushes a variable scope for function/class-local dead-code tracking.
  void _pushScope(String? ownerName, {bool treatParametersAsUsed = false}) {
    _scopes.add(
      _VariableScope(
        ownerName: ownerName,
        treatParametersAsUsed: treatParametersAsUsed,
      ),
    );
  }

  /// Internal helper used by fcheck analysis and reporting.
  String? _currentOwnerName() {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      final ownerName = _scopes[i].ownerName;
      if (ownerName != null && ownerName.isNotEmpty) {
        return ownerName;
      }
    }
    return null;
  }

  /// Internal helper used by fcheck analysis and reporting.
  void _popScope() {
    if (_scopes.isEmpty) {
      return;
    }
    final scope = _scopes.removeLast();
    for (final entry in scope.declared.entries) {
      if (!scope.used.contains(entry.key)) {
        final info = entry.value;
        unusedVariableIssues.add(
          DeadCodeIssue(
            type: DeadCodeIssueType.unusedVariable,
            filePath: filePath,
            lineNumber: info.lineNumber,
            name: info.name,
            owner: info.ownerName,
          ),
        );
      }
    }
  }

  /// Registers a newly declared local variable or parameter in current scope.
  void _declareVariable(
    String name,
    AstNode node, {
    bool isParameter = false,
    bool markUsed = false,
  }) {
    if (_scopes.isEmpty) {
      return;
    }
    if (_shouldIgnoreVariableName(name)) {
      return;
    }
    final scope = _scopes.last;
    if (scope.declared.containsKey(name)) {
      return;
    }
    scope.declared[name] = _VariableInfo(
      name: name,
      lineNumber: lineNumberForOffset(node.offset),
      ownerName: scope.ownerName,
      isParameter: isParameter,
    );
    if (markUsed || (isParameter && scope.treatParametersAsUsed)) {
      scope.used.add(name);
    }
  }

  /// Internal helper used by fcheck analysis and reporting.
  void _markUsed(String name) {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      final scope = _scopes[i];
      if (scope.declared.containsKey(name)) {
        scope.used.add(name);
        return;
      }
    }
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isLocalVariable(VariableDeclaration node) {
    AstNode? current = node.parent;
    while (current != null) {
      if (current is FieldDeclaration ||
          current is TopLevelVariableDeclaration) {
        return false;
      }
      if (current is FunctionBody || current is CompilationUnit) {
        return true;
      }
      current = current.parent;
    }
    return true;
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isVariableUsage(SimpleIdentifier node) {
    final parent = node.parent;
    if (parent is Label) {
      return false;
    }
    if (parent is PrefixedIdentifier && parent.identifier == node) {
      return false;
    }
    if (parent is PropertyAccess && parent.propertyName == node) {
      return false;
    }
    if (parent is MethodInvocation && parent.methodName == node) {
      if (parent.target != null) {
        return false;
      }
    }
    return true;
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _shouldIgnoreVariableName(String name) {
    if (name.isEmpty) {
      return true;
    }
    if (name == '_') {
      return true;
    }
    return false;
  }

  /// Returns whether the node or an ancestor is covered by a dead-code ignore.
  bool _isNodeIgnored(AstNode node) => IgnoreConfig.isNodeIgnoredWithLines(
    node,
    ignoredLineNumbers: ignoredLineNumbers,
    lineNumberForOffset: lineNumberForOffset,
  );

  /// Internal helper used by fcheck analysis and reporting.
  bool _hasOverrideAnnotation(List<Annotation> metadata) {
    return hasAnnotationNamed(metadata, 'override');
  }

  /// Returns whether [metadata] marks a declaration something outside the
  /// code invokes: `@Preview` (the IDE) or `@pragma('vm:entry-point')`
  /// (native code, background isolates).
  bool _isExternallyInvoked(List<Annotation> metadata) {
    return hasAnnotationNamed(metadata, previewAnnotationName) ||
        hasEntryPointPragma(metadata);
  }

  /// Returns whether method [node] belongs to a type annotated
  /// `@pragma('vm:entry-point')`, whose members native code calls.
  bool _isInEntryPointType(MethodDeclaration node) {
    final AstNode? owner = _enclosingType(node);
    return owner is AnnotatedNode && hasEntryPointPragma(owner.metadata);
  }

  /// Returns whether method [node] may override an inherited method a
  /// framework calls: it is declared in a mixin, a mixin class, or a type
  /// with a supertype clause (`extends`, `with`, `implements`).
  bool _mayOverride(MethodDeclaration node) {
    final AstNode? owner = _enclosingType(node);
    return switch (owner) {
      ClassDeclaration() =>
        owner.mixinKeyword != null ||
            owner.extendsClause != null ||
            owner.withClause != null ||
            owner.implementsClause != null,
      MixinDeclaration() => true,
      EnumDeclaration() =>
        owner.withClause != null || owner.implementsClause != null,
      ExtensionTypeDeclaration() => owner.implementsClause != null,
      _ => false,
    };
  }

  /// Returns the class, mixin, enum, extension or extension type declaring
  /// [node].
  AstNode? _enclosingType(MethodDeclaration node) {
    return node.thisOrAncestorMatching(
      (AstNode ancestor) =>
          ancestor is ClassDeclaration ||
          ancestor is MixinDeclaration ||
          ancestor is EnumDeclaration ||
          ancestor is ExtensionDeclaration ||
          ancestor is ExtensionTypeDeclaration,
    );
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isAbstractMethod(MethodDeclaration node) {
    return node.body is EmptyFunctionBody;
  }

  /// Internal helper used by fcheck analysis and reporting.
  String? _resolveMethodOwner(MethodDeclaration node) {
    AstNode? current = node.parent;
    while (current != null) {
      if (current is ClassDeclaration) {
        return current.namePart.typeName.lexeme;
      }
      if (current is EnumDeclaration) {
        return current.namePart.typeName.lexeme;
      }
      if (current is MixinDeclaration) {
        return current.name.lexeme;
      }
      if (current is ExtensionTypeDeclaration) {
        return current.namePart.typeName.lexeme;
      }
      if (current is ExtensionDeclaration) {
        return current.name?.lexeme ?? 'extension';
      }
      current = current.parent;
    }
    return null;
  }

  /// Records usage of an operator method name from expression syntax.
  void _recordOperatorUsage(String operatorLexeme) {
    switch (operatorLexeme) {
      case '++':
        _recordIdentifierUsage('+');
        return;
      case '--':
        _recordIdentifierUsage('-');
        return;
      case '+':
      case '-':
      case '*':
      case '/':
      case '~/':
      case '%':
      case '>':
      case '>=':
      case '<':
      case '<=':
      case '==':
      case '&':
      case '|':
      case '^':
      case '<<':
      case '>>':
      case '>>>':
      case '~':
      case '[]':
      case '[]=':
        _recordIdentifierUsage(operatorLexeme);
        return;
      default:
        return;
    }
  }

  /// Maps compound assignment syntax to operator method names: `+=` records
  /// `+`, while `=` and `??=` map to no operator method.
  void _recordCompoundAssignmentUsage(String assignmentOperator) {
    _recordOperatorUsage(
      assignmentOperator.substring(0, assignmentOperator.length - 1),
    );
  }

  /// Adds dependencies declared through import/export/part directives to
  /// [into], which defaults to [dependencies].
  void _addDirectiveDependencies(
    String? uri,
    List<Configuration> configurations, {
    List<String>? into,
  }) {
    addDirectiveDartDependencies(
      uri: uri,
      configurations: configurations,
      packageName: packageName,
      filePath: filePath,
      rootPath: rootPath,
      dependencies: into ?? dependencies,
    );
  }
}

class _VariableScope {
  _VariableScope({
    required this.ownerName,
    required this.treatParametersAsUsed,
  });

  final String? ownerName;
  final bool treatParametersAsUsed;
  final Map<String, _VariableInfo> declared = <String, _VariableInfo>{};
  final Set<String> used = <String>{};
}

class _VariableInfo {
  _VariableInfo({
    required this.name,
    required this.lineNumber,
    required this.ownerName,
    required this.isParameter,
  });

  final String name;
  final int lineNumber;
  final String? ownerName;
  final bool isParameter;
}

/// A function/method whose self-references do not count as usages.
class _SelfReferenceScope {
  _SelfReferenceScope(this.name, {this.ownerClass});

  /// Function/method name.
  final String name;

  /// For an instance method of a class, the class name.
  final String? ownerClass;
}
