import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:jaspr_content/jaspr_content.dart';

import 'chrome.dart';

/// The front page's layout: the page's own content between the site's bar and footer, without the docs' sidebar.
class Home extends PageLayoutBase {
  const Home();

  @override
  String get name => 'home';

  @override
  Iterable<Component> buildHead(Page page) sync* {
    yield* super.buildHead(page);
    yield* head();
  }

  @override
  Component buildBody(Page page, Component child) {
    return div(classes: 'home', [
      const Bar(),
      main_([child]),
      const Footer(),
    ]);
  }
}

/// What every page's head adds: the icon, the fonts and the site's stylesheet.
Iterable<Component> head() sync* {
  yield link(rel: 'icon', type: 'image/svg+xml', href: '/icon.svg');
  yield link(
    rel: 'preload',
    href: '/fonts/archivo.woff2',
    as: 'font',
    type: 'font/woff2',
    attributes: {'crossorigin': ''},
  );
  yield link(rel: 'stylesheet', href: '/site.css');
}
