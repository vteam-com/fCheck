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

/// The lint rules a project's `analysis_options.yaml` turns on, as the Dart
/// analyzer reads them: the files it `include`s first, in order, then its
/// own `linter: rules:`, each overriding what came before.
///
/// Rules listed (`- rule_name`) or set to true are on; set to false, off.
/// `package:` includes resolve through `.dart_tool/package_config.json`, so
/// a lint set such as `very_good_analysis` counts only once resolved.
abstract final class AnalysisOptionsLints {
  /// Whether the analysis options of the project at [projectRoot] turn the
  /// lint [rule] on; false when the project has no `analysis_options.yaml`.
  static bool isEnabled(Directory projectRoot, String rule) {
    final options = File(p.join(projectRoot.path, _analysisOptionsFileName));
    final rules = _rulesOf(
      options,
      packageRoots: readPackageRoots(projectRoot),
      visited: <String>{},
    );
    return rules[rule] ?? false;
  }

  /// The rules [options] turns on or off, its includes first; none when it
  /// can't be read or was already read ([visited]), so an include cycle
  /// ends.
  static Map<String, bool> _rulesOf(
    File options, {
    required Map<String, Directory> packageRoots,
    required Set<String> visited,
  }) {
    final path = p.normalize(options.absolute.path);
    if (!visited.add(path) || !options.existsSync()) {
      return const {};
    }
    final Object? yaml;
    try {
      yaml = loadYaml(options.readAsStringSync());
    } on YamlException {
      return const {};
    }
    if (yaml is! YamlMap) {
      return const {};
    }
    final rules = <String, bool>{};
    for (final include in _includes(yaml[_includeKey])) {
      final included = _resolve(
        include,
        from: options,
        packageRoots: packageRoots,
      );
      if (included != null) {
        rules.addAll(
          _rulesOf(included, packageRoots: packageRoots, visited: visited),
        );
      }
    }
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
