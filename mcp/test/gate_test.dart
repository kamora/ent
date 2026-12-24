import 'dart:convert';
import 'dart:io';

import 'package:ent_mcp/docs.dart';
import 'package:ent_mcp/gate.dart';
import 'package:ent_mcp/keys.dart';
import 'package:ent_mcp/server.dart';
import 'package:ent_mcp/usage.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// One answer: its status and headers, its body, and the JSON-RPC message in it, if any.
typedef Answer = ({int status, HttpHeaders headers, String body, Map<String, Object?>? message});

/// The server over real HTTP, as `ent_mcp` runs it: with a gate, callers with and without keys; and without one.
void main() {
  const port = 18731;
  final url = Uri.parse('http://127.0.0.1:$port/mcp');
  final docs = Docs.load({'0.1': p.normalize(p.join(Directory.current.path, '..'))});
  final quickstart = File(p.join('..', 'docs', 'quickstart.md')).readAsStringSync();
  late Directory scratch;
  late Keys keys;
  late Usage usage;
  late HttpServer server;

  setUp(() async {
    scratch = Directory.systemTemp.createTempSync('ent_mcp_gate');
    keys = Keys(File(p.join(scratch.path, 'keys.json')));
    usage = Usage(File(p.join(scratch.path, 'usage.json')));
    server = await serve(docs, Gate(keys, usage), host: '127.0.0.1', port: port);
  });

  tearDown(() async {
    await server.close(force: true);
    scratch.deleteSync(recursive: true);
  });

  Future<Answer> post(Map<String, Object?> message, {String? key, String? session}) async {
    final client = HttpClient();
    final request = await client.postUrl(url);
    request.headers
      ..contentType = ContentType.json
      ..set('Accept', 'application/json, text/event-stream')
      ..set('MCP-Protocol-Version', '2025-06-18');
    if (key != null) {
      request.headers.set('Authorization', 'Bearer $key');
    }

    if (session != null) {
      request.headers.set('mcp-session-id', session);
    }

    request.write(jsonEncode(message));
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    client.close();
    final data = body.split('\n').where((line) => line.startsWith('data: ')).firstOrNull;
    return (
      status: response.statusCode,
      headers: response.headers,
      body: body,
      message: data == null ? null : jsonDecode(data.substring('data: '.length)) as Map<String, Object?>,
    );
  }

  Future<Answer> initialize(String? key) => post({
    'jsonrpc': '2.0',
    'id': 1,
    'method': 'initialize',
    'params': {
      'protocolVersion': '2025-06-18',
      'capabilities': {},
      'clientInfo': {'name': 'test', 'version': '1'},
    },
  }, key: key);

  /// Opens a session with [key] and returns its id.
  Future<String> open(String? key) async {
    final answer = await initialize(key);
    expect(answer.status, 200);
    final session = answer.headers.value('mcp-session-id')!;
    await post({'jsonrpc': '2.0', 'method': 'notifications/initialized'}, key: key, session: session);
    return session;
  }

  /// Calls read_doc for the quickstart.
  Future<Answer> read(String? key, String session) => post(
    {
      'jsonrpc': '2.0',
      'id': 2,
      'method': 'tools/call',
      'params': {
        'name': 'read_doc',
        'arguments': {'path': 'docs/quickstart.md'},
      },
    },
    key: key,
    session: session,
  );

  String text(Answer answer) {
    final result = answer.message!['result'] as Map<String, Object?>;
    return ((result['content'] as List<Object?>).single as Map<String, Object?>)['text'] as String;
  }

  test('without a key a caller gets 401, told how to send one', () async {
    final answer = await initialize(null);
    expect(answer.status, 401);
    expect(answer.headers.value('www-authenticate'), startsWith('Bearer'));
    expect(answer.headers.contentType?.mimeType, 'text/plain');
    expect(answer.body, contains('Authorization: Bearer <key>'));
  });

  test('a key the server does not have gets 401', () async {
    keys.add('someone', 10);
    final answer = await initialize('ent_guessed');
    expect(answer.status, 401);
    expect(answer.body.trim(), 'This key is not known here.');
  });

  test('a key reads the docs, and each call is counted', () async {
    final key = keys.add('someone', 10);
    final session = await open(key);
    final answer = await read(key, session);
    expect(answer.status, 200);
    expect(text(answer), quickstart);
    await read(key, session);
    expect(usage.count(keys.all.single.id), 2);
  });

  test('past its daily limit a key gets 429, with the seconds until the count starts again', () async {
    final key = keys.add('someone', 2);
    final session = await open(key);
    await read(key, session);
    await read(key, session);
    final answer = await read(key, session);
    expect(answer.status, 429);
    expect(answer.body, contains('midnight UTC'));
    expect(int.parse(answer.headers.value('retry-after')!), inInclusiveRange(1, 86400));
    expect(usage.count(keys.all.single.id), 2);
  });

  test('a blocked key gets 403 at once, in a session it already has', () async {
    final key = keys.add('someone', 10);
    final session = await open(key);
    expect((await read(key, session)).status, 200);
    keys.update(keys.all.single.id, (key) => key.copyWith(blocked: true));
    final answer = await read(key, session);
    expect(answer.status, 403);
    expect(answer.body.trim(), 'This key is blocked.');
  });

  test("another key gets 403 in a key's session", () async {
    final first = keys.add('first', 10);
    final second = keys.add('second', 10);
    final answer = await read(second, await open(first));
    expect(answer.status, 403);
    expect(usage.count(keys.all.last.id), 0);
  });

  test('a session the server does not have gets 404', () async {
    final key = keys.add('someone', 10);
    expect((await read(key, 'no-such-session')).status, 404);
  });

  test('the counts survive a restart, and the key file holds no key', () async {
    final key = keys.add('someone', 10);
    await read(key, await open(key));
    usage.save();
    expect(Usage(usage.file).count(keys.all.single.id), 1);
    expect(keys.file.readAsStringSync(), isNot(contains(key)));
    expect(Keys(keys.file).find(key)?.name, 'someone');
  });

  test('without a gate anyone reads the docs', () async {
    await server.close(force: true);
    server = await serve(docs, null, host: '127.0.0.1', port: port);
    expect(text(await read(null, await open(null))), quickstart);
  });
}
