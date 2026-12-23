import 'package:jaspr_content/jaspr_content.dart';

/// The repository's docs/, without the pages written for those who work on Ent itself rather than with it.
class Docs extends FilesystemLoader {
  Docs() : super('../docs');

  /// Pages of docs/ that stay off the site, by their path there.
  static const internal = {'porting-conventions.md'};

  @override
  Future<List<FilePageSource>> loadPageSources() async {
    return [
      for (final source in await super.loadPageSources())
        if (!internal.contains(source.path)) source,
    ];
  }
}
