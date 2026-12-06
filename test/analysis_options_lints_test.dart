import 'dart:convert';
import 'dart:io';

import 'package:fcheck/src/analyzers/shared/analysis_options_lints.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _rule = 'sort_pub_dependencies';

void main() {
  late Directory project;

  setUp(() => project = Directory.systemTemp.createTempSync('fcheck_lints_'));
  tearDown(() => project.deleteSync(recursive: true));

  /// Writes [text] to [relativePath] under the project.
  void write(String relativePath, String text) =>
      File(p.join(project.path, relativePath))
        ..createSync(recursive: true)
        ..writeAsStringSync(text);

  bool enabled() => AnalysisOptionsLints.isEnabled(project, _rule);

  test('off without analysis options', () {
    expect(enabled(), isFalse);
  });

  test('on when listed, or set to true', () {
    write('analysis_options.yaml', 'linter:\n  rules:\n    - $_rule\n');
    expect(enabled(), isTrue);

    write('analysis_options.yaml', 'linter:\n  rules:\n    $_rule: true\n');
    expect(enabled(), isTrue);
  });

  test('off when other rules are listed', () {
    write('analysis_options.yaml', 'linter:\n  rules:\n    - avoid_print\n');
    expect(enabled(), isFalse);
  });

  test('a local include turns it on, the including file off', () {
    write('lints/base.yaml', 'linter:\n  rules:\n    - $_rule\n');
    write('analysis_options.yaml', 'include: lints/base.yaml\n');
    expect(enabled(), isTrue);

    write(
      'analysis_options.yaml',
      'include: [lints/base.yaml]\nlinter:\n  rules:\n    $_rule: false\n',
    );
    expect(enabled(), isFalse);
  });

  test('a package include resolves through the package config', () {
    write(
      'lint_set/lib/analysis_options.yaml',
      'linter:\n  rules:\n    - $_rule\n',
    );
    write(
      '.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {'name': 'lint_set', 'rootUri': '../lint_set'},
        ],
      }),
    );
    write(
      'analysis_options.yaml',
      'include: package:lint_set/analysis_options.yaml\n',
    );
    expect(enabled(), isTrue);
  });

  test('an unresolved package include or a cycle reads as off', () {
    write('analysis_options.yaml', 'include: package:missing/x.yaml\n');
    expect(enabled(), isFalse);

    write('a.yaml', 'include: analysis_options.yaml\n');
    write('analysis_options.yaml', 'include: a.yaml\n');
    expect(enabled(), isFalse);
  });
}
