import 'dart:io';

import 'package:fcheck/src/analyzers/shared/analysis_options_lints.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Sorts the dependency sections of a `pubspec.yaml` by package name, as
/// the Dart `sort_pub_dependencies` lint asks, which `dart fix` does not
/// fix.
///
/// Each entry moves with the comments right above it and the lines nested
/// under it (`sdk: flutter`, `path: ...`); blank lines between entries stay
/// where they were, so a section keeps its spacing. Sections written in
/// flow style (`dependencies: {}`) are left alone.
///
/// [sortProject] sorts only a project that asks for it, through [lintRule]
/// in its analysis options: fCheck leaves alone the order of a pubspec
/// whose developers don't lint it.
abstract final class PubspecDependencySorter {
  /// The Dart lint asking for sorted pubspec dependencies.
  static const String lintRule = 'sort_pub_dependencies';

  /// Name of the package manifest file.
  static const String fileName = 'pubspec.yaml';

  /// The sections the `sort_pub_dependencies` lint checks.
  static const List<String> sections = [
    'dependencies',
    'dev_dependencies',
    'dependency_overrides',
  ];

  /// Sorts the `pubspec.yaml` of the project at [projectRoot] when its
  /// analysis options turn [lintRule] on.
  ///
  /// Returns true when the file was rewritten.
  static bool sortProject(Directory projectRoot) =>
      AnalysisOptionsLints.isEnabled(projectRoot, lintRule) &&
      sortFile(File(p.join(projectRoot.path, fileName)));

  /// Sorts the dependency sections of the [pubspec] file in place, whether
  /// or not its project lints them.
  ///
  /// Returns true when the file was rewritten; false when it is missing,
  /// can't be read or written, is already sorted, or could not be sorted
  /// without changing what it declares.
  static bool sortFile(File pubspec) {
    if (!pubspec.existsSync()) {
      return false;
    }
    try {
      final sorted = sort(pubspec.readAsStringSync());
      if (sorted == null) {
        return false;
      }
      pubspec.writeAsStringSync(sorted);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// [yaml] with each dependency section in package name order; null when
  /// every section already is, or when sorting would change what the file
  /// declares (an unusual layout the sorter does not understand).
  static String? sort(String yaml) {
    final lines = yaml.split('\n');
    var changed = false;
    for (final section in sections) {
      final body = _body(lines, section);
      if (body == null) {
        continue;
      }
      final sorted = _sorted(lines.sublist(body.start, body.end));
      if (sorted == null) {
        continue;
      }
      lines.replaceRange(body.start, body.end, sorted);
      changed = true;
    }
    if (!changed) {
      return null;
    }
    final result = lines.join('\n');
    return _declaresTheSame(yaml, result) ? result : null;
  }

  /// The lines of [section]'s entries in [lines], from the line after its
  /// key to the last line indented under it; null when the file has no
  /// such section written as a block.
  static ({int start, int end})? _body(List<String> lines, String section) {
    final key = RegExp('^$section:\\s*(#.*)?\$');
    final keyIndex = lines.indexWhere((line) => key.hasMatch(line.trimRight()));
    if (keyIndex < 0) {
      return null;
    }
    final start = keyIndex + 1;
    var end = start;
    for (var i = start; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      // A line at the margin starts the next section, a comment there too
      // when nothing indented follows it.
      if (!line.startsWith(_whitespace)) {
        if (!trimmed.startsWith('#')) {
          break;
        }
        continue;
      }
      end = i + 1;
    }
    return (start: start, end: end);
  }

  /// The [body] of a section with its entries in package name order; null
  /// when already sorted.
  static List<String>? _sorted(List<String> body) {
    final first = body.indexWhere(_isEntryContent);
    if (first < 0) {
      return null;
    }
    final indent = _indentOf(body[first]);
    final entries = <({String name, List<String> lines})>[];
    // The blank lines before each entry, by entry position.
    final gaps = <List<String>>[];
    var pending = <String>[];
    for (final line in body) {
      if (_isEntryContent(line) && _indentOf(line) == indent) {
        final gap = pending.takeWhile((line) => line.trim().isEmpty).toList();
        gaps.add(gap);
        entries.add((
          name: line.trim().split(':').first.trim(),
          lines: [...pending.skip(gap.length), line],
        ));
        pending = [];
      } else if (_isEntryContent(line) && entries.isNotEmpty) {
        // Nested under the entry above, with the blank lines and comments
        // between them.
        entries.last.lines
          ..addAll(pending)
          ..add(line);
        pending = [];
      } else {
        pending.add(line);
      }
    }
    final sorted = [...entries]..sort((a, b) => a.name.compareTo(b.name));
    if (_sameOrder(entries, sorted)) {
      return null;
    }
    return [
      for (var i = 0; i < sorted.length; i++) ...[
        ...gaps[i],
        ...sorted[i].lines,
      ],
      // Comments after the last entry stay last.
      ...pending,
    ];
  }

  /// Whether [before] and [after] parse to the same values, in any key
  /// order.
  static bool _declaresTheSame(String before, String after) {
    try {
      return _canonical(loadYaml(before)) == _canonical(loadYaml(after));
    } on YamlException {
      return false;
    }
  }

  /// [node] written with every map's entries in order, so two nodes
  /// holding the same values read the same.
  static String _canonical(Object? node) => switch (node) {
    final Map<Object?, Object?> map =>
      '{${([for (final MapEntry(:key, :value) in map.entries) '$key: ${_canonical(value)}']..sort()).join(', ')}}',
    final List<Object?> list => '[${list.map(_canonical).join(', ')}]',
    _ => '$node',
  };

  /// Whether [a] and [b] list entries of the same names in the same order.
  ///
  /// Names are compared, not the entry records: records have no reliable
  /// identity.
  static bool _sameOrder(
    List<({String name, List<String> lines})> a,
    List<({String name, List<String> lines})> b,
  ) {
    for (var i = 0; i < a.length; i++) {
      if (a[i].name != b[i].name) {
        return false;
      }
    }
    return true;
  }

  /// Whether [line] holds YAML content, not only blanks or a comment.
  static bool _isEntryContent(String line) {
    final trimmed = line.trim();
    return trimmed.isNotEmpty && !trimmed.startsWith('#');
  }

  /// Number of whitespace characters [line] starts with.
  static int _indentOf(String line) => line.length - line.trimLeft().length;

  /// Space or tab at the start of a line.
  static final RegExp _whitespace = RegExp(r'\s');
}
