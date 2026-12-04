part of 'export_svg_folders.dart';

/// The folder layers of [dependencyGraph], each file's project
/// dependencies by path, as the folders diagram draws them; [issues], the
/// Layers issues of the graph, such as [ProjectMetrics.layersIssues], mark
/// the folder cycles and upward dependencies.
FolderLayers folderLayersOf(
  Map<String, List<String>> dependencyGraph, {
  List<LayersIssue> issues = const <LayersIssue>[],
}) {
  final layout = _buildFolderGraphLayoutContext(dependencyGraph);
  if (layout == null) return FolderLayers.empty;
  final judged = _FolderIssues.of(issues, dependencyGraph);
  String original(String relative) =>
      layout.originalPathByRelative[relative] ?? relative;

  String directoryOf(FolderNode node) {
    final relative = node.isVirtual
        ? p.posix.dirname(node.fullPath)
        : node.fullPath;
    return p.posix.normalize(p.posix.join(layout.commonRoot, relative));
  }

  FolderLayersFolder folderOf(FolderNode node) => FolderLayersFolder(
    name: node.name,
    path: node.fullPath,
    directory: directoryOf(node),
    level: layout.folderLevels[node.fullPath] ?? 0,
    isVirtual: node.isVirtual,
    isInCycle: judged.cycles.contains(node.fullPath),
    files: [
      for (final file in _sortFiles(
        node.files,
        node.fullPath,
        layout.fileMetrics,
        layout.relativeGraph,
      ))
        original(file),
    ],
    children: [
      for (final child in _sortChildren(node.children, layout.folderLevels))
        folderOf(child),
    ],
  );

  final importsByEdge = <String, List<FolderLayersImport>>{};
  for (final entry in layout.relativeGraph.entries) {
    for (final target in entry.value) {
      final sourceFolder = _getActualFolderPath(
        entry.key,
        layout.rootNode,
        target,
      );
      final targetFolder = _getActualFolderPath(
        target,
        layout.rootNode,
        entry.key,
      );
      if (sourceFolder == targetFolder) continue;
      importsByEdge
          .putIfAbsent('$sourceFolder->$targetFolder', () => [])
          .add(
            FolderLayersImport(
              sourceFile: original(entry.key),
              targetFile: original(target),
              isUpward: judged.fileEdges.contains('${entry.key}->$target'),
            ),
          );
    }
  }

  return FolderLayers(
    root: folderOf(layout.rootNode),
    dependencies: [
      for (final edge in layout.folderDependencies)
        FolderLayersDependency(
          source: edge.sourceFolder,
          target: edge.targetFolder,
          imports: importsByEdge[edge.key] ?? const <FolderLayersImport>[],
          isUpward: edge.isUpward(judged.folderEdges),
          isInCycle: edge.isInCycle(judged.cycles),
        ),
    ],
  );
}

/// The folder cycles and upward dependencies of the Layers issues, with
/// paths as the folders diagram names them.
class _FolderIssues {
  /// The folders in a folder cycle.
  final Set<String> cycles;

  /// The folders each folder depends on upward, by its path.
  final Map<String, Set<String>> folderEdges;

  /// The upward file imports, as `source->target`.
  final Set<String> fileEdges;

  const _FolderIssues(this.cycles, this.folderEdges, this.fileEdges);

  /// The folder issues of [issues] about [dependencyGraph].
  factory _FolderIssues.of(
    List<LayersIssue> issues,
    Map<String, List<String>> dependencyGraph,
  ) {
    final extracted = _extractFolderIssuesFromIssues(issues, dependencyGraph);
    return _FolderIssues(
      extracted['cycles'] as Set<String>,
      extracted['layerViolationEdges'] as Map<String, Set<String>>? ?? {},
      extracted['fileViolationEdges'] as Set<String>? ?? const <String>{},
    );
  }
}
