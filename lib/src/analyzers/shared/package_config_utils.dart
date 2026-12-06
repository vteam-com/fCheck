import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

const String _dartToolDirectoryName = '.dart_tool';
const String _packageConfigFileName = 'package_config.json';
const String _packagesKey = 'packages';
const String _nameKey = 'name';
const String _rootUriKey = 'rootUri';
const String _fileScheme = 'file';

/// Resolves the root directory of each package, by name, from the
/// `.dart_tool/package_config.json` of the project in [directory]; empty
/// when the project has not been resolved (`dart pub get`) or the file
/// can't be read.
///
/// The package config can contain both file URIs and relative root URIs, so
/// roots are resolved against the config file location before checking for a
/// readable package directory.
Map<String, Directory> readPackageRoots(Directory directory) {
  final packageConfigFile = File(
    p.join(directory.path, _dartToolDirectoryName, _packageConfigFileName),
  );
  if (!packageConfigFile.existsSync()) {
    return const <String, Directory>{};
  }

  try {
    final parsed = jsonDecode(packageConfigFile.readAsStringSync());
    if (parsed is! Map<String, dynamic>) {
      return const <String, Directory>{};
    }

    final packages = parsed[_packagesKey];
    if (packages is! List<dynamic>) {
      return const <String, Directory>{};
    }

    final packageConfigDirectoryUri = packageConfigFile.parent.uri;
    final packageRootsByName = <String, Directory>{};
    for (final packageEntry in packages) {
      if (packageEntry is! Map<String, dynamic>) {
        continue;
      }
      final packageName = packageEntry[_nameKey];
      final rootUri = packageEntry[_rootUriKey];
      if (packageName is! String || packageName.trim().isEmpty) {
        continue;
      }
      if (rootUri is! String || rootUri.trim().isEmpty) {
        continue;
      }

      final resolvedRootUri = packageConfigDirectoryUri.resolve(rootUri);
      if (resolvedRootUri.scheme != _fileScheme) {
        continue;
      }

      final packageRoot = Directory.fromUri(resolvedRootUri);
      if (!packageRoot.existsSync()) {
        continue;
      }
      packageRootsByName[packageName] = packageRoot;
    }
    return packageRootsByName;
  } catch (_) {
    return const <String, Directory>{};
  }
}
