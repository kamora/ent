import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;

/// A page of Ent's documentation: a file of `docs/` or a package's README.
class Page {
  Page(this.path, this.title, this.text);

  /// Where it lives in the repository, such as `docs/quickstart.md` or `packages/ent_flutter/README.md`.
  final String path;

  final String title;

  /// The Markdown as the file holds it.
  final String text;
}

/// Ent's documentation for each version line it answers for, such as `0.1`, one checkout of the repository each.
///
/// A version line is a major and minor version: within it the API only grows, so its docs keep improving while it is
/// current, and an app on 0.1.0 reads the same pages as one on 0.1.3.
class Docs {
  Docs(this.lines);

  /// Reads each version line's pages from its checkout of the repository: `docs/*.md` and `packages/*/README.md`.
  factory Docs.load(Map<String, String> checkouts) {
    return Docs({for (final MapEntry(:key, :value) in checkouts.entries) key: _read(value)});
  }

  /// The pages of each version line, by path.
  final Map<String, Map<String, Page>> lines;

  /// The newest version line.
  String get latest => (lines.keys.toList()..sort(_compare)).last;

  /// The version line of [version], which may be a version (`0.1.0`, `0.1.0-dev.3`), a constraint (`^0.1.0`) or a
  /// line (`0.1`); the newest line when it is null. Null when Ent has no such line.
  String? line(String? version) {
    if (version == null) {
      return latest;
    }

    final match = RegExp(r'(\d+)\.(\d+)').firstMatch(version);
    if (match == null) {
      return null;
    }

    final line = '${match[1]}.${match[2]}';
    if (!lines.containsKey(line)) {
      return null;
    }

    return line;
  }

  /// The pages of [line] that hold the most of [query]'s words, best first, at most [limit]. A word counts up to
  /// three times in a page, so a long page does not win by its length, and ten times more in its title.
  List<Page> search(String line, String query, {int limit = 5}) {
    final words = query.toLowerCase().split(RegExp(r'\W+')).where((word) => word.length > 1).toList();
    final scores = <Page, int>{};
    for (final page in lines[line]!.values) {
      final text = page.text.toLowerCase();
      final title = page.title.toLowerCase();
      var score = 0;
      for (final word in words) {
        score += math.min(word.allMatches(text).length, 3) + (title.contains(word) ? 10 : 0);
      }

      if (score > 0) {
        scores[page] = score;
      }
    }

    return (scores.keys.toList()..sort((a, b) => scores[b]!.compareTo(scores[a]!))).take(limit).toList();
  }

  static Map<String, Page> _read(String root) {
    final files = [
      ...Directory(p.join(root, 'docs')).listSync().whereType<File>().where((file) => file.path.endsWith('.md')),
      ...Directory(p.join(root, 'packages'))
          .listSync()
          .whereType<Directory>()
          .map((directory) => File(p.join(directory.path, 'README.md')))
          .where((file) => file.existsSync()),
    ];

    final pages = [
      for (final file in files)
        Page(
          p.posix.joinAll(p.split(p.relative(file.path, from: root))),
          _title(file.readAsStringSync(), file.path),
          file.readAsStringSync(),
        ),
    ];

    return {for (final page in pages) page.path: page};
  }

  /// The title in [text]'s front matter, else its first heading, else the file's name.
  static String _title(String text, String path) {
    final front = RegExp(r'^---\n[\s\S]*?^title: (.+)$', multiLine: true).firstMatch(text);
    if (front != null) {
      return front[1]!.trim();
    }

    final heading = RegExp(r'^# (.+)$', multiLine: true).firstMatch(text);
    if (heading != null) {
      return heading[1]!.trim();
    }

    return p.basenameWithoutExtension(path);
  }

  static int _compare(String a, String b) {
    final x = a.split('.').map(int.parse).toList();
    final y = b.split('.').map(int.parse).toList();
    if (x[0] != y[0]) {
      return x[0].compareTo(y[0]);
    }

    return x[1].compareTo(y[1]);
  }
}
