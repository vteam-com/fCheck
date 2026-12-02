import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:fcheck/src/analyzers/hardcoded_strings/hardcoded_string_issue.dart';
import 'package:fcheck/src/analyzers/hardcoded_strings/hardcoded_string_role_classifier.dart';
import 'package:fcheck/src/analyzers/hardcoded_strings/hardcoded_string_site.dart';
import 'package:fcheck/src/analyzers/hardcoded_strings/hardcoded_string_utils.dart';
import 'package:fcheck/src/analyzers/shared/annotation_ast_utils.dart';
import 'package:fcheck/src/analyzers/shared/directive_ast_utils.dart';
import 'package:fcheck/src/models/ignore_config.dart';

/// Focus modes for hardcoded string detection.
enum HardcodedStringFocus {
  /// Current behavior: detect general hardcoded strings based on skip rules.
  general,

  /// Flutter mode: focus on widget output strings and ignore print/logger output.
  flutterWidgets,

  /// Dart mode: focus on print output and ignore logger/debug output.
  dartPrint,
}

/// A visitor that traverses the AST to detect hardcoded strings.
///
/// This class extends the analyzer's AST visitor to identify string literals
/// in Dart source code that may represent user-facing content that should be
/// localized. It intelligently filters out strings that are legitimately
/// hardcoded (imports, annotations, const declarations, etc.).
class HardcodedStringVisitor extends GeneralizingAstVisitor<void> {
  static const int _maxShortWidgetStringLength = 2;
  static const int _previousLineOffset = 2;

  /// `State` methods where `context` exists but inherited widgets, such as
  /// localizations, cannot be looked up yet or anymore.
  static const Set<String> _contextlessStateMethods = {'initState', 'dispose'};

  /// Creates a new visitor for the specified file.
  ///
  /// [filePath] should be the path to the file being analyzed.
  /// [content] should be the full text content of the file.
  HardcodedStringVisitor(
    this.filePath,
    this.content, {
    this.focus = HardcodedStringFocus.general,
    this.usesLocalization = false,
  });

  /// The file path being analyzed.
  final String filePath;

  /// The full text content of the file.
  final String content;

  /// The list of hardcoded string issues found during traversal.
  final List<HardcodedStringIssue> foundIssues = <HardcodedStringIssue>[];

  /// Which focus mode is applied for hardcoded string detection.
  final HardcodedStringFocus focus;

  /// Whether the project uses localization.
  final bool usesLocalization;

  /// File lines, split once per file.
  late final List<String> _lines = content.split('\n');

  /// Offset-to-line lookup built once per file.
  late final int Function(int offset) _lineNumberForOffset =
      IgnoreConfig.newlineLineNumberLookup(content);

  /// Lines carrying `// ignore: fcheck_hardcoded_strings`, collected once.
  late final Set<int> _ignoredLineNumbers =
      IgnoreConfig.collectIgnoredLineNumbers(_lines, 'hardcoded_strings');

  /// Judges string roles in this file, indexed on first use.
  HardcodedStringRoleClassifier? _roles;

  /// Visits a simple string literal node in the AST.
  ///
  /// This method is called for each simple string literal encountered during
  /// AST traversal. It analyzes the string to determine if it represents a
  /// potentially hardcoded user-facing string that should be localized.
  /// Various heuristics are used to filter out legitimate hardcoded strings
  /// such as imports, annotations, const declarations, etc.
  ///
  /// [node] The simple string literal node being visited.
  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    _analyzeStringLiteral(node, node.value);
  }

  /// Visits an interpolated string literal node in the AST.
  @override
  void visitStringInterpolation(StringInterpolation node) {
    _analyzeStringLiteral(node, _extractLiteralTextWithoutInterpolations(node));
  }

  /// Applies hardcoded-string rules to a string literal node.
  void _analyzeStringLiteral(StringLiteral node, String issueValue) {
    // Focus filter (Flutter widgets vs Dart print).
    if (!_matchesFocus(node)) {
      return;
    }

    // Skip empty or non-meaningful strings (like dividers)
    if (issueValue.isEmpty ||
        !HardcodedStringUtils.containsMeaningfulText(issueValue)) {
      return;
    }

    final bool isWidgetOutputString = _isWidgetOutputString(node);

    // Flutter-only additional filters.
    if (focus == HardcodedStringFocus.flutterWidgets) {
      if (_hasWidgetLintIgnoreComment(node)) {
        return;
      }

      if (_isAcceptableWidgetProperty(node)) {
        return;
      }

      if (_isTechnicalString(issueValue)) {
        return;
      }
    }

    // Flutter-only additional filters for widget-adjacent strings.
    if (focus == HardcodedStringFocus.flutterWidgets && isWidgetOutputString) {
      if (issueValue.length <= _maxShortWidgetStringLength) {
        return;
      }
    }

    // Skip strings that are in import/part/library directives
    if (isInDirective(node)) {
      return;
    }

    // Skip strings in annotations
    if (_isInAnnotation(node)) {
      return;
    }

    // Skip sample data in widget previews, which users never see
    if (isInPreview(node)) {
      return;
    }

    // Skip strings that are keys in Map literals (common for const maps)
    if (_isMapKey(node)) {
      return;
    }

    // Skip strings in const declarations
    if (_isInConstDeclaration(node)) {
      return;
    }

    // Skip all strings in "dedicated string files" when localization is off.
    // These files are intended to be a replacement for localization keys.
    if (!usesLocalization && _isDedicatedStringFile(filePath)) {
      return;
    }

    // Skip strings in l10n calls (basic detection)
    if (_isInL10nCall(node)) {
      return;
    }

    // Skip strings in RegExp calls
    if (_isInRegExpCall(node)) {
      return;
    }

    // Skip strings in Key constructors
    if (_isInKey(node)) {
      return;
    }

    // Skip strings used as index in collections/maps
    if (_isIndex(node)) {
      return;
    }

    // Skip strings thrown as exception/error diagnostics.
    if (_isThrownDiagnosticString(node)) {
      return;
    }

    // Skip strings returned from toString() overrides.
    if (_isInToStringMethod(node)) {
      return;
    }

    // Skip sentinel/status strings used in direct equality comparisons.
    if (_isEqualityComparisonOperand(node)) {
      return;
    }

    // Skip strings in ignored sections
    if (IgnoreConfig.isNodeIgnoredWithLines(
      node,
      ignoredLineNumbers: _ignoredLineNumbers,
      lineNumberForOffset: _lineNumberForOffset,
    )) {
      return;
    }

    // Get line number
    final int lineNumber = _getLineNumber(node.offset);

    foundIssues.add(
      HardcodedStringIssue(
        filePath: filePath,
        lineNumber: lineNumber,
        value: issueValue,
        site: _siteOf(node, isWidgetOutput: isWidgetOutputString),
      ),
    );
  }

  /// Where [node] sits and what replacing it needs; adjacent strings are
  /// taken whole.
  HardcodedStringSite _siteOf(
    StringLiteral node, {
    required bool isWidgetOutput,
  }) {
    final StringLiteral whole =
        node.thisOrAncestorOfType<AdjacentStrings>() ?? node;
    final textParts = <String>[''];
    final interpolations = <String>[];
    void collect(StringLiteral literal) {
      if (literal is SimpleStringLiteral) {
        textParts.last += literal.value;
      } else if (literal is StringInterpolation) {
        for (final element in literal.elements) {
          if (element is InterpolationString) {
            textParts.last += element.value;
          } else if (element is InterpolationExpression) {
            interpolations.add(element.expression.toSource());
            textParts.add('');
          }
        }
      } else if (literal is AdjacentStrings) {
        literal.strings.forEach(collect);
      }
    }

    collect(whole);
    final (calleeName, argumentName) = _argumentOf(whole);
    final verdict = (_roles ??= HardcodedStringRoleClassifier(
      whole.root as CompilationUnit,
    )).classify(whole);
    return HardcodedStringSite(
      calleeName: calleeName,
      argumentName: argumentName,
      offset: whole.offset,
      length: whole.length,
      textParts: textParts,
      interpolations: interpolations,
      isWidgetOutput: isWidgetOutput,
      buildContextName: _buildContextName(whole),
      constKeywordOffsets: _constKeywordOffsets(whole),
      role: verdict.role,
      roleEvidence: verdict.evidence,
    );
  }

  /// The callee and named argument [node] is passed as, looking through
  /// parentheses, `?:` branches and `??`; nulls when it is no argument.
  (String?, String?) _argumentOf(Expression node) {
    Expression expression = node;
    for (AstNode? parent = expression.parent; ; parent = expression.parent) {
      final bool isPassedThrough =
          parent is ParenthesizedExpression ||
          (parent is ConditionalExpression &&
              !identical(parent.condition, expression)) ||
          (parent is BinaryExpression && parent.operator.lexeme == '??');
      if (!isPassedThrough) {
        break;
      }
      expression = parent as Expression;
    }
    AstNode argument = expression;
    String? argumentName;
    final AstNode? named = argument.parent;
    if (named is NamedArgument) {
      argumentName = named.name.lexeme;
      argument = named;
    }
    final String? calleeName = switch (argument.parent?.parent) {
      InstanceCreationExpression(:final constructorName) =>
        constructorName.type.toSource().split('<').first.split('.').last,
      MethodInvocation(:final methodName) => methodName.name,
      _ => null,
    };
    return calleeName == null ? (null, null) : (calleeName, argumentName);
  }

  /// The name of a `BuildContext` in scope at [node]: the nearest
  /// parameter typed `BuildContext` (or an untyped one named `context`), or
  /// `context` in an instance method of a `State`; null in constant
  /// positions and where inherited widgets cannot be looked up.
  String? _buildContextName(AstNode node) {
    for (
      AstNode? current = node.parent;
      current != null;
      current = current.parent
    ) {
      if (current is Annotation ||
          current is FormalParameterDefaultClause ||
          current is ConstantPattern ||
          current is EnumConstantDeclaration ||
          current is ConstructorDeclaration ||
          current is FieldDeclaration) {
        return null;
      }
      final FormalParameterList? parameters = switch (current) {
        FunctionExpression(:final parameters) => parameters,
        MethodDeclaration(:final parameters) => parameters,
        _ => null,
      };
      for (final parameter in parameters?.parameters ?? <FormalParameter>[]) {
        final String? name = parameter.name?.lexeme;
        // A wildcard `_` binds nothing, so an outer context stays usable
        if (name == null ||
            name == '_' ||
            parameter is! RegularFormalParameter) {
          continue;
        }
        final String? type = parameter.type?.toSource();
        if (type == 'BuildContext' || (type == null && name == 'context')) {
          return name;
        }
      }
      if (current is MethodDeclaration) {
        final bool hasContext =
            !current.isStatic &&
            !_contextlessStateMethods.contains(current.name.lexeme) &&
            _isInsideStateClass(current);
        return hasContext ? 'context' : null;
      }
    }
    return null;
  }

  /// Whether [node] is in a class extending `State`.
  bool _isInsideStateClass(AstNode node) {
    final String superName =
        node
            .thisOrAncestorOfType<ClassDeclaration>()
            ?.extendsClause
            ?.superclass
            .toString() ??
        '';
    return superName == 'State' || superName.startsWith('State<');
  }

  /// Offsets of the `const` keywords of the expressions enclosing [node]
  /// within its function body, innermost first.
  List<int> _constKeywordOffsets(AstNode node) {
    final offsets = <int>[];
    for (
      AstNode? current = node.parent;
      current != null && current is! FunctionBody;
      current = current.parent
    ) {
      final Token? keyword = switch (current) {
        InstanceCreationExpression(:final keyword) => keyword,
        TypedLiteral(:final constKeyword) => constKeyword,
        RecordLiteral(:final constKeyword) => constKeyword,
        _ => null,
      };
      if (keyword != null && keyword.keyword == Keyword.CONST) {
        offsets.add(keyword.offset);
      }
    }
    return offsets;
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _matchesFocus(StringLiteral node) {
    switch (focus) {
      case HardcodedStringFocus.general:
        return true;
      case HardcodedStringFocus.flutterWidgets:
        return !_isInPrintOrLoggerCall(node);
      case HardcodedStringFocus.dartPrint:
        return _isInPrintCall(node);
    }
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isWidgetOutputString(StringLiteral node) {
    final ArgumentList? argumentList = node
        .thisOrAncestorOfType<ArgumentList>();
    if (argumentList == null) {
      return false;
    }

    if (!_isDirectArgument(node, argumentList)) {
      return false;
    }

    if (_hasFunctionBoundary(node, argumentList)) {
      return false;
    }

    final owner = argumentList.parent;
    if (owner is! InstanceCreationExpression) {
      return false;
    }

    if (_isInsideWidgetClass(node)) {
      return true;
    }

    if (_isInsideBuildMethod(node)) {
      return true;
    }

    return _isInsideWidgetReturnFunction(node);
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _hasWidgetLintIgnoreComment(StringLiteral node) {
    final int lineNumber = _getLineNumber(node.offset);
    final List<String> lines = _lines;

    if (lineNumber > 0 && lineNumber <= lines.length) {
      final String currentLine = lines[lineNumber - 1];
      if (HardcodedStringUtils.containsWidgetLintIgnoreComment(currentLine)) {
        return true;
      }

      if (lineNumber > 1) {
        final String previousLine = lines[lineNumber - _previousLineOffset];
        if (HardcodedStringUtils.containsWidgetLintIgnoreComment(
          previousLine,
        )) {
          return true;
        }
      }
    }

    return false;
  }

  /// Returns the text of [node] with interpolations removed and escapes
  /// resolved, as the string shows it.
  String _extractLiteralTextWithoutInterpolations(StringInterpolation node) =>
      node.elements.whereType<InterpolationString>().map((e) => e.value).join();

  /// Internal helper used by fcheck analysis and reporting.
  bool _isAcceptableWidgetProperty(StringLiteral node) {
    final AstNode? parent = node.parent;
    if (parent is! NamedArgument) {
      return false;
    }

    final String propertyName = parent.name.lexeme;

    const acceptableProperties = {
      'semanticsLabel',
      'excludeSemantics',
      'restorationId',
      'heroTag',
      'key',
      'debugLabel',
      'fontFamily',
      'package',
      'name',
      'asset',
      'tooltip',
      'textDirection',
      'locale',
      'materialType',
      'clipBehavior',
      'crossAxisAlignment',
      'mainAxisAlignment',
      'textAlign',
      'textBaseline',
      'overflow',
      'softWrap',
      'textScaleFactor',
    };

    return acceptableProperties.contains(propertyName);
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isTechnicalString(String value) {
    return HardcodedStringUtils.isTechnicalString(value);
  }

  /// Returns true when [node] is passed directly in [argumentList].
  bool _isDirectArgument(StringLiteral node, ArgumentList argumentList) {
    final AstNode directExpression = _getDirectArgumentExpression(node);
    for (final arg in argumentList.arguments) {
      if (identical(arg, directExpression)) {
        return true;
      }
      if (arg is NamedArgument &&
          identical(arg.argumentExpression, directExpression)) {
        return true;
      }
    }
    return false;
  }

  /// Returns the expression that is passed directly as an argument.
  AstNode _getDirectArgumentExpression(StringLiteral node) {
    final AdjacentStrings? adjacentStrings = node
        .thisOrAncestorOfType<AdjacentStrings>();
    if (adjacentStrings != null) {
      return adjacentStrings;
    }
    return node;
  }

  /// Detects nested function boundaries between a literal and argument list.
  bool _hasFunctionBoundary(StringLiteral node, ArgumentList argumentList) {
    AstNode? walker = node.parent;
    while (walker != null && walker != argumentList) {
      if (walker is FunctionExpression || walker is FunctionBody) {
        return true;
      }
      walker = walker.parent;
    }
    return false;
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isInsideWidgetClass(AstNode node) {
    final ClassDeclaration? classDecl = node
        .thisOrAncestorOfType<ClassDeclaration>();
    if (classDecl == null) {
      return false;
    }
    final extendsClause = classDecl.extendsClause;
    if (extendsClause == null) {
      return false;
    }

    final String superName = extendsClause.superclass.toString();
    return superName == 'StatelessWidget' ||
        superName == 'StatefulWidget' ||
        _isInsideStateClass(node);
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isInsideBuildMethod(AstNode node) {
    final MethodDeclaration? method = node
        .thisOrAncestorOfType<MethodDeclaration>();
    return _matchesBuildOrWidgetReturningDeclaration(method);
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isInsideWidgetReturnFunction(AstNode node) {
    final FunctionDeclaration? function = node
        .thisOrAncestorOfType<FunctionDeclaration>();
    return _matchesBuildOrWidgetReturningDeclaration(function);
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _matchesBuildOrWidgetReturningDeclaration(AstNode? declaration) {
    if (declaration is MethodDeclaration) {
      return _isBuildOrWidgetReturning(
        declaration.name.lexeme,
        declaration.returnType,
      );
    }
    if (declaration is FunctionDeclaration) {
      return _isBuildOrWidgetReturning(
        declaration.name.lexeme,
        declaration.returnType,
      );
    }
    return false;
  }

  /// Matches build methods or declarations returning a Widget type.
  bool _isBuildOrWidgetReturning(
    String declarationName,
    TypeAnnotation? returnType,
  ) {
    if (declarationName == 'build') {
      return true;
    }
    return _isWidgetReturnType(returnType);
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isWidgetReturnType(TypeAnnotation? type) {
    if (type == null) {
      return false;
    }
    final String typeName = type.toString();
    return typeName.contains('Widget');
  }

  /// Checks if a string literal is within an annotation.
  bool _isInAnnotation(AstNode node) {
    AstNode? current = node.parent;
    while (current != null) {
      if (current is Annotation) {
        return true;
      }
      current = current.parent;
    }
    return false;
  }

  /// Checks if a string literal is used as a key in a map literal.
  bool _isMapKey(AstNode node) {
    final AstNode? parent = node.parent;
    if (parent is MapLiteralEntry) {
      return parent.key == node;
    }
    return false;
  }

  /// Checks if a string literal is within a const declaration.
  ///
  /// This also considers `static final` fields in dedicated string files
  /// when localization is not enabled, plus explicit typed `String`
  /// declarations used as reusable identifiers/constants.
  bool _isInConstDeclaration(AstNode node) {
    AstNode? current = node.parent;
    while (current != null) {
      if (current is VariableDeclaration) {
        final VariableDeclaration varDecl = current;
        if (varDecl.parent is VariableDeclarationList) {
          final VariableDeclarationList varList =
              varDecl.parent as VariableDeclarationList;
          if (varList.isConst) {
            return true;
          }

          if (_isExplicitStringDeclaration(varList)) {
            return true;
          }

          final parent = varList.parent;
          // Also allow static final in dedicated string files
          if (!usesLocalization &&
              varList.isFinal &&
              _isDedicatedStringFile(filePath)) {
            if (parent is FieldDeclaration && parent.isStatic) {
              return true;
            }
          }
        }
      } else if (current is FieldDeclaration && current.fields.isConst) {
        return true;
      }
      current = current.parent;
    }
    return false;
  }

  /// Returns true when a declaration explicitly types the variable as String.
  bool _isExplicitStringDeclaration(VariableDeclarationList varList) {
    final String typeName = varList.type?.toString() ?? '';
    return typeName == 'String' || typeName == 'String?';
  }

  /// Returns true if the file path suggests it's a dedicated string/constant file.
  bool _isDedicatedStringFile(String path) {
    final lowerPath = path.toLowerCase();
    return lowerPath.endsWith('strings.dart') ||
        lowerPath.endsWith('constants.dart') ||
        lowerPath.endsWith('keys.dart');
  }

  /// Checks if a string literal is within an AppLocalizations call.
  bool _isInL10nCall(AstNode node) {
    // Basic detection for AppLocalizations calls
    AstNode? current = node.parent;
    while (current != null) {
      if (current is MethodInvocation) {
        final MethodInvocation invocation = current;
        final Expression? target = invocation.target;
        if (target != null && target.toString().contains('AppLocalizations')) {
          return true;
        }
      }
      current = current.parent;
    }
    return false;
  }

  /// Checks if a string literal is within a RegExp constructor or call.
  bool _isInRegExpCall(AstNode node) {
    AstNode? current = node.parent;
    while (current != null) {
      if (current is MethodInvocation) {
        final MethodInvocation invocation = current;
        if (invocation.methodName.name == 'RegExp') {
          return true;
        }
      } else if (current is InstanceCreationExpression) {
        final InstanceCreationExpression creation = current;
        if (creation.constructorName.name?.name == 'RegExp') {
          return true;
        }
      }
      current = current.parent;
    }
    return false;
  }

  /// Checks if a string literal is within a Key constructor.
  bool _isInKey(AstNode node) {
    AstNode? current = node.parent;
    while (current != null) {
      if (current is NamedArgument) {
        if (current.name.lexeme == 'key') {
          return true;
        }
      }
      if (current is InstanceCreationExpression) {
        final String rawTypeName = current.constructorName.type.toString();
        final String typeName = rawTypeName.split('.').last;
        if (typeName == 'Key' ||
            typeName == 'ValueKey' ||
            typeName == 'ObjectKey') {
          return true;
        }
      }
      current = current.parent;
    }
    return false;
  }

  /// Checks if a string literal is used as an index in a collection.
  bool _isIndex(AstNode node) {
    AstNode? current = node.parent;
    while (current != null) {
      if (current is IndexExpression) {
        return node.thisOrAncestorOfType<Expression>() == current.index;
      }
      if (current is ArgumentList ||
          current is VariableDeclaration ||
          current is MapLiteralEntry) {
        return false;
      }
      current = current.parent;
    }
    return false;
  }

  /// Checks if a string literal is compared directly in ==/!= expressions.
  bool _isEqualityComparisonOperand(AstNode node) {
    final BinaryExpression? binary = node
        .thisOrAncestorOfType<BinaryExpression>();
    if (binary == null) {
      return false;
    }

    final String operatorLexeme = binary.operator.lexeme;
    if (operatorLexeme != '==' && operatorLexeme != '!=') {
      return false;
    }

    final Expression expressionNode =
        node.thisOrAncestorOfType<Expression>() ?? node as Expression;
    return identical(binary.leftOperand, expressionNode) ||
        identical(binary.rightOperand, expressionNode);
  }

  /// Checks if a string literal is part of a thrown exception/error message.
  bool _isThrownDiagnosticString(AstNode node) {
    AstNode? current = node.parent;
    while (current != null) {
      if (current is ThrowExpression) {
        return true;
      }
      if (current is FunctionBody ||
          current is MethodDeclaration ||
          current is FunctionDeclaration ||
          current is VariableDeclaration) {
        return false;
      }
      current = current.parent;
    }
    return false;
  }

  /// Checks if a string literal is inside a toString() implementation.
  bool _isInToStringMethod(AstNode node) {
    final MethodDeclaration? method = node
        .thisOrAncestorOfType<MethodDeclaration>();
    if (method == null) {
      return false;
    }

    if (method.name.lexeme != 'toString') {
      return false;
    }

    if (method.parameters != null && method.parameters!.parameters.isNotEmpty) {
      return false;
    }

    final TypeAnnotation? returnType = method.returnType;
    return returnType == null || returnType.toString() == 'String';
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isInPrintCall(StringLiteral node) {
    final MethodInvocation? invocation = _getOwningMethodInvocation(node);
    if (invocation == null) {
      return false;
    }

    return invocation.methodName.name == 'print' && invocation.target == null;
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _isInPrintOrLoggerCall(StringLiteral node) {
    final MethodInvocation? invocation = _getOwningMethodInvocation(node);
    if (invocation == null) {
      return false;
    }

    final String methodName = invocation.methodName.name;
    final String targetName = _getInvocationTargetName(invocation);

    const printNames = {'print', 'debugPrint', 'debugPrintStack'};

    if (printNames.contains(methodName)) {
      return true;
    }

    const loggerMethodNames = {
      'log',
      'logger',
      'info',
      'debug',
      'warn',
      'warning',
      'error',
      'trace',
      'fatal',
      'wtf',
    };

    if (loggerMethodNames.contains(methodName)) {
      return true;
    }

    if (targetName.isEmpty) {
      return false;
    }

    final targetLower = targetName.toLowerCase();
    return targetLower.contains('logger') || targetLower.contains('log');
  }

  /// Internal helper used by fcheck analysis and reporting.
  MethodInvocation? _getOwningMethodInvocation(StringLiteral node) {
    final ArgumentList? argumentList = node
        .thisOrAncestorOfType<ArgumentList>();
    if (argumentList == null) {
      return null;
    }

    if (!_isDirectArgument(node, argumentList)) {
      return null;
    }

    if (_hasFunctionBoundary(node, argumentList)) {
      return null;
    }

    final owner = argumentList.parent;
    return owner is MethodInvocation ? owner : null;
  }

  /// Internal helper used by fcheck analysis and reporting.
  String _getInvocationTargetName(MethodInvocation invocation) {
    final Expression? target = invocation.target;
    if (target == null) {
      return '';
    }
    if (target is SimpleIdentifier) {
      return target.name;
    }
    return target.toString();
  }

  /// Calculates the 1-based line number for a given character offset.
  int _getLineNumber(int offset) => _lineNumberForOffset(offset);
}
