import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:jaspr_content/jaspr_content.dart';

/// The docs layout, with wide tables and code scrolling inside the page on a narrow screen instead of widening it.
class Layout extends DocsLayout {
  const Layout({required Component sidebar, required Component top}) : super(sidebar: sidebar, header: top);

  @override
  Iterable<Component> buildHead(Page page) sync* {
    yield* super.buildHead(page);
    yield Style(
      styles: [
        css('.docs main, .docs .content-container').styles(raw: {'min-width': '0'}),
        css('.docs .content-container table').styles(raw: {'display': 'block', 'overflow-x': 'auto'}),
        css('.docs .content-container pre').styles(raw: {'overflow-x': 'auto'}),
        css('.docs .content-container img').styles(raw: {'max-width': '100%', 'height': 'auto'}),
      ],
    );
  }
}
