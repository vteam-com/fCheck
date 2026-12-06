import 'dart:io';

import 'package:fcheck/fcheck.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A pubspec whose dependencies and dev dependencies are out of order,
/// with comments above entries, nested entries, blank lines and a comment
/// closing a section.
const String _unsorted = '''
name: demo

dependencies:
  flutter:
    sdk: flutter
  # Pinned by the SDK
  material_color_utilities: 0.13.0
  yaml: 3.1.4
  list_english_words: ^0.2.0

dev_dependencies:

  flutter_test:
    sdk: flutter

  coverage: 1.16.2
  # Lints
  flutter_lints: ^6.0.0 # recommended

# The Flutter section
flutter:
  uses-material-design: true
''';

/// [_unsorted] sorted: the blank line under `dev_dependencies:` stays, the
/// one between its entries is dropped.
const String _sorted = '''
name: demo

dependencies:
  flutter:
    sdk: flutter
  list_english_words: ^0.2.0
  # Pinned by the SDK
  material_color_utilities: 0.13.0
  yaml: 3.1.4

dev_dependencies:

  coverage: 1.16.2
  # Lints
  flutter_lints: ^6.0.0 # recommended
  flutter_test:
    sdk: flutter

# The Flutter section
flutter:
  uses-material-design: true
''';

void main() {
  group('PubspecDependencySorter.sort', () {
    test('orders each section by package name, comments kept', () {
      expect(PubspecDependencySorter.sort(_unsorted), _sorted);
    });

    test('leaves a sorted pubspec alone', () {
      expect(PubspecDependencySorter.sort(_sorted), isNull);
      expect(PubspecDependencySorter.sort('name: demo\n'), isNull);
      expect(
        PubspecDependencySorter.sort('name: demo\ndependencies: {}\n'),
        isNull,
      );
    });

    test('sorts dependency overrides too', () {
      expect(
        PubspecDependencySorter.sort(
          'dependency_overrides:\n  b:\n    path: ../b\n  a: 1.0.0\n',
        ),
        'dependency_overrides:\n  a: 1.0.0\n  b:\n    path: ../b\n',
      );
    });

    test('moves a blank line closing a section back to its end', () {
      expect(
        PubspecDependencySorter.sort(
          'dependencies:\n'
          '  a: 1\n'
          '  c: 1\n'
          '\n'
          '  b: 1\n'
          'dev_dependencies:\n'
          '  d: 1\n',
        ),
        'dependencies:\n'
        '  a: 1\n'
        '  b: 1\n'
        '  c: 1\n'
        '\n'
        'dev_dependencies:\n'
        '  d: 1\n',
      );
    });

    test('drops blank lines between reordered entries', () {
      expect(
        PubspecDependencySorter.sort(
          'dependencies:\n'
          '  b: 1\n'
          '\n'
          '  a: 1\n'
          '  c: 1\n',
        ),
        'dependencies:\n  a: 1\n  b: 1\n  c: 1\n',
      );
    });

    test('keeps CRLF line breaks when the last line has none', () {
      expect(
        PubspecDependencySorter.sort(
          'name: x\r\ndependencies:\r\n  b: ^1.0.0\r\n  a: ^1.0.0',
        ),
        'name: x\r\ndependencies:\r\n  a: ^1.0.0\r\n  b: ^1.0.0',
      );
      expect(
        PubspecDependencySorter.sort(
          'dependencies:\r\n  b: ^1.0.0\r\n  a: ^1.0.0\r\n',
        ),
        'dependencies:\r\n  a: ^1.0.0\r\n  b: ^1.0.0\r\n',
      );
    });

    test('keeps a comment indented under an entry with that entry', () {
      expect(
        PubspecDependencySorter.sort(
          'dependencies:\n'
          '  flutter:\n'
          '    sdk: flutter\n'
          '    # note on flutter\n'
          '  b: 1\n'
          '  # note on a\n'
          '  a: 1\n',
        ),
        'dependencies:\n'
        '  # note on a\n'
        '  a: 1\n'
        '  b: 1\n'
        '  flutter:\n'
        '    sdk: flutter\n'
        '    # note on flutter\n',
      );
    });

    test('sorts quoted package names without their quotes', () {
      expect(
        PubspecDependencySorter.sort('dependencies:\n  "b": 1\n  a: 1\n'),
        'dependencies:\n  a: 1\n  "b": 1\n',
      );
      expect(
        PubspecDependencySorter.sort("dependencies:\n  a: 1\n  'b': 1\n"),
        isNull,
      );
    });
  });

  group('AnalyzeFolder', () {
    late Directory project;
    late File pubspec;

    setUp(() {
      project = Directory.systemTemp.createTempSync('fcheck_pubspec_sort_');
      pubspec = File(p.join(project.path, PubspecDependencySorter.fileName))
        ..writeAsStringSync(_unsorted);
      File(p.join(project.path, 'lib', 'main.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync('void main() {}\n');
    });
    tearDown(() => project.deleteSync(recursive: true));

    /// Has the project's analysis options turn the sorting lint on.
    void lintPubspec() => File(p.join(project.path, 'analysis_options.yaml'))
        .writeAsStringSync(
          'linter:\n  rules:\n    - ${PubspecDependencySorter.lintRule}\n',
        );

    test('sorts the pubspec dependencies with fix when linted', () {
      lintPubspec();

      final metrics = AnalyzeFolder(project, fix: true).analyze();

      expect(pubspec.readAsStringSync(), _sorted);
      expect(metrics.pubspecDependenciesSorted, isTrue);
    });

    test('leaves a pubspec the project does not lint as it is', () {
      final metrics = AnalyzeFolder(project, fix: true).analyze();

      expect(pubspec.readAsStringSync(), _unsorted);
      expect(metrics.pubspecDependenciesSorted, isFalse);
    });

    test('sortFile leaves a sorted pubspec unwritten', () {
      pubspec.writeAsStringSync(_sorted);

      expect(PubspecDependencySorter.sortFile(pubspec), isFalse);
      expect(pubspec.readAsStringSync(), _sorted);
    });

    test('fix analyzes a project whose pubspec is not UTF-8', () {
      const latin1Byte = 0xE9;
      lintPubspec();
      pubspec.writeAsBytesSync([
        ...'# caf'.codeUnits,
        latin1Byte,
        ...'\n$_unsorted'.codeUnits,
      ]);

      expect(PubspecDependencySorter.sortFile(pubspec), isFalse);
      expect(
        () => AnalyzeFolder(project, fix: true).analyze(),
        returnsNormally,
      );
    });

    test('leaves the pubspec as it is without fix', () {
      lintPubspec();

      AnalyzeFolder(project).analyze();

      expect(pubspec.readAsStringSync(), _unsorted);
    });
  });
}
