// The website of Ent Engine, rendered to static pages by `jaspr build`. Its own pages are in content/; the guides are
// the repository's docs/, read as they are, so the site and the repository never say different things (lib/docs.dart
// leaves out the pages for those who work on Ent itself).
import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:jaspr_content/components/header.dart';
import 'package:jaspr_content/components/sidebar.dart';
import 'package:jaspr_content/jaspr_content.dart';
import 'package:jaspr_content/theme.dart';

import 'code.dart';
import 'docs.dart';
import 'layout.dart';
import 'main.server.options.dart';
import 'title.dart';

void main() {
  Jaspr.initializeApp(options: defaultServerOptions);

  runApp(
    ContentApp.custom(
      loaders: [FilesystemLoader('content'), Docs()],
      configResolver: PageConfig.all(
        parsers: [MarkdownParser()],
        extensions: [Title(), HeadingAnchorsExtension(), TableOfContentsExtension()],
        components: [Code()],
        layouts: [
          Layout(
            top: Header(
              title: 'Ent Engine',
              logo: '/logo.svg',
              items: [
                a(href: 'https://github.com/kamora/ent', [.text('GitHub')]),
              ],
            ),
            sidebar: Sidebar(
              groups: [
                SidebarGroup(
                  links: [
                    SidebarLink(text: 'Overview', href: '/'),
                    SidebarLink(text: 'Quickstart', href: '/quickstart'),
                  ],
                ),
                SidebarGroup(
                  title: 'Guides',
                  links: [
                    SidebarLink(text: 'Usage', href: '/usage'),
                    SidebarLink(text: 'Shader variants', href: '/shader-variants'),
                    SidebarLink(text: 'Flutter GPU renderer', href: '/flutter-gpu'),
                    SidebarLink(text: 'OpenGL ES renderer', href: '/opengl'),
                    SidebarLink(text: 'Audio', href: '/audio'),
                  ],
                ),
                SidebarGroup(
                  title: 'Reference',
                  links: [
                    SidebarLink(text: 'Differences from three.js', href: '/compatibility-exceptions'),
                    SidebarLink(text: 'Roadmap', href: '/implementation-roadmap'),
                  ],
                ),
              ],
            ),
          ),
        ],
        theme: ContentTheme(
          primary: ThemeColor(Color('#548A42'), dark: Color('#8DB56A')),
          background: ThemeColor(ThemeColors.stone.$50, dark: ThemeColors.stone.$950),
        ),
      ),
    ),
  );
}
