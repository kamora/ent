import 'dart:convert';
import 'dart:io';

/// How many tool calls each key made, per day (UTC), in a JSON file. Only the server writes it; it keeps the last
/// [days] days.
class Usage {
  Usage(this.file, {this.days = 31}) {
    if (file.existsSync()) {
      final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      for (final MapEntry(key: day, :value) in json.entries) {
        _counts[day] = (value as Map<String, Object?>).cast<String, int>();
      }
    }
  }

  final File file;
  final int days;

  final Map<String, Map<String, int>> _counts = {};
  bool _dirty = false;

  static String get today => DateTime.now().toUtc().toIso8601String().substring(0, 10);

  /// Today's calls of the key with [id].
  int count(String id) => _counts[today]?[id] ?? 0;

  /// Counts a call of the key with [id]; false, and not counted, when the key has made [limit] calls today.
  bool spend(String id, int limit) {
    final day = _counts.putIfAbsent(today, () => {});
    final made = day[id] ?? 0;
    if (made >= limit) {
      return false;
    }

    day[id] = made + 1;
    _dirty = true;
    return true;
  }

  /// Writes the counts when they changed, dropping the days older than [days].
  void save() {
    if (!_dirty) {
      return;
    }

    for (final day in (_counts.keys.toList()..sort()).reversed.skip(days)) {
      _counts.remove(day);
    }

    final next = File('${file.path}.next');
    next.writeAsStringSync('${const JsonEncoder.withIndent('\t').convert(_counts)}\n');
    next.renameSync(file.path);
    _dirty = false;
  }
}
