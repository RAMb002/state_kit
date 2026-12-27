import 'dart:convert';
import 'dart:io';

import '../src/public_api.dart';
import '../src/public_api_reader.dart';

/// Reads the public API of [packages] from [files], such as
/// `packages/kit/lib/kit.dart`.
///
/// Files in other folders than `packages` belong to packages of other people.
Future<Map<String, PublicApi>> readApis(
  Map<String, String> files, {
  required Set<String> packages,
}) async {
  final Directory root = Directory.systemTemp.createTempSync('api_');
  try {
    files.forEach((path, text) {
      File('${root.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
    });
    File('${root.path}/.dart_tool/package_config.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(packageConfig(files.keys));
    final PublicApiReader reader = PublicApiReader(root, packages: packages);
    return <String, PublicApi>{
      for (final String package in packages)
        package: await reader.read(package),
    };
  } finally {
    root.deleteSync(recursive: true);
  }
}

/// A package configuration for the packages of [paths], and `meta`.
String packageConfig(Iterable<String> paths) {
  final Map<String, dynamic> project = jsonDecode(
    File('.dart_tool/package_config.json').readAsStringSync(),
  );
  final Set<String> folders = <String>{
    for (final String path in paths) path.split('/lib/').first,
  };
  return jsonEncode(<String, Object>{
    'configVersion': 2,
    'packages': <Object>[
      for (final String folder in folders)
        <String, String>{
          'name': folder.split('/').last,
          'rootUri': '../$folder',
          'packageUri': 'lib/',
          'languageVersion': '3.14',
        },
      for (final dynamic package in project['packages'] as List<dynamic>)
        if ((package as Map<String, dynamic>)['name'] == 'meta') package,
    ],
  });
}
