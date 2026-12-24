// The parts every page shares: the bar at the top, the footer, and the list of guides both of them and the docs'
// sidebar link to.
import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:jaspr_content/components/sidebar.dart';

const github = 'https://github.com/kamora/ent';

/// The guides, in groups, as the docs' sidebar shows them.
const guides = <(String?, List<(String, String)>)>[
  (null, [('Overview', '/'), ('Quickstart', '/quickstart')]),
  (
    'Guides',
    [
      ('Usage', '/usage'),
      ('Shader variants', '/shader-variants'),
      ('Flutter GPU renderer', '/flutter-gpu'),
      ('OpenGL ES renderer', '/opengl'),
      ('Audio', '/audio'),
    ],
  ),
  ('Reference', [('Differences from three.js', '/compatibility-exceptions'), ('Roadmap', '/implementation-roadmap')]),
];

Component sidebar() => Sidebar(
  groups: [
    for (final (title, links) in guides)
      SidebarGroup(
        title: title,
        links: [for (final (text, href) in links) SidebarLink(text: text, href: href)],
      ),
  ],
);

/// The bar at the top of every page. On a narrow screen its links fold into a menu that opens without script.
class Bar extends StatelessComponent {
  const Bar({super.key});

  @override
  Component build(BuildContext context) {
    return div(classes: 'bar', [
      div(classes: 'wrap', [
        a(classes: 'brand', href: '/', [img(src: '/logo.svg', alt: ''), .text('Ent Engine')]),
        nav([
          a(href: '/quickstart', [.text('Docs')]),
          a(href: '/#examples', [.text('Examples')]),
          a(href: '/implementation-roadmap', [.text('Roadmap')]),
          a(href: '/#ai', [.text('AI')]),
        ]),
        a(classes: 'button small', href: github, [.text('GitHub')]),
        details(classes: 'menu', [
          summary([.text('Menu')]),
          div([
            for (final (title, links) in guides) ...[
              if (title != null) h4([.text(title)]),
              for (final (text, href) in links) a(href: href, [.text(text)]),
            ],
            a(href: github, [.text('GitHub')]),
          ]),
        ]),
      ]),
    ]);
  }
}

/// The footer of every page: the guides again, and the project's links.
class Footer extends StatelessComponent {
  const Footer({super.key});

  @override
  Component build(BuildContext context) {
    return footer(classes: 'footer', [
      div(classes: 'wrap', [
        div([
          a(classes: 'brand', href: '/', [img(src: '/favicon.svg', alt: ''), .text('Ent Engine')]),
          small([.text('© 2026 KAMORA Ltd. Released under the MIT licence.')]),
        ]),
        for (final (title, links) in guides.skip(1))
          div([
            h4([.text(title ?? '')]),
            ul([
              for (final (text, href) in links)
                li([
                  a(href: href, [.text(text)]),
                ]),
            ]),
          ]),
        div([
          h4([.text('Project')]),
          ul([
            li([
              a(href: github, [.text('GitHub')]),
            ]),
            li([
              a(href: 'https://pub.dev/packages/ent_flutter', [.text('pub.dev')]),
            ]),
            li([
              a(href: '$github/blob/master/LICENSE', [.text('Licence')]),
            ]),
            li([
              a(href: '/privacy', [.text('Privacy')]),
            ]),
          ]),
        ]),
      ]),
    ]);
  }
}
