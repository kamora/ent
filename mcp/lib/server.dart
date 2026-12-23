import 'package:mcp_dart/mcp_dart.dart';

import 'docs.dart';

/// An MCP server that answers from [docs]: it only reads them, and nothing of the caller's code reaches it.
McpServer create(Docs docs) {
  final server = McpServer(const Implementation(name: 'ent', version: '0.1.0'));
  final version = JsonSchema.string(
    description:
        "The Ent version the app uses, as in its pubspec.lock (such as 0.1.0), or a constraint such as ^0.1.0. "
        'Leave it out for the newest version.',
  );

  server.registerTool(
    'search_docs',
    description:
        "Searches Ent Engine's documentation (guides and package READMEs) for the version the app uses. Returns "
        'the best pages with their paths, to read with read_doc.',
    inputSchema: JsonSchema.object(
      properties: {
        'query': JsonSchema.string(description: 'Words to look for, such as "shader variants".'),
        'version': version,
      },
      required: ['query'],
    ),
    annotations: const ToolAnnotations(readOnlyHint: true),
    callback: (args, extra) async {
      final line = docs.line(args['version'] as String?);
      if (line == null) {
        return _unknown(docs, args['version'] as String?);
      }

      final pages = docs.search(line, args['query'] as String);
      if (pages.isEmpty) {
        return _text('Nothing in the docs of Ent $line matches "${args['query']}".');
      }

      return _text(
        [
          'Ent $line${_note(args['version'] as String?)}, best matches first:',
          for (final page in pages) '- ${page.title}: ${page.path}',
        ].join('\n'),
      );
    },
  );

  server.registerTool(
    'read_doc',
    description: "Reads one page of Ent Engine's documentation, by its path, for the version the app uses.",
    inputSchema: JsonSchema.object(
      properties: {
        'path': JsonSchema.string(
          description: 'The page, such as docs/quickstart.md or packages/ent_flutter/README.md.',
        ),
        'version': version,
      },
      required: ['path'],
    ),
    annotations: const ToolAnnotations(readOnlyHint: true),
    callback: (args, extra) async {
      final line = docs.line(args['version'] as String?);
      if (line == null) {
        return _unknown(docs, args['version'] as String?);
      }

      final page = docs.lines[line]![args['path'] as String];
      if (page == null) {
        return CallToolResult(
          isError: true,
          content: [TextContent(text: 'Ent $line has no page ${args['path']}; search_docs lists the pages.')],
        );
      }

      return _text(page.text);
    },
  );

  return server;
}

CallToolResult _text(String text) => CallToolResult(content: [TextContent(text: text)]);

CallToolResult _unknown(Docs docs, String? version) {
  return CallToolResult(
    isError: true,
    content: [
      TextContent(
        text: 'Ent has no version $version. Versions with docs: ${(docs.lines.keys.toList()..sort()).join(', ')}.',
      ),
    ],
  );
}

/// Says the answer is for the newest version when the caller named none.
String _note(String? version) {
  if (version == null) {
    return ' (the newest version; pass the app\'s version for its own docs)';
  }

  return '';
}
