import 'dart:io';

import 'package:fcheck/fcheck.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final _ansiPattern = RegExp(r'\x1B\[[0-9;]*m');

String _normalizeAnsi(String value) => value.replaceAll(_ansiPattern, '');

/// Minimal pubspec content for a temp project named [name].
String _pubspec(String name) => 'name: $name\nversion: 0.0.1\n';

/// Writes [files] (paths relative to a new temp project folder, pubspec
/// included) and returns its analysis. The folder is deleted at teardown.
ProjectMetrics _analyzeProject(
  Map<String, String> files, {
  bool analyzeRelativePath = false,
}) {
  final projectDir = Directory.systemTemp.createTempSync('fcheck_dead_code');
  addTearDown(() => projectDir.deleteSync(recursive: true));
  for (final MapEntry(key: path, value: content) in files.entries) {
    File(p.join(projectDir.path, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }
  final Directory target = analyzeRelativePath
      ? Directory(p.relative(projectDir.path, from: Directory.current.path))
      : projectDir;
  return AnalyzeFolder(target).analyze();
}

/// Dead function issues as `owner.name` (owner empty for top-level).
List<String> _deadFunctionNames(ProjectMetrics metrics) => metrics
    .deadCodeIssues
    .where((issue) => issue.type == DeadCodeIssueType.deadFunction)
    .map((issue) => '${issue.owner ?? ''}.${issue.name}')
    .toList();

void main() {
  group('DeadCodeIssue', () {
    test('typeLabel maps all enum values', () {
      expect(
        DeadCodeIssue(
          type: DeadCodeIssueType.deadFile,
          filePath: 'lib/a.dart',
          name: 'a.dart',
        ).typeLabel,
        equals('dead file'),
      );
      expect(
        DeadCodeIssue(
          type: DeadCodeIssueType.deadClass,
          filePath: 'lib/a.dart',
          name: 'A',
        ).typeLabel,
        equals('dead class'),
      );
      expect(
        DeadCodeIssue(
          type: DeadCodeIssueType.deadFunction,
          filePath: 'lib/a.dart',
          name: 'foo',
        ).typeLabel,
        equals('dead function'),
      );
      expect(
        DeadCodeIssue(
          type: DeadCodeIssueType.unusedVariable,
          filePath: 'lib/a.dart',
          name: 'x',
        ).typeLabel,
        equals('unused variable'),
      );
    });

    test('toString uses line number and owner when provided', () {
      final issue = DeadCodeIssue(
        type: DeadCodeIssueType.unusedVariable,
        filePath: 'lib/main.dart',
        lineNumber: 8,
        name: '',
        owner: 'build',
      );

      expect(
        _normalizeAnsi(issue.toString()),
        equals('lib/main.dart:8: unused variable in build'),
      );
    });

    test('toString falls back to file path when line is null or zero', () {
      final withNullLine = DeadCodeIssue(
        type: DeadCodeIssueType.deadFile,
        filePath: 'lib/a.dart',
        name: 'a.dart',
      );
      final withZeroLine = DeadCodeIssue(
        type: DeadCodeIssueType.deadFile,
        filePath: 'lib/b.dart',
        lineNumber: 0,
        name: 'b.dart',
      );

      expect(
        _normalizeAnsi(withNullLine.toString()),
        startsWith('lib/a.dart:'),
      );
      expect(
        _normalizeAnsi(withZeroLine.toString()),
        startsWith('lib/b.dart:'),
      );
      expect(
        _normalizeAnsi(withZeroLine.toString()),
        equals('lib/b.dart: dead file b.dart'),
      );
    });

    test('toString formats function/class/variable names consistently', () {
      final deadFunction = DeadCodeIssue(
        type: DeadCodeIssueType.deadFunction,
        filePath: 'lib/f.dart',
        lineNumber: 12,
        name: 'unusedFn',
      );
      final deadClass = DeadCodeIssue(
        type: DeadCodeIssueType.deadClass,
        filePath: 'lib/c.dart',
        name: 'UnusedClass',
      );
      final unusedVariable = DeadCodeIssue(
        type: DeadCodeIssueType.unusedVariable,
        filePath: 'lib/v.dart',
        name: 'value',
      );
      final deadFile = DeadCodeIssue(
        type: DeadCodeIssueType.deadFile,
        filePath: 'lib/d.dart',
        name: 'd.dart',
      );

      expect(
        _normalizeAnsi(deadFunction.toString()),
        contains('dead function "unusedFn(...)"'),
      );
      expect(
        _normalizeAnsi(deadClass.toString()),
        contains('dead class "UnusedClass"'),
      );
      expect(
        _normalizeAnsi(unusedVariable.toString()),
        contains('unused variable "value"'),
      );
      expect(_normalizeAnsi(deadFile.toString()), contains('dead file d.dart'));
    });

    test('toJson includes all expected fields', () {
      final issue = DeadCodeIssue(
        type: DeadCodeIssueType.deadFunction,
        filePath: 'lib/main.dart',
        lineNumber: 42,
        name: 'unusedFn',
        owner: 'MyClass',
      );

      expect(
        issue.toJson(),
        equals({
          'type': 'deadFunction',
          'filePath': 'lib/main.dart',
          'lineNumber': 42,
          'name': 'unusedFn',
          'owner': 'MyClass',
        }),
      );
    });

    test('format normalizes duplicated path prefixes', () {
      final issue = DeadCodeIssue(
        type: DeadCodeIssueType.unusedVariable,
        filePath: 'lib/a.dart:lib/a.dart',
        name: 'value',
      );

      expect(
        _normalizeAnsi(issue.format()),
        equals('lib/a.dart: unused variable "value"'),
      );
    });
  });

  group('Dead code analysis', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('fcheck_dead_code_test');
      File(p.join(tempDir.path, 'pubspec.yaml')).writeAsStringSync('''
name: sample
version: 0.0.1
''');

      final libDir = Directory(p.join(tempDir.path, 'lib'));
      libDir.createSync(recursive: true);

      File(p.join(libDir.path, 'main.dart')).writeAsStringSync('''
import 'a.dart';
import 'artifact.dart';
import 'methods.dart';
import 'ignored_usage.dart';
import 'operators.dart';

void main() {
  final a = A();
  a.toString();
  final box = Box<int>();
  box.toString();
  final util = Util();
  util.usedMethod();
  useIgnoredCaller();
  final math = MathBox(10);
  final other = MathBox(2);
  math + other;
  math - other;
  math.value = 5;
  math.value.toString();
  final artifact = Artifact();
  final text = 'Artifact \${artifact.matchingCharacterDescription}';
  text.toString();
}
''');

      File(p.join(libDir.path, 'a.dart')).writeAsStringSync('''
class A {}

class Box<T> {}
''');

      File(p.join(libDir.path, 'b.dart')).writeAsStringSync('''
class B {}

void unused() {}
''');

      File(p.join(libDir.path, 'vars.dart')).writeAsStringSync('''
void doStuff() {
  var x = 1;
}
''');

      File(p.join(libDir.path, 'override.dart')).writeAsStringSync('''
class BuildContext {}

abstract class WidgetBase {
  void build(BuildContext context);
}

class GameWidget extends WidgetBase {
  @override
  void build(BuildContext context) {}
}
''');

      File(p.join(libDir.path, 'methods.dart')).writeAsStringSync('''
class Util {
  void usedMethod() {}

  void unusedMethod() {}

  void ignoredUnusedMethod() {} // ignore: fcheck_dead_code

  static void staticUsedFromIgnoredFile() {}
}
''');

      File(p.join(libDir.path, 'ignored_usage.dart')).writeAsStringSync('''
// ignore: fcheck_dead_code
import 'methods.dart';

void useIgnoredCaller() {
  Util.staticUsedFromIgnoredFile();
}
''');

      File(p.join(libDir.path, 'operators.dart')).writeAsStringSync('''
class MathBox {
  MathBox(this._value);

  int _value;

  int get value => _value;

  set value(int next) {
    _value = next;
  }

  MathBox operator +(MathBox other) {
    return MathBox(_value + other._value);
  }

  MathBox operator -(MathBox other) {
    return MathBox(_value - other._value);
  }
}
''');

      File(p.join(libDir.path, 'artifact.dart')).writeAsStringSync('''
class Artifact {
  String get matchingCharacterDescription => 'A';
}
''');

      File(p.join(libDir.path, 'preview.dart')).writeAsStringSync('''
class Widget {}

class Preview {
  const Preview();
}

@Preview()
Widget previewCard() {
  return Widget();
}

class PreviewHost {
  @ui.Preview()
  Widget previewMethod() {
    return Widget();
  }
}
''');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('reports dead files, classes, functions, and unused variables', () {
      final metrics = AnalyzeFolder(tempDir).analyze();
      final issues = metrics.deadCodeIssues;

      final deadFiles = issues
          .where((i) => i.type == DeadCodeIssueType.deadFile)
          .map((i) => i.filePath)
          .toList();

      expect(deadFiles, contains('lib/b.dart'));
      expect(deadFiles, contains('lib/vars.dart'));

      expect(
        issues.where(
          (i) => i.type == DeadCodeIssueType.deadClass && i.name == 'B',
        ),
        isNotEmpty,
      );

      expect(
        issues.where(
          (i) => i.type == DeadCodeIssueType.deadFunction && i.name == 'unused',
        ),
        isNotEmpty,
      );

      expect(
        issues.where(
          (i) =>
              i.type == DeadCodeIssueType.deadFunction &&
              i.name == 'unusedMethod' &&
              i.owner == 'Util',
        ),
        isNotEmpty,
      );

      expect(
        issues.where(
          (i) =>
              i.type == DeadCodeIssueType.deadFunction &&
              i.name == 'ignoredUnusedMethod' &&
              i.owner == 'Util',
        ),
        isEmpty,
      );

      expect(
        issues.where(
          (i) =>
              i.type == DeadCodeIssueType.deadFunction &&
              i.name == 'staticUsedFromIgnoredFile' &&
              i.owner == 'Util',
        ),
        isEmpty,
      );

      expect(
        issues.where(
          (i) =>
              i.type == DeadCodeIssueType.deadFunction &&
              i.name == '+' &&
              i.owner == 'MathBox',
        ),
        isEmpty,
      );

      expect(
        issues.where(
          (i) =>
              i.type == DeadCodeIssueType.deadFunction &&
              i.name == '-' &&
              i.owner == 'MathBox',
        ),
        isEmpty,
      );

      expect(
        issues.where(
          (i) =>
              i.type == DeadCodeIssueType.deadFunction &&
              i.name == 'value' &&
              i.owner == 'MathBox',
        ),
        isEmpty,
      );

      expect(
        issues.where(
          (i) =>
              i.type == DeadCodeIssueType.deadFunction &&
              i.name == 'matchingCharacterDescription' &&
              i.owner == 'Artifact',
        ),
        isEmpty,
      );

      expect(
        issues.where(
          (i) =>
              i.type == DeadCodeIssueType.deadFunction &&
              i.name == 'previewCard',
        ),
        isEmpty,
      );

      expect(
        issues.where(
          (i) =>
              i.type == DeadCodeIssueType.deadFunction &&
              i.name == 'previewMethod' &&
              i.owner == 'PreviewHost',
        ),
        isEmpty,
      );

      expect(
        issues.where(
          (i) => i.type == DeadCodeIssueType.unusedVariable && i.name == 'x',
        ),
        isNotEmpty,
      );

      expect(
        issues.where(
          (i) =>
              i.type == DeadCodeIssueType.unusedVariable && i.name == 'context',
        ),
        isEmpty,
      );

      expect(
        issues.where(
          (i) => i.type == DeadCodeIssueType.deadClass && i.name == 'A',
        ),
        isEmpty,
      );

      expect(
        issues.where(
          (i) => i.type == DeadCodeIssueType.deadClass && i.name == 'Box',
        ),
        isEmpty,
      );
    });

    test(
      'does not report public lib methods as dead in package mode without main',
      () {
        final metrics = _analyzeProject(<String, String>{
          'pubspec.yaml': '''
name: sample_flutter_package
version: 0.0.1
dependencies:
  flutter:
    sdk: flutter
''',
          'lib/sample_flutter_package.dart': '''
export 'artifact.dart';
''',
          'lib/artifact.dart': '''
class Artifact {
  String get matchingCharacterDescription => 'A';
}
''',
        }, analyzeRelativePath: true);

        expect(
          _deadFunctionNames(metrics),
          isNot(contains('Artifact.matchingCharacterDescription')),
        );
      },
    );

    test('does not report function used in string interpolation as dead', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_string_interpolation'),
        'main.dart': '''
String banana() {
  return 'yellow';
}

void main() {
  print("Color of banana is \${banana()}");
}
''',
      });

      expect(_deadFunctionNames(metrics), isNot(contains('.banana')));
    });

    test('does not report parameter names of function types', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_function_type'),
        'main.dart': '''
bool check(String text, bool Function(String name) isTaken) {
  return isTaken(text);
}

void apply(String text, void callback(int count)) {
  callback(text.length);
}

void main() {
  print(check('a', (value) => value.isEmpty));
  apply('b', print);
}
''',
      });

      expect(
        metrics.unusedVariableIssues.map((issue) => issue.name),
        isNot(anyOf(contains('name'), contains('count'))),
      );
    });

    test('keeps imports reachable from files with parse diagnostics', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_parse_diagnostics'),
        'lib/main.dart': '''
import 'intermediate.dart';

void main() {
  callFromMain();
}
''',
        'lib/intermediate.dart': '''
import 'used.dart';

void callFromMain() {
  reachable();
}

void parserBroken() {
  final final value = 1;
  value.toString();
}
''',
        'lib/used.dart': '''
void reachable() {}
''',
      });

      expect(
        metrics.deadCodeIssues.where(
          (issue) =>
              issue.type == DeadCodeIssueType.deadFile &&
              issue.filePath == p.join('lib', 'used.dart'),
        ),
        isEmpty,
      );
    });

    test('does not count self-references as usages', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_self_reference'),
        'lib/main.dart': '''
import 'utils.dart' as utils;

class Service {
  int shiftedYear(int years) {
    return utils.shiftedYear(years);
  }

  int countDown(int n) => n == 0 ? 0 : countDown(n - 1);

  int liveWrapper() => utils.liveWrapper();
}

abstract class Base {
  void close();
}

class Resource {
  void close() {}
}

class Holder extends Base {
  final Resource resource = Resource();

  @override
  void close() {
    resource.close();
  }
}

void main() {
  Service().liveWrapper();
  Holder();
}
''',
        'lib/utils.dart': '''
int shiftedYear(int years) => years;

int liveWrapper() => 1;
''',
      });
      final deadNames = _deadFunctionNames(metrics);

      expect(
        deadNames,
        containsAll(<String>[
          'Service.shiftedYear',
          '.shiftedYear',
          'Service.countDown',
        ]),
      );
      expect(
        deadNames,
        isNot(
          anyOf(
            contains('Service.liveWrapper'),
            contains('.liveWrapper'),
            contains('Resource.close'),
          ),
        ),
      );
    });

    test('ignores nested main functions as entry points', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_nested_main'),
        'lib/sample_nested_main.dart': '''
void publicApi() {}

void setup() {
  void main() {}
  main();
}
''',
      });

      expect(_deadFunctionNames(metrics), isNot(contains('.publicApi')));
    });

    test('keeps self-references of methods a framework may call', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_framework_calls'),
        'lib/main.dart': '''
abstract class Widget {}

abstract class StatelessWidget extends Widget {
  Widget build();
}

class Home extends StatelessWidget {
  Widget build() => Body();
}

class Body extends Widget {}

class Base {}

class Controller {
  void dispose() {}
}

class Repo {
  void close() {}
}

class Screen extends Base {
  final Controller controller = Controller();
  final Repo repo = Repo();

  void dispose() {
    controller.dispose();
  }

  void close() {
    repo.close();
  }
}

mixin Disposing {
  final Controller other = Controller();

  void dispose() {
    other.dispose();
  }
}

class Tag {
  Map<String, Object> toJson() => <String, Object>{};
}

class Inner {
  String toString() => 'inner';
}

class Plain {
  final Tag tag = Tag();
  final Inner inner = Inner();

  String toString() => inner.toString();

  int get hashCode => inner.hashCode;

  Map<String, Object> toJson() => <String, Object>{'tag': tag.toJson()};
}

class Person implements Comparable<Person> {
  Person(this.name);

  final String name;

  int compareTo(Person other) => name.compareTo(other.name);
}

class WrappedIterator implements Iterator<int> {
  WrappedIterator(this._inner);

  final Iterator<int> _inner;

  bool moveNext() => _inner.moveNext();

  int get current => _inner.current;
}

class Items {
  final List<int> _items = <int>[];

  int operator [](int index) => _items[index];
}

class Helper {
  static int make() => 1;
}

class Factory extends Base {
  static int make() => Helper.make();
}

void main() {
  print(<Object>[
    Home(),
    Screen(),
    Plain(),
    <Person>[Person('a')]..sort(),
    WrappedIterator(<int>[].iterator),
    Items(),
    Factory(),
  ]);
}
''',
      });
      final deadNames = _deadFunctionNames(metrics);

      expect(
        deadNames,
        containsAll(<String>['Items.[]', 'Factory.make', 'Helper.make']),
      );
      expect(
        deadNames,
        isNot(
          anyOf(<Matcher>[
            contains('Controller.dispose'),
            contains('Repo.close'),
            contains('Tag.toJson'),
            contains('Inner.toString'),
            contains('Person.compareTo'),
            contains('WrappedIterator.moveNext'),
            contains('WrappedIterator.current'),
          ]),
        ),
      );
    });

    test('counts self-references inside public API files', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_barrel'),
        'lib/sample_barrel.dart': '''
import 'src/runner.dart';

export 'src/api.dart';

part 'src/part.dart';
''',
        'lib/src/part.dart': '''
part of '../sample_barrel.dart';

class InPart {
  final Runner runner = Runner();

  void run() => runner.run();
}
''',
        'lib/src/runner.dart': '''
class Runner {
  void run() {}
}
''',
        'lib/src/api.dart': '''
import 'impl.dart';

class Api {
  final Impl _impl = Impl();

  int parse(String source) => _impl.parse(source);
}
''',
        'lib/src/impl.dart': '''
class Impl {
  int parse(String source) => source.length;

  int unusedHelper() => 0;
}
''',
      });
      final deadNames = _deadFunctionNames(metrics);

      expect(deadNames, contains('Impl.unusedHelper'));
      expect(
        deadNames,
        isNot(anyOf(contains('Impl.parse'), contains('Runner.run'))),
      );
    });

    test('records pattern fields and symbols, skips entry points', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_usage_paths'),
        'lib/main.dart': '''
import 'dart:core' as core;
import 'dart:core';

class Pt {
  int get x => 1;

  int get y => 2;

  int get viaSymbol => 3;
}

@pragma('vm:entry-point')
void callbackDispatcher() {}

@core.pragma('vm:entry-point')
void prefixedCallback() {}

@pragma('vm:entry-point')
class NativeBridge {
  void onEvent() {}
}

void main() {
  final Object o = Pt();
  if (o case Pt(x: final a)) print(a);
  if (o case Pt(:final y)) print(y);
  print(#viaSymbol);
}
''',
      });
      final deadNames = metrics.deadCodeIssues
          .map((issue) => '${issue.owner ?? ''}.${issue.name}')
          .toList();

      expect(
        deadNames,
        isNot(
          anyOf(<Matcher>[
            contains('Pt.x'),
            contains('Pt.y'),
            contains('Pt.viaSymbol'),
            contains('.callbackDispatcher'),
            contains('.prefixedCallback'),
            contains('.NativeBridge'),
            contains('NativeBridge.onEvent'),
          ]),
        ),
      );
    });

    test('names classes with a primary constructor by their type name', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': '''
name: sample_primary
version: 0.0.1
environment:
  sdk: ^3.11.0
''',
        'lib/main.dart': '''
class Point(final int x) {}

class Unused(final int y) {}

void main() {
  print(Point(1).x);
}
''',
      });

      expect(
        metrics.deadCodeIssues
            .where((issue) => issue.type == DeadCodeIssueType.deadClass)
            .map((issue) => issue.name),
        <String>['Unused'],
      );
    });

    test('stays conservative where a framework or tool may call code', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_conservative'),
        'lib/main.dart': '''
class Preview {
  const Preview();
}

class PreviewedCard {
  @Preview()
  const PreviewedCard();
}

abstract class CustomPainter {
  void paint();
}

class Delegate {
  void paint() {}
}

class BasePainterImpl {
  final Delegate delegate = Delegate();

  void paint() => delegate.paint();
}

class MyPainter extends BasePainterImpl implements CustomPainter {}

class AliasBase {
  void walk(int n) {
    if (n > 0) walk(n - 1);
  }
}

mixin Marker {}

class Alias = AliasBase with Marker;

class TypedefBase {
  void walk2(int n) {
    if (n > 0) walk2(n - 1);
  }
}

typedef TypedefAlias = TypedefBase;

class ViaTypedef extends TypedefAlias {}

class Constrained {
  void walk3(int n) {
    if (n > 0) walk3(n - 1);
  }
}

mixin OnConstrained on Constrained {}

const kEntryPoint = 'vm:entry-point';

@pragma(kEntryPoint)
void onBackgroundMessage() {}

class Getters {
  int get rx => 1;
}

void main() {
  MyPainter();
  Alias();
  ViaTypedef();
  Getters();
  final (rx: value) = (rx: 1);
  print(value);
}
''',
      });
      final deadNames = metrics.deadCodeIssues
          .map((issue) => '${issue.owner ?? ''}.${issue.name}')
          .toList();

      expect(deadNames, contains('Getters.rx'));
      expect(
        deadNames,
        isNot(
          anyOf(<Matcher>[
            contains('.PreviewedCard'),
            contains('BasePainterImpl.paint'),
            contains('AliasBase.walk'),
            contains('TypedefBase.walk2'),
            contains('Constrained.walk3'),
            contains('Delegate.paint'),
            contains('.onBackgroundMessage'),
          ]),
        ),
      );
    });

    test('only counts live subtypes and extended aliases as supertypes', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_live_supertypes'),
        'lib/main.dart': '''
import 'a.dart';
import 'b.dart' as b;
import 'repo.dart';

void main() {
  print(<Object?>[Repo(), AliasedRepo(), S(), b.T()]);
  final OnlyTypeAlias? unused = null;
  print(unused);
}
''',
        'lib/repo.dart': '''
class Repo {
  void load(int n) {
    if (n > 0) load(n - 1);
  }
}

class AliasedRepo {
  void fetch(int n) {
    if (n > 0) fetch(n - 1);
  }
}

typedef OnlyTypeAlias = AliasedRepo;

class Base1 {
  void run1(int n) {
    if (n > 0) run1(n - 1);
  }
}

class Base2 {
  void run2(int n) {
    if (n > 0) run2(n - 1);
  }
}
''',
        'lib/legacy.dart': '''
import 'repo.dart';

class OldRepo extends Repo {}
''',
        'lib/a.dart': '''
import 'repo.dart';

typedef Alias = Base1;

class S extends Alias {}
''',
        'lib/b.dart': '''
import 'repo.dart';

typedef Alias = Base2;

class T extends Alias {}
''',
      });

      final deadNames = _deadFunctionNames(metrics);

      expect(
        deadNames,
        containsAll(<String>['Repo.load', 'AliasedRepo.fetch']),
      );
      expect(
        deadNames,
        isNot(anyOf(contains('Base1.run1'), contains('Base2.run2'))),
      );
    });

    test('treats part files of public libraries as public API', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_public_part'),
        'lib/sample_public_part.dart': '''
part 'src/impl.dart';
part 'sample_public_part.freezed.dart';

int _unusedInLibrary() => 1;

int _fact(int n) => n <= 1 ? 1 : n * _fact(n - 1);

class _Impl {
  void neverCalled() {}
}

class Exposed extends _Impl {}
''',
        'lib/src/impl.dart': '''
part of '../sample_public_part.dart';

class PublicFromPart {
  void api() {}

  void _unusedPrivateMethod() {}
}

void _unusedInPart() {}
''',
        'lib/sample_public_part.freezed.dart': '''
part of 'sample_public_part.dart';

void _generatedHelper() {}
''',
      });
      final deadNames = metrics.deadCodeIssues
          .map((issue) => issue.name)
          .toList();

      expect(
        deadNames,
        containsAll(<String>[
          '_unusedInLibrary',
          '_fact',
          '_unusedInPart',
          '_unusedPrivateMethod',
        ]),
      );
      expect(
        deadNames,
        isNot(
          anyOf(<Matcher>[
            contains('PublicFromPart'),
            contains('api'),
            contains('neverCalled'),
            contains('_generatedHelper'),
          ]),
        ),
      );
    });

    test('keeps self-references behind runtimeType and annotations', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_pragma_alias'),
        'lib/main.dart': '''
const vmEntryPoint = pragma('vm:entry-point');

@vmEntryPoint
void reschedule() => Future<void>(reschedule);

@visibleForTesting
void recurse() => recurse();

@JSExport()
class Api {
  int fib(int n) => n < 2 ? n : fib(n - 1) + fib(n - 2);
}

class Proxy {
  Proxy(this.target);

  final Object target;

  Type get runtimeType => target.runtimeType;
}

void main() => print(Proxy(1));
''',
      });
      final deadNames = metrics.deadCodeIssues
          .map((issue) => issue.name)
          .toList();

      expect(deadNames, contains('recurse'));
      expect(
        deadNames,
        isNot(
          anyOf(
            contains('reschedule'),
            contains('fib'),
            contains('runtimeType'),
          ),
        ),
      );
    });

    test('keeps private declarations of unreachable public files', () {
      final metrics = _analyzeProject(<String, String>{
        'pubspec.yaml': _pubspec('sample_unreachable'),
        'lib/sample_unreachable.dart': 'int add(int a) => a + 1;\n',
        'lib/sub/bar.dart': '''
class Bar {
  int go() => _helper();
}

int _helper() => 2;
''',
      });

      expect(
        metrics.deadCodeIssues.map((issue) => issue.name),
        isNot(contains('_helper')),
      );
    });
  });
}
