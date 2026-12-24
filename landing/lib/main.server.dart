// The website of Ent Engine, rendered to static pages by `jaspr build`. Its own pages are in content/; the guides are
// the repository's docs/, read as they are, so the site and the repository never say different things (lib/docs.dart
// leaves out the pages for those who work on Ent itself).
import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:jaspr_content/jaspr_content.dart';
import 'package:jaspr_content/theme.dart';

import 'code.dart';
import 'docs.dart';
import 'home.dart';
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
        layouts: [Layout(), const Home()],
        theme: ContentTheme(
          primary: Color('#8DB56A'),
          background: Color('#0E1610'),
          text: Color('#D6DCCB'),
          font: FontFamily('Archivo'),
          codeFont: FontFamily('JetBrains Mono'),
          colors: [
            ContentColors.headings.apply(Color('#ECEEE2')),
            ContentColors.lead.apply(Color('#A3AE97')),
            ContentColors.links.apply(Color('#8DB56A')),
            ContentColors.bold.apply(Color('#ECEEE2')),
            ContentColors.code.apply(Color('#ECEEE2')),
            ContentColors.preCode.apply(Color('#D6DCCB')),
            ContentColors.preBg.apply(Color('#0A100B')),
            ContentColors.hr.apply(Color('#2C3E2A')),
            ContentColors.bullets.apply(Color('#5C7052')),
            ContentColors.counters.apply(Color('#A3AE97')),
            ContentColors.thBorders.apply(Color('#3C5234')),
            ContentColors.tdBorders.apply(Color('#2C3E2A')),
            ContentColors.quotes.apply(Color('#D6DCCB')),
            ContentColors.quoteBorders.apply(Color('#3C5234')),
            ContentColors.captions.apply(Color('#A3AE97')),
          ],
        ),
      ),
    ),
  );
}
