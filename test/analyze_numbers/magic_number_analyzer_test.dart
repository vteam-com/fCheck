import 'dart:io';

import 'package:analyzer/dart/analysis/features.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:fcheck/src/analyzer_runner/analysis_file_context.dart';
import 'package:fcheck/src/analyzers/magic_numbers/magic_number_delegate.dart';

import 'package:fcheck/src/analyzers/magic_numbers/magic_number_issue.dart';
import 'package:fcheck/src/input_output/file_utils.dart';
import 'package:fcheck/src/input_output/number_format_utils.dart';
import 'package:test/test.dart';

AnalysisFileContext _contextForFile(File file) {
  final content = file.readAsStringSync();
  final parseResult = parseString(
    content: content,
    featureSet: FeatureSet.latestLanguageVersion(),
  );
  return AnalysisFileContext(
    file: file,
    content: content,
    parseResult: parseResult,
    lines: content.split('\n'),
    compilationUnit: parseResult.unit,
    hasParseErrors: parseResult.errors.isNotEmpty,
  );
}

List<MagicNumberIssue> _analyzeFile(MagicNumberDelegate delegate, File file) {
  final context = _contextForFile(file);
  return delegate.analyzeFileWithContext(context);
}

List<MagicNumberIssue> _analyzeDirectory(
  MagicNumberDelegate delegate,
  Directory directory,
) {
  final issues = <MagicNumberIssue>[];
  final dartFiles = FileUtils.listDartFiles(directory);
  for (final file in dartFiles) {
    issues.addAll(_analyzeFile(delegate, file));
  }
  return issues;
}

void main() {
  group('MagicNumberDelegate', () {
    late MagicNumberDelegate delegate;
    late Directory tempDir;

    setUp(() {
      delegate = MagicNumberDelegate();
      tempDir = Directory.systemTemp.createTempSync('fcheck_magic_numbers_');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('returns empty list for empty file', () {
      final file = File('${tempDir.path}/empty.dart')..writeAsStringSync('');
      final issues = _analyzeFile(delegate, file);
      expect(issues, isEmpty);
    });

    test('detects simple magic numbers', () {
      final file = File('${tempDir.path}/simple.dart')
        ..writeAsStringSync('''
void main() {
  print(42);
  print(0);
}
''');

      final issues = _analyzeFile(delegate, file);

      expect(issues.length, equals(1));
      expect(issues[0].value, equals('42'));
      expect(issues[0].lineNumber, equals(2));
    });

    test('skips const declarations', () {
      final file = File('${tempDir.path}/const.dart')
        ..writeAsStringSync('''
const int maxAttempts = 3;

void main() {
  print("ready");
}
''');

      final issues = _analyzeFile(delegate, file);
      expect(issues, isEmpty);
    });

    test('detects magic numbers in const constructor arguments', () {
      final file = File('${tempDir.path}/const_constructor.dart')
        ..writeAsStringSync('''
class WidgetLike {
  const WidgetLike({required this.size});
  final int size;
}

void main() {
  print(const WidgetLike(size: 20));
}
''');

      final issues = _analyzeFile(delegate, file);
      expect(issues.length, equals(1));
      expect(issues[0].value, equals('20'));
    });

    test('skips ignored literal values', () {
      final file = File('${tempDir.path}/ignored.dart')
        ..writeAsStringSync('''
void main() {
  print(0);
  print(1);
  print(-1);
  print(2);
}
''');

      final issues = _analyzeFile(delegate, file);
      expect(issues.length, equals(1));
      expect(issues[0].value, equals('2'));
    });

    test('skips annotation arguments', () {
      final file = File('${tempDir.path}/annotation.dart')
        ..writeAsStringSync('''
@Deprecated(1)
void main() {}
''');

      final issues = _analyzeFile(delegate, file);
      expect(issues, isEmpty);
    });

    test('skips sample numbers in @Preview declarations', () {
      final file = File('${tempDir.path}/preview.dart')
        ..writeAsStringSync('''
class Swatch {
  Swatch(this.color);

  @Preview(name: 'Swatch')
  Swatch.sample() : color = 0xFF2196F3;

  final int color;

  @Preview(name: 'Swatch')
  static Swatch preview() => Swatch(0xFF4CAF50);

  int shade() => color + 42;
}

@Preview(name: 'Swatch')
Swatch swatchPreview() => Swatch(0xFFF44336);

@ui.Preview(name: 'Prefixed')
Swatch prefixedPreview() => Swatch(0xFF9C27B0);
''');

      final issues = _analyzeFile(delegate, file);
      expect(issues.map((issue) => issue.value), equals(['42']));
    });

    test('analyzes directory contents', () {
      File('${tempDir.path}/file1.dart')
          .writeAsStringSync('void main() => print(8);');
      File('${tempDir.path}/file2.dart')
          .writeAsStringSync('void main() => print(9);');
      File('${tempDir.path}/README.txt')
          .writeAsStringSync('This is not a Dart file.');

      final issues = _analyzeDirectory(delegate, tempDir);

      expect(issues.length, equals(2));
      expect(issues.map((issue) => issue.value), contains('8'));
      expect(issues.map((issue) => issue.value), contains('9'));
    });

    test('skips static const declarations regardless of name length', () {
      final file = File('${tempDir.path}/static_const.dart')
        ..writeAsStringSync('''
        class MyClass {
          static const X = 100;
          static const Y = 40.0;
        }
      ''');
      final issues = _analyzeFile(delegate, file);
      expect(issues, isEmpty);
    });

    test('skips final numeric declarations regardless of name length', () {
      final file = File('${tempDir.path}/final_numeric.dart')
        ..writeAsStringSync('''
        class MyClass {
          final int x = 42;
          final double y = 3.14;
          final num z = 100;
        }
      ''');
      final issues = _analyzeFile(delegate, file);
      expect(issues, isEmpty);
    });
  });

  group('formatCount', () {
    test('formats small numbers without separators', () {
      expect(formatCount(0), equals('0'));
      expect(formatCount(999), equals('999'));
    });

    test('formats large numbers with separators', () {
      expect(formatCount(1000), equals('1,000'));
      expect(formatCount(1234567), equals('1,234,567'));
    });

    test('formats negative numbers with separators', () {
      expect(formatCount(-1234), equals('-1,234'));
    });
  });
}
