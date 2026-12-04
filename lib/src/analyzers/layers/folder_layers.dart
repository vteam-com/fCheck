import 'package:fcheck/src/analyzers/layers/folder_layers_dependency.dart';
import 'package:fcheck/src/analyzers/layers/folder_layers_folder.dart';

/// The folder layers of a project, as the folders diagram
/// (`fcheck_folders.svg`) draws them: its folders nested as in the file
/// tree, each sibling ranked by the folders it depends on, and the
/// dependencies between sibling folders, judged by the Layers issues.
///
/// Lets a tool draw the same view as the diagram, with its own rendering.
class FolderLayers {
  /// The top folder, holding every other; null when the graph is empty.
  final FolderLayersFolder? root;

  /// The dependencies between folders, each between two siblings: a
  /// dependency between deeper folders rolls up to the siblings holding
  /// them, under their lowest common folder.
  final List<FolderLayersDependency> dependencies;

  /// Creates the folder layers of [root] with their [dependencies].
  const FolderLayers({required this.root, required this.dependencies});

  /// The folder layers of an empty graph.
  static const FolderLayers empty = FolderLayers(
    root: null,
    dependencies: <FolderLayersDependency>[],
  );
}
