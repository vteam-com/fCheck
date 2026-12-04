import 'package:fcheck/fcheck.dart';
import 'package:test/test.dart';

void main() {
  group('folderLayersOf', () {
    test('an empty graph has no folder', () {
      final layers = folderLayersOf({});

      expect(layers.root, isNull);
      expect(layers.dependencies, isEmpty);
    });

    test('ranks sibling folders by the folders they depend on', () {
      final layers = folderLayersOf({
        'lib/views/home.dart': ['lib/widgets/card.dart'],
        'lib/widgets/card.dart': ['lib/models/score.dart'],
        'lib/models/score.dart': [],
      });

      final root = layers.root!;
      expect(root.path, '.');
      expect(root.directory, 'lib');
      expect(root.children.map((folder) => folder.path), [
        'views',
        'widgets',
        'models',
      ]);
      expect(root.children.first.directory, 'lib/views');
      expect(root.children.map((folder) => folder.level), [0, 1, 2]);
      expect(root.children.first.files, ['lib/views/home.dart']);
      expect(
        layers.dependencies.map((edge) => '${edge.source}->${edge.target}'),
        ['views->widgets', 'widgets->models'],
      );
      final viewsToWidgets = layers.dependencies.first;
      expect(viewsToWidgets.isUpward, isFalse);
      expect(viewsToWidgets.isInCycle, isFalse);
      expect(viewsToWidgets.imports.single.sourceFile, 'lib/views/home.dart');
      expect(viewsToWidgets.imports.single.targetFile, 'lib/widgets/card.dart');
    });

    test('rolls a dependency between nested folders up to siblings', () {
      final layers = folderLayersOf({
        'lib/ui/views/home.dart': ['lib/data/models/score.dart'],
        'lib/data/models/score.dart': [],
      });

      final edge = layers.dependencies.single;
      expect('${edge.source}->${edge.target}', 'ui->data');
      expect(edge.imports.single.sourceFile, 'lib/ui/views/home.dart');
    });

    test('groups the loose files of a folder with sub folders first', () {
      final layers = folderLayersOf({
        'lib/main.dart': ['lib/views/home.dart'],
        'lib/views/home.dart': [],
      });

      final first = layers.root!.children.first;
      expect(first.isVirtual, isTrue);
      expect(first.files, ['lib/main.dart']);
      expect(first.directory, 'lib');
    });

    test('marks the folder cycles the Layers issues report', () {
      final graph = {
        'lib/widgets/card.dart': ['lib/panels/style.dart'],
        'lib/panels/style.dart': <String>[],
        'lib/panels/panel.dart': ['lib/widgets/card.dart'],
      };

      final layers = folderLayersOf(graph, issues: validateLayers(graph));

      expect(layers.dependencies, isNotEmpty);
      expect(layers.dependencies.every((edge) => edge.isInCycle), isTrue);
      expect(
        layers.root!.children.where((folder) => folder.isInCycle),
        isNotEmpty,
      );
    });

    test('marks the upward dependencies the Layers issues report', () {
      final graph = {
        'lib/a/x.dart': ['lib/b/y.dart'],
        'lib/a/z.dart': ['lib/c/w.dart'],
        'lib/c/w.dart': ['lib/b/y.dart'],
        'lib/b/y.dart': ['lib/c/v.dart'],
        'lib/c/v.dart': <String>[],
      };

      final layers = folderLayersOf(graph, issues: validateLayers(graph));

      final upward = layers.dependencies.where((edge) => edge.isUpward);
      expect(upward.map((edge) => '${edge.source}->${edge.target}'), ['c->b']);
      final import = upward.single.imports.single;
      expect(import.sourceFile, 'lib/c/w.dart');
      expect(import.targetFile, 'lib/b/y.dart');
      expect(import.isUpward, isTrue);
    });

    test('without issues, nothing is judged', () {
      final layers = folderLayersOf({
        'lib/widgets/card.dart': ['lib/panels/style.dart'],
        'lib/panels/style.dart': [],
        'lib/panels/panel.dart': ['lib/widgets/card.dart'],
      });

      expect(layers.dependencies.any((edge) => edge.isInCycle), isFalse);
    });
  });
}
