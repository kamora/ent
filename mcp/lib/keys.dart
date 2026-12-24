import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'usage.dart';

/// A personal key: who it is for, how many tool calls a day it may make, and whether it is blocked. Only the key's
/// hash is kept, so the file gives away no key.
class Key {
  const Key({
    required this.id,
    required this.name,
    required this.hash,
    required this.limit,
    required this.blocked,
    required this.created,
  });

  factory Key.fromJson(Map<String, Object?> json) => Key(
    id: json['id'] as String,
    name: json['name'] as String,
    hash: json['hash'] as String,
    limit: json['limit'] as int,
    blocked: json['blocked'] as bool,
    created: json['created'] as String,
  );

  final String id;
  final String name;
  final String hash;
  final int limit;
  final bool blocked;
  final String created;

  Key copyWith({int? limit, bool? blocked}) => Key(
    id: id,
    name: name,
    hash: hash,
    limit: limit ?? this.limit,
    blocked: blocked ?? this.blocked,
    created: created,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'hash': hash,
    'limit': limit,
    'blocked': blocked,
    'created': created,
  };
}

/// The keys the server answers to, in a JSON file. The `keys` command writes it; the server reads it again whenever
/// it changes, so a new, blocked or re-limited key takes effect without a restart.
class Keys {
  Keys(this.file);

  final File file;

  DateTime? _read;
  List<Key> _keys = [];

  List<Key> get all {
    _reload();
    return List.unmodifiable(_keys);
  }

  /// The key a caller sent, or null when the server has no such key.
  Key? find(String token) => all.where((key) => key.hash == hash(token)).firstOrNull;

  Key? byId(String id) => all.where((key) => key.id == id).firstOrNull;

  /// Adds a key for [name] and returns it as the caller must send it; it is shown this once and never stored.
  String add(String name, int limit) {
    final token = 'ent_${base64Url.encode(List.generate(24, (_) => _random.nextInt(256))).replaceAll('=', '')}';
    final id = 'k${all.map((key) => int.parse(key.id.substring(1))).fold(0, max) + 1}';
    _write([..._keys, Key(id: id, name: name, hash: hash(token), limit: limit, blocked: false, created: Usage.today)]);
    return token;
  }

  /// Replaces the key with [id] by [change]'s result; false when there is no such key.
  bool update(String id, Key Function(Key key) change) {
    if (byId(id) == null) {
      return false;
    }

    _write([for (final other in _keys) other.id == id ? change(other) : other]);
    return true;
  }

  static String hash(String token) => sha256.convert(utf8.encode(token)).toString();

  static final _random = Random.secure();

  void _reload() {
    if (!file.existsSync()) {
      _keys = [];
      return;
    }

    final modified = file.lastModifiedSync();
    if (modified == _read) {
      return;
    }

    final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    _keys = [for (final key in json['keys'] as List<Object?>) Key.fromJson(key as Map<String, Object?>)];
    _read = modified;
  }

  // Written to a file beside it and renamed over it, so the server never reads half a file.
  void _write(List<Key> keys) {
    final next = File('${file.path}.next');
    next.writeAsStringSync('${const JsonEncoder.withIndent('\t').convert({'keys': keys})}\n');
    next.renameSync(file.path);
    _keys = keys;
    _read = file.lastModifiedSync();
  }
}
