import 'dart:io';

import 'package:fcheck/src/analyzers/shared/package_config_utils.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

const String _analysisOptionsFileName = 'analysis_options.yaml';
const String _includeKey = 'include';
const String _linterKey = 'linter';
const String _rulesKey = 'rules';
const String _packageScheme = 'package:';
const String _packageLibFolder = 'lib';
const String _dartToolFolder = '.dart_tool';
const String _packageConfigFileName = 'package_config.json';

/// The lint rules a project's `analysis_options.yaml` turns on, as the Dart
/// analyzer reads them: the nearest such file, in the project folder or the
/// first parent folder holding one (as in a monorepo), its `include`d files
/// first, in order, then its own `linter: rules:`, each overriding what came
/// before.
///
/// Rules listed (`- rule_name`) or set to true are on; set to false, off.
/// `package:` includes resolve through the nearest
/// `.dart_tool/package_config.json` (a pub workspace keeps it at its root),
/// so a lint set such as `very_good_analysis` counts only once resolved.
abstract final class AnalysisOptionsLints {
  /// Whether the analysis options of the project at [projectRoot] turn the
  /// lint [rule] on; false when neither the project nor a parent folder has
  /// a readable `analysis_options.yaml`.
  static bool isEnabled(Directory projectRoot, String rule) {
    final options = _nearest(
      projectRoot,
      (folder) => File(p.join(folder.path, _analysisOptionsFileName)),
    );
    if (options == null) {
      return false;
    }
    final rules = _rulesOf(
      options,
      packageRoots: _packageRoots(projectRoot),
      includePath: <String>{},
    );
    return rules[rule] ?? false;
  }

  /// The file [fileIn] names in [start] or the nearest parent folder where
  /// it exists; null when there is none.
  static File? _nearest(Directory start, File Function(Directory) fileIn) {
    var folder = start.absolute;
    while (true) {
      final file = fileIn(folder);
      if (file.existsSync()) {
        return file;
      }
      final parent = folder.parent;
      if (parent.path == folder.path) {
        return null;
      }
      folder = parent;
    }
  }

  /// Package roots from the nearest resolved package config, from
  /// [projectRoot] up.
  static Map<String, Directory> _packageRoots(Directory projectRoot) {
    final config = _nearest(
      projectRoot,
      (folder) =>
          File(p.join(folder.path, _dartToolFolder, _packageConfigFileName)),
    );
    // The config sits in `.dart_tool`, inside the folder it resolves.
    return config == null
        ? const <String, Directory>{}
        : readPackageRoots(config.parent.parent);
  }

  /// The rules [options] turns on or off, its includes first; none when it
  /// can't be read or is already being read up the include chain
  /// ([includePath]), so an include cycle ends while a file included twice
  /// from separate branches applies each time, as in the analyzer.
  static Map<String, bool> _rulesOf(
    File options, {
    required Map<String, Directory> packageRoots,
    required Set<String> includePath,
  }) {
    final path = p.normalize(options.absolute.path);
    if (includePath.contains(path) || !options.existsSync()) {
      return const {};
    }
    final Object? yaml;
    try {
      yaml = loadYaml(options.readAsStringSync());
    } on YamlException {
      return const {};
    } on FileSystemException {
      return const {};
    }
    if (yaml is! YamlMap) {
      return const {};
    }
    final rules = <String, bool>{};
    includePath.add(path);
    for (final include in _includes(yaml[_includeKey])) {
      final included = _resolve(
        include,
        from: options,
        packageRoots: packageRoots,
      );
      if (included != null) {
        rules.addAll(
          _rulesOf(
            included,
            packageRoots: packageRoots,
            includePath: includePath,
          ),
        );
      }
    }
    includePath.remove(path);
    final linter = yaml[_linterKey];
    if (linter is YamlMap) {
      rules.addAll(_ownRules(linter[_rulesKey]));
    }
    return rules;
  }

  /// The URIs an `include:` value names: one, or a list of them.
  static List<String> _includes(Object? include) => switch (include) {
    final String uri => [uri],
    final YamlList uris => [
      for (final uri in uris)
        if (uri is String) uri,
    ],
    _ => const [],
  };

  /// The rules a `linter: rules:` value sets: a list turns each on, a map
  /// sets each to its value.
  static Map<String, bool> _ownRules(Object? rules) => switch (rules) {
    final YamlList list => {
      for (final rule in list)
        if (rule is String) rule: true,
    },
    final YamlMap map => {
      for (final MapEntry(:key, :value) in map.entries)
        if (key is String) key: value != false,
    },
    _ => const {},
  };

  /// The file [uri] names, relative to the options file [from], or in a
  /// package's `lib` folder for a `package:` URI; null for a package not
  /// resolved.
  static File? _resolve(
    String uri, {
    required File from,
    required Map<String, Directory> packageRoots,
  }) {
    if (!uri.startsWith(_packageScheme)) {
      return File(p.join(p.dirname(from.path), uri));
    }
    final segments = uri.substring(_packageScheme.length).split('/');
    final root = packageRoots[segments.first];
    if (root == null) {
      return null;
    }
    return File(p.joinAll([root.path, _packageLibFolder, ...segments.skip(1)]));
  }
}
