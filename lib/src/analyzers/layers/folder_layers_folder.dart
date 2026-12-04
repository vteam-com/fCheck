/// A folder of `FolderLayers`, with its files and sub folders in the
/// order the folders diagram draws them.
class FolderLayersFolder {
  /// The folder's name, `...` for a virtual folder.
  final String name;

  /// The folder's path, relative to the folder holding every file, as the
  /// diagram labels it; it identifies the folder in
  /// `FolderLayersDependency`.
  final String path;

  /// The folder's directory as the dependency graph names its files; a
  /// virtual folder's is its parent's.
  final String directory;

  /// The folder's rank among all folders: a folder depends only on folders
  /// of a higher level, unless a cycle or an upward dependency says
  /// otherwise. Siblings are drawn by ascending level.
  final int level;

  /// Whether the folder only groups the loose files of its parent, which
  /// also has sub folders, drawn first among them.
  final bool isVirtual;

  /// Whether the Layers analysis reported the folder in a folder cycle.
  final bool isInCycle;

  /// The files directly in the folder, as the dependency graph names
  /// them: the files importing others of the folder first.
  final List<String> files;

  /// The sub folders, by ascending level, a virtual one first.
  final List<FolderLayersFolder> children;

  /// Creates the folder.
  const FolderLayersFolder({
    required this.name,
    required this.path,
    required this.directory,
    required this.level,
    required this.isVirtual,
    required this.isInCycle,
    required this.files,
    required this.children,
  });
}
