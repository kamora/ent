// A local pub repository for checking archives before they go to pub.dev: it takes uploads from `dart pub publish`
// (repository spec v2), serves them, and forwards every other package to pub.dev.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:mime/mime.dart';
import 'package:yaml/yaml.dart';

late Directory store;
late String base;

Future<void> main(List<String> args) async {
  store = Directory(args[0]);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, int.parse(args[1]));
  base = 'http://localhost:${server.port}';
  print('serving $base');

  await for (final request in server) {
    try {
      await handle(request);
    } catch (e, s) {
      stderr.writeln('$e\n$s');
      request.response.statusCode = 500;
      await request.response.close();
    }
  }
}

Future<void> handle(HttpRequest request) async {
  final path = request.uri.path;
  final response = request.response;

  if (path == '/api/packages/versions/new') {
    return json(response, {'url': '$base/upload', 'fields': <String, String>{}});
  }

  if (path == '/upload') {
    final boundary = request.headers.contentType!.parameters['boundary']!;
    await for (final part in MimeMultipartTransformer(boundary).bind(request)) {
      final bytes = await part.fold<List<int>>([], (all, chunk) => all..addAll(chunk));
      final tar = TarDecoder().decodeBytes(GZipDecoder().decodeBytes(bytes));
      final pubspec = loadYaml(utf8.decode(tar.findFile('pubspec.yaml')!.content as List<int>)) as YamlMap;
      File('${store.path}/${pubspec['name']}-${pubspec['version']}.tar.gz').writeAsBytesSync(bytes);
      print('uploaded ${pubspec['name']} ${pubspec['version']}');
    }
    response.statusCode = 204;
    response.headers.set('location', '$base/finish');
    return response.close();
  }

  if (path == '/finish') {
    return json(response, {
      'success': {'message': 'Stored locally.'},
    });
  }

  final package = RegExp(r'^/api/packages/([a-z0-9_]+)$').firstMatch(path)?.group(1);

  if (package != null) {
    final local = store.listSync().whereType<File>().where((f) => f.uri.pathSegments.last.startsWith('$package-'));

    if (local.isEmpty) {
      final upstream = await HttpClient().getUrl(Uri.parse('https://pub.dev/api/packages/$package'));
      upstream.headers.set('accept', 'application/vnd.pub.v2+json');
      final reply = await upstream.close();
      response.statusCode = reply.statusCode;
      response.headers.contentType = ContentType('application', 'vnd.pub.v2+json');
      await reply.pipe(response);
      return;
    }

    final versions = [
      for (final file in local)
        {
          'version': file.uri.pathSegments.last.substring(package.length + 1).replaceAll('.tar.gz', ''),
          'archive_url': '$base/archives/${file.uri.pathSegments.last}',
          'pubspec': jsonDecode(
            jsonEncode(
              loadYaml(
                utf8.decode(
                  TarDecoder()
                          .decodeBytes(GZipDecoder().decodeBytes(file.readAsBytesSync()))
                          .findFile('pubspec.yaml')!
                          .content
                      as List<int>,
                ),
              ),
            ),
          ),
        },
    ];
    return json(response, {'name': package, 'latest': versions.last, 'versions': versions});
  }

  if (path.startsWith('/archives/')) {
    final file = File('${store.path}/${path.substring(10)}');
    response.headers.contentType = ContentType('application', 'octet-stream');
    await response.addStream(file.openRead());
    return response.close();
  }

  response.statusCode = 404;
  await response.close();
}

Future<void> json(HttpResponse response, Object body) {
  response.headers.contentType = ContentType('application', 'vnd.pub.v2+json');
  response.write(jsonEncode(body));
  return response.close();
}
