import 'package:analyzer/dart/ast/ast.dart';

/// Name of Flutter's widget preview annotation (`@Preview`).
const String previewAnnotationName = 'Preview';

/// Returns true when [metadata] holds an annotation named [annotationName],
/// plain (`@Preview`) or prefixed (`@ui.Preview`).
bool hasAnnotationNamed(List<Annotation> metadata, String annotationName) {
  for (final annotation in metadata) {
    final name = annotation.name;
    if (name is SimpleIdentifier && name.name == annotationName) {
      return true;
    }
    if (name is PrefixedIdentifier && name.identifier.name == annotationName) {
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
