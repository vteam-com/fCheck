import 'dart:io';

import 'package:fcheck/src/analyzers/dead_code/dead_code_file_data.dart';
import 'package:fcheck/src/analyzers/dead_code/dead_code_issue.dart';
import 'package:fcheck/src/analyzers/dead_code/dead_code_symbol.dart';
import 'package:fcheck/src/models/project_type.dart';
import 'package:path/path.dart' as p;

/// Analyzer for detecting dead code across the project.
class DeadCodeAnalyzer {
  /// Creates a dead code analyzer for the given project.
  DeadCodeAnalyzer({
    required this.projectRoot,
    required this.packageName,
    required this.projectType,
  });

  /// Root directory of the analyzed project.
  final Directory projectRoot;

  /// Package name from pubspec.yaml.
  final String packageName;

  /// Project type used to determine entry points and public API rules.
  final ProjectType projectType;

  /// Computes dead code issues using collected per-file data.
  List<DeadCodeIssue> analyze(List<DeadCodeFileData> fileData) {
    if (fileData.isEmpty) {
      return <DeadCodeIssue>[];
    }

    final fileDataByPath = <String, DeadCodeFileData>{
      for (final data in fileData) data.filePath: data,
    };

    final dependencyGraph = <String, List<String>>{};
    for (final data in fileData) {
      final filteredDeps = data.dependencies
          .where((dep) => fileDataByPath.containsKey(dep))
          .toList();
      dependencyGraph[data.filePath] = filteredDeps;
    }

    final entryPoints = _resolveEntryPoints(fileDataByPath);
    final reachable = _findReachableFiles(dependencyGraph, entryPoints);

    final bool hasMainEntryPoint = fileData.any((data) => data.hasMain == true);
    final bool treatPublicApiAsUsed = !hasMainEntryPoint;
    final String normalizedLibRoot = p.normalize(
      p.absolute(p.join(projectRoot.path, 'lib')),
    );
    // Declarations in these files are public package API, assumed used.
    final Set<String> publicLibFiles = treatPublicApiAsUsed
        ? <String>{
            for (final path in fileDataByPath.keys)
              if (_isPublicLibFile(path, normalizedLibRoot)) path,
          }
        : const <String>{};
    // A part shares its library: declarations in parts of public lib files
    // are public API too.
    final Set<String> publicLibraryFiles = _withTransitive(
      fileDataByPath,
      publicLibFiles,
      (data) => data.parts,
    );
    final Set<String> publicApiFiles = _withTransitive(
      fileDataByPath,
      publicLibFiles,
      (data) => <String>[...data.exports, ...data.parts],
    );
    final useReachableOnly = entryPoints.isNotEmpty;
    final List<DeadCodeFileData> liveFileData = <DeadCodeFileData>[
      for (final data in fileData)
        if (!useReachableOnly || reachable.contains(data.filePath)) data,
    ];
    final Set<String> partFiles = <String>{
      for (final data in fileData) ...data.parts,
    };
    final Set<String> liveFilePaths = <String>{
      for (final data in liveFileData) data.filePath,
    };
    final Set<String> supertypeNames = _findSupertypeNames(liveFileData);

    final usedIdentifiers = <String>{};
    for (final data in liveFileData) {
      usedIdentifiers.addAll(data.usedIdentifiers);
      // Public API is assumed used, so a self-reference inside it is a real
      // usage (a public wrapper delegating to a same-named method). A private
      // (`_`) name is never public API, so its self-references never count.
      final bool isPublicApiFile = publicApiFiles.contains(data.filePath);
      if (isPublicApiFile) {
        usedIdentifiers.addAll(
          data.selfReferencedIdentifiers.where(_isPublicName),
        );
      }
      for (final MapEntry(key: className, value: names)
          in data.classSelfReferences.entries) {
        // A framework never calls a private method without naming it.
        if (isPublicApiFile || supertypeNames.contains(className)) {
          usedIdentifiers.addAll(names.where(_isPublicName));
        }
      }
    }

    final issues = <DeadCodeIssue>[];

    if (entryPoints.isNotEmpty) {
      for (final path in fileDataByPath.keys) {
        if (!reachable.contains(path)) {
          issues.add(
            DeadCodeIssue(
              type: DeadCodeIssueType.deadFile,
              filePath: path,
              name: p.basename(path),
            ),
          );
        }
      }
    }

    for (final data in fileData) {
      final bool skipsDeclarations = publicLibraryFiles.contains(data.filePath);
      // Usages are only recorded for live files, so an unreachable public
      // file keeps all its declarations, private ones included, and so does
      // a generated part (`user.freezed.dart`), which the user cannot edit.
      final bool skipsPrivateDeclarations =
          skipsDeclarations &&
          (!liveFilePaths.contains(data.filePath) ||
              (partFiles.contains(data.filePath) &&
                  _hasGeneratedPartName(data.filePath)));
      void reportIfUnused(DeadCodeSymbol symbol, DeadCodeIssueType type) {
        // A private (`_`) declaration is never public API: it can only be
        // used inside its library, where all usages are recorded.
        final bool isPublicApi =
            skipsPrivateDeclarations ||
            (skipsDeclarations && _isPublicName(symbol.name));
        if (isPublicApi || usedIdentifiers.contains(symbol.name)) {
          return;
        }
        issues.add(
          DeadCodeIssue(
            type: type,
            filePath: data.filePath,
            lineNumber: symbol.lineNumber,
            name: symbol.name,
            owner: symbol.owner,
          ),
        );
      }

      for (final symbol in data.classes) {
        reportIfUnused(symbol, DeadCodeIssueType.deadClass);
      }
      for (final symbol in data.functions) {
        if (symbol.name != 'main') {
          reportIfUnused(symbol, DeadCodeIssueType.deadFunction);
        }
      }
      for (final symbol in data.methods) {
        reportIfUnused(symbol, DeadCodeIssueType.deadFunction);
      }

      issues.addAll(data.unusedVariableIssues);
    }

    return issues;
  }

  /// Returns whether [name] is not private (`_`), so it may be public API.
  bool _isPublicName(String name) => !name.startsWith('_');

  /// Returns whether [path] is named like a generated part: a second
  /// extension before `.dart` (`user.freezed.dart`, `router.gr.dart`).
  bool _hasGeneratedPartName(String path) =>
      p.extension(p.basenameWithoutExtension(path)).isNotEmpty;

  /// Returns the names of the classes another type in [fileData] extends,
  /// mixes in, implements or constrains a mixin with (`on`): a framework may
  /// call their methods through that subtype. A `typedef` target counts when
  /// a type extends the alias.
  Set<String> _findSupertypeNames(List<DeadCodeFileData> fileData) {
    final Set<String> supertypeNames = <String>{
      for (final data in fileData) ...data.supertypeNames,
    };
    // Files may declare aliases with the same name: keep every target.
    final typeAliases = <String, Set<String>>{};
    for (final data in fileData) {
      for (final MapEntry(key: alias, value: targets)
          in data.typeAliases.entries) {
        typeAliases.putIfAbsent(alias, () => <String>{}).addAll(targets);
      }
    }
    final pending = supertypeNames.toList();
    while (pending.isNotEmpty) {
      for (final target in typeAliases[pending.removeLast()] ?? <String>{}) {
        if (supertypeNames.add(target)) {
          pending.add(target);
        }
      }
    }
    return supertypeNames;
  }

  /// Returns [files] plus every file reached from them, transitively,
  /// through the files [next] lists (exports, parts).
  Set<String> _withTransitive(
    Map<String, DeadCodeFileData> fileDataByPath,
    Set<String> files,
    Iterable<String> Function(DeadCodeFileData data) next,
  ) {
    final pending = files.toList();
    final reached = <String>{};
    while (pending.isNotEmpty) {
      final String path = pending.removeLast();
      if (!reached.add(path)) {
        continue;
      }
      pending.addAll(
        next(fileDataByPath[path]!).where(fileDataByPath.containsKey),
      );
    }
    return reached;
  }

  /// Returns whether [filePath] is a public library file: under `lib/` but
  /// not under `lib/src/`.
  bool _isPublicLibFile(String filePath, String normalizedLibRoot) {
    final String normalizedFilePath = p.normalize(p.absolute(filePath));
    if (normalizedFilePath != normalizedLibRoot &&
        !p.isWithin(normalizedLibRoot, normalizedFilePath)) {
      return false;
    }
    final String relativeToLib = p.relative(
      normalizedFilePath,
      from: normalizedLibRoot,
    );
    return relativeToLib != 'src' &&
        !relativeToLib.startsWith('src${p.separator}');
  }

  /// Resolves dead-code graph entry points based on runtime entry conventions.
  Set<String> _resolveEntryPoints(
    Map<String, DeadCodeFileData> fileDataByPath,
  ) {
    final entryPoints = <String>{};
    for (final entry in fileDataByPath.entries) {
      if (entry.value.hasMain) {
        entryPoints.add(entry.key);
      }
    }

    if (entryPoints.isNotEmpty) {
      return entryPoints;
    }

    final libRoot = p.join(projectRoot.path, 'lib');
    if (projectType == ProjectType.dart) {
      final packageEntry = p.join(libRoot, '$packageName.dart');
      if (fileDataByPath.containsKey(packageEntry)) {
        entryPoints.add(packageEntry);
      }

      for (final path in fileDataByPath.keys) {
        if (path.startsWith(libRoot) && p.dirname(path) == libRoot) {
          entryPoints.add(path);
        }
      }
    }

    return entryPoints;
  }

  /// Traverses dependencies from entry points and returns reachable file paths.
  Set<String> _findReachableFiles(
    Map<String, List<String>> dependencyGraph,
    Set<String> entryPoints,
  ) {
    final reachable = <String>{};
    final stack = <String>[...entryPoints];

    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (!reachable.add(current)) {
        continue;
      }
      final deps = dependencyGraph[current] ?? <String>[];
      for (final dep in deps) {
        if (!reachable.contains(dep)) {
          stack.add(dep);
        }
      }
    }

    return reachable;
  }
}
