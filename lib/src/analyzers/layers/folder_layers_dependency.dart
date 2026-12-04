import 'package:fcheck/src/analyzers/layers/folder_layers_import.dart';

/// A dependency between two sibling folders of `FolderLayers`: the files
/// of [source] importing files of [target].
class FolderLayersDependency {
  /// The path of the folder depending on [target].
  final String source;

  /// The path of the folder [source] depends on.
  final String target;

  /// The file imports making the dependency, as the dependency graph names
  /// their files.
  final List<FolderLayersImport> imports;

  /// Whether the dependency points to a folder above its source's layer,
  /// a `wrongFolderLayer` issue.
  final bool isUpward;

  /// Whether either folder is in a folder cycle.
  final bool isInCycle;

  /// Creates the dependency.
  const FolderLayersDependency({
    required this.source,
    required this.target,
    required this.imports,
    required this.isUpward,
    required this.isInCycle,
  });
}
