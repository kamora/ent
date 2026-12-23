import 'dart:async';
import 'dart:io';

import 'package:ent_mcp/docs.dart';
import 'package:ent_mcp/server.dart';
import 'package:mcp_dart/mcp_dart.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The repository this package lives in, whose docs are the version line 0.1 here.
final repository = p.normalize(p.join(Directory.current.path, '..'));

void main() {
  late Directory later;
  late McpClient client;

  setUpAll(() async {
    // A second version line, 0.2, whose quickstart says something else, so the tests see which line answers.
    later = Directory.systemTemp.createTempSync('ent_mcp');
    Directory(p.join(later.path, 'docs')).createSync();
    Directory(p.join(later.path, 'packages')).createSync();
    File(p.join(later.path, 'docs', 'quickstart.md')).writeAsStringSync('# Quickstart\n\nThe 0.2 way.\n');

    final server = create(Docs.load({'0.1': repository, '0.2': later.path}));
    final up = StreamController<List<int>>();
    final down = StreamController<List<int>>();
    await server.connect(IOStreamTransport(stream: up.stream, sink: down.sink));
    client = McpClient(const Implementation(name: 'test', version: '1.0.0'));
    await client.connect(IOStreamTransport(stream: down.stream, sink: up.sink));
  });

  tearDownAll(() async {
    await client.close();
    later.deleteSync(recursive: true);
  });

  Future<CallToolResult> call(String tool, Map<String, Object?> arguments) {
    return client.callTool(CallToolRequest(name: tool, arguments: arguments));
  }

  String text(CallToolResult result) => (result.content.single as TextContent).text;

  test('both tools are read-only', () async {
    final tools = (await client.listTools()).tools;
    expect(tools.map((tool) => tool.name), unorderedEquals(['search_docs', 'read_doc']));
    expect(tools.map((tool) => tool.annotations?.readOnlyHint), everyElement(isTrue));
  });

  test('reads the quickstart as the repository holds it', () async {
    final result = await call('read_doc', {'path': 'docs/quickstart.md', 'version': '0.1.0'});
    expect(text(result), File(p.join(repository, 'docs', 'quickstart.md')).readAsStringSync());
  });

  test('a search for the quickstart finds it first', () async {
    final result = await call('search_docs', {'query': 'quickstart new app cube', 'version': '^0.1.0'});
    expect(text(result).split('\n')[1], '- Quickstart: docs/quickstart.md');
  });

  test('a package README is a page too', () async {
    final result = await call('read_doc', {'path': 'packages/ent_flutter/README.md', 'version': '0.1'});
    expect(text(result), startsWith('# ent_flutter'));
  });

  test('the version picks the docs: 0.1.0 and 0.1.0-dev.3 read 0.1, 0.2.1 reads 0.2', () async {
    for (final version in ['0.1.0', '0.1.0-dev.3', '0.1']) {
      expect(
        text(await call('read_doc', {'path': 'docs/quickstart.md', 'version': version})),
        contains('flutter create'),
      );
    }

    expect(text(await call('read_doc', {'path': 'docs/quickstart.md', 'version': '0.2.1'})), contains('The 0.2 way.'));
  });

  test('with no version it answers for the newest line and says so', () async {
    final result = await call('search_docs', {'query': 'quickstart'});
    expect(text(result), startsWith('Ent 0.2 (the newest version;'));
  });

  test('a version Ent does not have is an error, not another version\'s answer', () async {
    final result = await call('read_doc', {'path': 'docs/quickstart.md', 'version': '0.9.0'});
    expect(result.isError, isTrue);
    expect(text(result), 'Ent has no version 0.9.0. Versions with docs: 0.1, 0.2.');
  });

  test('a page the version does not have is an error', () async {
    final result = await call('read_doc', {'path': 'docs/usage.md', 'version': '0.2.0'});
    expect(result.isError, isTrue);
  });
}
