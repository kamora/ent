import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxels/game_over.dart';

void main() {
  Future<void> show(WidgetTester tester, GameOver screen) async {
    await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: screen));
    await tester.pumpAndSettle();
  }

  testWidgets('Play again and Exit call their own callbacks', (tester) async {
    final calls = <String>[];
    await show(tester, GameOver(onRestart: () => calls.add('again'), onExit: () => calls.add('exit')));

    await tester.tap(find.text('Exit'));
    await tester.tap(find.text('Play again'));

    expect(calls, ['exit', 'again']);
  });

  testWidgets('without a way to exit, there is no Exit button', (tester) async {
    await show(tester, GameOver(onRestart: () {}));

    expect(find.text('Play again'), findsOneWidget);
    expect(find.text('Exit'), findsNothing);
  });

  testWidgets('it no longer tells about Enter', (tester) async {
    await show(tester, GameOver(onRestart: () {}, onExit: () {}));

    expect(find.textContaining('Enter'), findsNothing);
  });

  test('the app may close itself on macOS and Android, not on iOS', () {
    for (final (platform, closes) in [
      (TargetPlatform.macOS, true),
      (TargetPlatform.android, true),
      (TargetPlatform.iOS, false),
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      expect(quitter() != null, closes, reason: '$platform');
    }

    debugDefaultTargetPlatformOverride = null;
  });
}
