// Serves Ent's MCP over HTTP at /mcp.
// Usage: dart run bin/server.dart --line 0.1=<checkout> [--line 0.2=<checkout> ...] [--host 127.0.0.1] [--port 8090]
//   [--allow <host name>]   (the names it answers to; localhost and 127.0.0.1 when none is given)
import 'dart:io';

import 'package:ent_mcp/docs.dart';
import 'package:ent_mcp/server.dart';
import 'package:mcp_dart/mcp_dart.dart';

Future<void> main(List<String> args) async {
  final options = <String, List<String>>{};
  for (var i = 0; i + 1 < args.length; i += 2) {
    options.putIfAbsent(args[i].replaceFirst('--', ''), () => []).add(args[i + 1]);
  }

  final lines = {for (final line in options['line'] ?? <String>[]) line.split('=').first: line.split('=').last};
  if (lines.isEmpty) {
    stderr.writeln('Give at least one version line: --line 0.1=<checkout of the repository>');
    exit(64);
  }

  final docs = Docs.load(lines);
  final host = options['host']?.single ?? '127.0.0.1';
  final port = int.parse(options['port']?.single ?? '8090');
  final server = StreamableMcpServer(
    serverFactory: (session) => create(docs),
    host: host,
    port: port,
    path: '/mcp',
    allowedHosts: {
      ...?options['allow'],
      if (options['allow'] == null) ...{'localhost', '127.0.0.1'},
    },
  );

  await server.start();
  stderr.writeln('Ent MCP for ${docs.lines.keys.join(', ')} at http://$host:$port/mcp');
  await ProcessSignal.sigint.watch().first;
  await server.stop();
}
