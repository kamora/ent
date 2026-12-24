import 'package:jaspr/server.dart';
import 'package:jaspr_content/jaspr_content.dart';

import 'chrome.dart';
import 'home.dart';

/// The guides' layout: the docs layout under the site's bar, with its sidebar and the site's footer.
class Layout extends DocsLayout {
  Layout() : super(sidebar: sidebar(), header: const Bar(), footer: const Footer());

  @override
  Iterable<Component> buildHead(Page page) sync* {
    yield* super.buildHead(page);
    yield* head();
  }
}
