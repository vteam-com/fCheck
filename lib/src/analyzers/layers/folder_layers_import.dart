/// A file import making a `FolderLayersDependency`.
class FolderLayersImport {
  /// The importing file.
  final String sourceFile;

  /// The imported file.
  final String targetFile;

  /// Whether the import points to a file above its importer's layer, a
  /// `wrongFolderLayer` issue.
  final bool isUpward;

  /// Creates the import.
  const FolderLayersImport({
    required this.sourceFile,
    required this.targetFile,
    required this.isUpward,
  });
}
