import 'package:jaspr/server.dart';
import 'package:jaspr_content/components/code_block.dart';
import 'package:jaspr_content/jaspr_content.dart';

/// Code blocks, highlighted in Dart, the only language the highlighter has a grammar for, and shown as plain code in
/// every other language (sh, json, yaml), where the highlighter itself would fail on the missing grammar.
class Code extends CodeBlock {
  Code() : super();

  @override
  Component? create(Node node, NodesBuilder builder) {
    if (node case ElementNode(tag: 'pre', children: [ElementNode(tag: 'code', :final children, :final attributes)])) {
      if ((attributes['class']?.replaceFirst('language-', '') ?? 'dart') != 'dart') {
        return CodeBlock.from(source: children?.map((c) => c.innerText).join(' ') ?? '');
      }
    }

    return super.create(node, builder);
  }
}
