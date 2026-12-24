import 'dart:convert';
import 'dart:io';

import 'package:mcp_dart/mcp_dart.dart';

import 'docs.dart';
import 'gate.dart';
import 'keys.dart';

/// Serves [docs] over HTTP at /mcp, answering to the host names [allowed] (localhost when none). With a [gate], only
/// to callers with a personal key: a refusal is an HTTP error, its reason in plain text. Close the returned server
/// to stop.
Future<HttpServer> serve(
  Docs docs,
  Gate? gate, {
  required String host,
  required int port,
  List<String>? allowed,
}) async {
  final sessions = _Sessions(docs, gate, {
    ...?allowed,
    if (allowed == null) ...{'localhost', '127.0.0.1'},
  });
  final server = await HttpServer.bind(host, port);
  server.listen(sessions.handle);
  return server;
}

/// The open sessions, each its own transport and MCP server, and the routing of a request to its session.
class _Sessions {
  _Sessions(this.docs, this.gate, this.hosts);

  final Docs docs;
  final Gate? gate;
  final Set<String> hosts;

  final Map<String, StreamableHTTPServerTransport> _transports = {};

  Future<void> handle(HttpRequest request) async {
    try {
      await _route(request);
    } catch (error) {
      try {
        await _refuse(request, const Refusal(HttpStatus.internalServerError, 'Something went wrong on the server.'));
      } catch (_) {
        // The answer had already begun.
      }
    }
  }

  Future<void> _route(HttpRequest request) async {
    if (request.uri.path != '/mcp') {
      return _refuse(request, const Refusal(HttpStatus.notFound, 'Not found.'));
    }

    final admitted = gate?.admit(request);
    if (admitted?.refusal case final refusal?) {
      return _refuse(request, refusal);
    }

    final body = request.method == 'POST' ? jsonDecode(await utf8.decodeStream(request)) : null;
    final session = request.headers.value('mcp-session-id');
    if (session == null) {
      return _open(request, body, admitted?.key);
    }

    final transport = _transports[session];
    if (transport == null) {
      return _refuse(request, const Refusal(HttpStatus.notFound, 'There is no such session; open a new one.'));
    }

    if (admitted?.key case final key?) {
      if (gate!.own(session, key) case final refusal?) {
        return _refuse(request, refusal);
      }

      if (body is Map && body['method'] == 'tools/call') {
        if (gate!.charge(key) case final refusal?) {
          return _refuse(request, refusal);
        }
      }
    }

    await transport.handleRequest(request, body);
  }

  /// Opens a session for an initialize request, owned by [key].
  Future<void> _open(HttpRequest request, Object? body, Key? key) async {
    if (body is! Map) {
      return _refuse(request, const Refusal(HttpStatus.badRequest, 'A new session starts with an initialize request.'));
    }

    if (body['method'] != 'initialize') {
      return _refuse(request, const Refusal(HttpStatus.badRequest, 'A new session starts with an initialize request.'));
    }

    late final StreamableHTTPServerTransport transport;
    transport = StreamableHTTPServerTransport(
      options: StreamableHTTPServerTransportOptions(
        sessionIdGenerator: generateUUID,
        allowedHosts: hosts,
        onsessioninitialized: (session) {
          _transports[session] = transport;
          if (key != null) {
            gate!.own(session, key);
          }
        },
      ),
    );
    final server = create(docs);
    await server.connect(transport);

    // Connecting sets the transport's close callback to the MCP server's, so the session is forgotten from there.
    final closed = server.server.onclose;
    server.server.onclose = () {
      closed?.call();
      _transports.remove(transport.sessionId);
      gate?.close(transport.sessionId ?? '');
    };
    await transport.handleRequest(request, body);
  }

  Future<void> _refuse(HttpRequest request, Refusal refusal) async {
    request.response
      ..statusCode = refusal.status
      ..headers.contentType = ContentType.text;
    refusal.headers.forEach(request.response.headers.set);

    // Dart's server has no wording of its own for 429.
    if (refusal.status == HttpStatus.tooManyRequests) {
      request.response.reasonPhrase = 'Too Many Requests';
    }

    request.response.writeln(refusal.reason);
    await request.response.close();
  }
}

/// An MCP server that answers from [docs]: it only reads them, and nothing of the caller's code reaches it.
McpServer create(Docs docs) {
  final server = McpServer(const Implementation(name: 'ent', version: '0.1.0'));
  final version = JsonSchema.string(
    description:
        "The Ent version the app uses, as in its pubspec.lock (such as 0.1.0), or a constraint such as ^0.1.0. "
        'Leave it out for the newest version.',
  );

  server.registerTool(
    'search_docs',
    description:
        "Searches Ent Engine's documentation (guides and package READMEs) for the version the app uses. Returns "
        'the best pages with their paths, to read with read_doc.',
    inputSchema: JsonSchema.object(
      properties: {
        'query': JsonSchema.string(description: 'Words to look for, such as "shader variants".'),
        'version': version,
      },
      required: ['query'],
    ),
    annotations: const ToolAnnotations(readOnlyHint: true),
    callback: (args, extra) async {
      final line = docs.line(args['version'] as String?);
      if (line == null) {
        return _unknown(docs, args['version'] as String?);
      }

      final pages = docs.search(line, args['query'] as String);
      if (pages.isEmpty) {
        return _text('Nothing in the docs of Ent $line matches "${args['query']}".');
      }

      return _text(
        [
          'Ent $line${_note(args['version'] as String?)}, best matches first:',
          for (final page in pages) '- ${page.title}: ${page.path}',
        ].join('\n'),
      );
    },
  );

  server.registerTool(
    'read_doc',
    description: "Reads one page of Ent Engine's documentation, by its path, for the version the app uses.",
    inputSchema: JsonSchema.object(
      properties: {
        'path': JsonSchema.string(
          description: 'The page, such as docs/quickstart.md or packages/ent_flutter/README.md.',
        ),
        'version': version,
      },
      required: ['path'],
    ),
    annotations: const ToolAnnotations(readOnlyHint: true),
    callback: (args, extra) async {
      final line = docs.line(args['version'] as String?);
      if (line == null) {
        return _unknown(docs, args['version'] as String?);
      }

      final page = docs.lines[line]![args['path'] as String];
      if (page == null) {
        return _error('Ent $line has no page ${args['path']}; search_docs lists the pages.');
      }

      return _text(page.text);
    },
  );

  return server;
}

CallToolResult _text(String text) => CallToolResult(content: [TextContent(text: text)]);

CallToolResult _error(String text) => CallToolResult(isError: true, content: [TextContent(text: text)]);

CallToolResult _unknown(Docs docs, String? version) {
  return _error('Ent has no version $version. Versions with docs: ${(docs.lines.keys.toList()..sort()).join(', ')}.');
}

/// Says the answer is for the newest version when the caller named none.
String _note(String? version) {
  if (version == null) {
    return ' (the newest version; pass the app\'s version for its own docs)';
  }

  return '';
}
