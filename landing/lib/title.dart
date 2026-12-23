import 'package:jaspr_content/jaspr_content.dart';

/// Drops a page's first top-level heading when it repeats the title its front matter gives: the layout shows that
/// title above the page, while the heading stays in the file for readers of the repository. A heading that says
/// something else stays.
class Title implements PageExtension {
  @override
  Future<List<Node>> apply(Page page, List<Node> nodes) async {
    final index = nodes.indexWhere(
      (node) => node is ElementNode && node.tag == 'h1' && node.innerText.trim() == page.data.page['title'],
    );
    if (index < 0) {
      return nodes;
    }

    return [...nodes.take(index), ...nodes.skip(index + 1)];
  }
}
