import 'package:analyzer/dart/ast/ast.dart';

/// Name of Flutter's widget preview annotation (`@Preview`).
const String previewAnnotationName = 'Preview';

/// Returns [annotation]'s name without its prefix (`Preview` for
/// `@ui.Preview`).
String _annotationSimpleName(Annotation annotation) {
  final name = annotation.name;
  return switch (name) {
    SimpleIdentifier() => name.name,
    PrefixedIdentifier() => name.identifier.name,
  };
}

/// Returns true when [metadata] holds an annotation named [annotationName],
/// plain (`@Preview`) or prefixed (`@ui.Preview`).
bool hasAnnotationNamed(List<Annotation> metadata, String annotationName) {
  for (final annotation in metadata) {
    if (_annotationSimpleName(annotation) == annotationName) {
      return true;
    }
  }
  return false;
}

/// Name of the Dart VM pragma marking code native code or the runtime calls.
const String _entryPointPragmaName = 'vm:entry-point';

/// Returns true when [metadata] holds `@pragma('vm:entry-point')`, with or
/// without an option (`@pragma('vm:entry-point', 'call')`), or a `@pragma`
/// whose name is a constant, which may be that pragma.
bool hasEntryPointPragma(List<Annotation> metadata) {
  for (final annotation in metadata) {
    if (_annotationSimpleName(annotation) != 'pragma') {
      continue;
    }
    final arguments = annotation.arguments?.arguments;
    final firstArgument = (arguments == null || arguments.isEmpty)
        ? null
        : arguments.first;
    if (firstArgument is StringLiteral &&
        firstArgument.stringValue == _entryPointPragmaName) {
      return true;
    }
    // A constant (`@pragma(kEntryPoint)`) cannot be resolved without types:
    // assume it may be the entry-point pragma.
    if (firstArgument is Identifier) {
      return true;
    }
  }
  return false;
}

/// Annotations from the SDK and `package:meta` that never mark a declaration
/// as called from outside the code (the entry-point pragma is handled by
/// [hasEntryPointPragma]).
const Set<String> _knownAnnotationNames = <String>{
  'override',
  'deprecated',
  'Deprecated',
  'pragma',
  'visibleForTesting',
  'visibleForOverriding',
  'protected',
  'mustCallSuper',
  'mustBeOverridden',
  'internal',
  'useResult',
  'nonVirtual',
  'immutable',
  'sealed',
  'redeclare',
  'reopen',
  'doNotStore',
  'alwaysThrows',
  'factory',
  'literal',
  'optionalTypeArgs',
  'experimental',
};

/// Returns true when [metadata] holds an annotation not known to be
/// harmless: it may mark code called from outside Dart (`@JSExport()`) or
/// alias `pragma('vm:entry-point')` (`@vmEntryPoint`).
bool hasUnknownAnnotation(List<Annotation> metadata) {
  for (final annotation in metadata) {
    if (!_knownAnnotationNames.contains(_annotationSimpleName(annotation))) {
      return true;
    }
  }
  return false;
}

/// Returns true when [node] sits inside a declaration annotated
/// `@Preview`: Flutter widget preview code, which only the IDE runs.
bool isInPreview(AstNode node) {
  for (
    AstNode? current = node.parent;
    current != null;
    current = current.parent
  ) {
    if (current is AnnotatedNode &&
        hasAnnotationNamed(current.metadata, previewAnnotationName)) {
      return true;
    }
  }
  return false;
}
