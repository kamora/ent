// Serves Ent's MCP over HTTP at /mcp, only to callers with a personal key, or manages those keys.
//
// Serve:  ent_mcp --line 0.1=<checkout> [--line 0.2=<checkout> ...] --keys <file> --usage <file>
//           [--host 127.0.0.1] [--port 8090] [--allow <host name>]
//         (--open in place of --keys and --usage serves without keys, for working on the server locally)
// Keys:   ent_mcp keys --keys <file> --usage <file> add <name> [<daily limit>] | list | limit <id> <calls>
//           | block <id> | unblock <id>
import 'dart:async';
import 'dart:io';

import 'package:ent_mcp/docs.dart';
import 'package:ent_mcp/gate.dart';
import 'package:ent_mcp/keys.dart';
import 'package:ent_mcp/server.dart';
import 'package:ent_mcp/usage.dart';

/// The tool calls a day a new key may make, unless `add` names another number.
const limit = 1000;

Future<void> main(List<String> args) async {
  final options = <String, List<String>>{};
  final words = <String>[];
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--open') {
      options['open'] = [];
    } else if (args[i].startsWith('--')) {
      options.putIfAbsent(args[i].substring(2), () => []).add(args[++i]);
    } else {
      words.add(args[i]);
    }
  }

  if (words.firstOrNull == 'keys') {
    exit(_keys(options, words.skip(1).toList()));
  }

  await _serve(options);
}

Future<void> _serve(Map<String, List<String>> options) async {
  final lines = {for (final line in options['line'] ?? <String>[]) line.split('=').first: line.split('=').last};
  if (lines.isEmpty) {
    stderr.writeln('Give at least one version line: --line 0.1=<checkout of the repository>');
    exit(64);
  }

  final gate = _gate(options);
  if (gate == null) {
    if (!options.containsKey('open')) {
      stderr.writeln('Give the key and usage files, --keys <file> --usage <file>, or --open to serve without keys.');
      exit(64);
    }
  }

  final docs = Docs.load(lines);
  final host = options['host']?.single ?? '127.0.0.1';
  final port = int.parse(options['port']?.single ?? '8090');
  final server = await serve(docs, gate, host: host, port: port, allowed: options['allow']);
  final saving = Timer.periodic(const Duration(seconds: 30), (_) => gate?.usage.save());
  stderr.writeln('Ent MCP for ${docs.lines.keys.join(', ')} at http://$host:$port/mcp${gate == null ? ', open' : ''}');

  // Ctrl-C, or systemd stopping the service: the day's counts are written before the server goes.
  final stop = Completer<void>();
  for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    signal.watch().listen((_) {
      if (!stop.isCompleted) {
        stop.complete();
      }
    });
  }

  await stop.future;
  saving.cancel();
  gate?.usage.save();
  await server.close(force: true);
  exit(0);
}

Gate? _gate(Map<String, List<String>> options) {
  final keys = options['keys']?.single;
  if (keys == null) {
    return null;
  }

  final usage = options['usage']?.single;
  if (usage == null) {
    return null;
  }

  return Gate(Keys(File(keys)), Usage(File(usage)));
}

int _keys(Map<String, List<String>> options, List<String> words) {
  final gate = _gate(options);
  if (gate == null) {
    stderr.writeln('Give the key and usage files: --keys <file> --usage <file>');
    return 64;
  }

  switch (words) {
    case ['add', final name]:
      stdout.writeln(gate.keys.add(name, limit));
    case ['add', final name, final calls]:
      stdout.writeln(gate.keys.add(name, int.parse(calls)));
    case ['list']:
      stdout.writeln('id\tname\tcreated\tcalls today (as of the last save)\tlimit\tblocked');
      for (final key in gate.keys.all) {
        stdout.writeln(
          '${key.id}\t${key.name}\t${key.created}\t${gate.usage.count(key.id)}\t${key.limit}\t${key.blocked}',
        );
      }
    case ['limit', final id, final calls]:
      return _changed(gate.keys.update(id, (key) => key.copyWith(limit: int.parse(calls))), id);
    case ['block', final id]:
      return _changed(gate.keys.update(id, (key) => key.copyWith(blocked: true)), id);
    case ['unblock', final id]:
      return _changed(gate.keys.update(id, (key) => key.copyWith(blocked: false)), id);
    default:
      stderr.writeln('Commands: add <name> [<daily limit>], list, limit <id> <calls>, block <id>, unblock <id>');
      return 64;
  }

  return 0;
}

int _changed(bool done, String id) {
  if (done) {
    return 0;
  }

  stderr.writeln('There is no key $id.');
  return 1;
}
