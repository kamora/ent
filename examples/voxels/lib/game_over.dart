// The Game Over screen: shown over the view once the character's health is gone, with buttons to play again and to
// exit. It fades in over a second, the view sinking into deep red from the edges, the title in blood red with a red
// glow.

import 'dart:ui' show AppExitType;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// How the app closes itself on this platform, or `null` where it should not: on iOS, Apple's guidelines leave that to
/// the user, and an app that quits looks as if it crashed.
VoidCallback? quitter() {
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => SystemNavigator.pop,
    TargetPlatform.macOS || TargetPlatform.linux || TargetPlatform.windows => () {
      ServicesBinding.instance.exitApplication(AppExitType.required);
    },
    _ => null,
  };
}

/// A blood-red screen saying the game is over, with a Play again button that calls [onRestart] (Enter does the same in
/// the game) and, given [onExit], an Exit button that calls it.
class GameOver extends StatelessWidget {
  const GameOver({required this.onRestart, this.onExit, super.key});

  final VoidCallback onRestart;

  final VoidCallback? onExit;

  /// Blood red, for the title and the button's edge.
  static const blood = Color(0xffd01818);

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1000),
      curve: Curves.easeOut,
      builder: (context, shown, child) => Opacity(opacity: shown, child: child),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            radius: 0.9,
            colors: [Color(0x99400000), Color(0xd0300000), Color(0xf2120000)],
            stops: [0, 0.6, 1],
          ),
        ),
        // On a narrow screen, such as a phone held upright, the title and the buttons shrink to fit.
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'GAME OVER',
                      style: TextStyle(
                        color: blood,
                        fontSize: 72,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 10,
                        shadows: [
                          Shadow(color: Color(0xffff2020), blurRadius: 24),
                          Shadow(color: Color(0xcc000000), offset: Offset(0, 4), blurRadius: 6),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(width: 360, height: 2, color: const Color(0x99d01818)),
                    const SizedBox(height: 36),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _button('Play again', onRestart, fill: const Color(0xff5a0808)),
                        if (onExit case final exit?) ...[const SizedBox(width: 20), _button('Exit', exit)],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // A button of [label] that calls [onTap]: a blood-red edge with a soft red glow, filled with [fill] (none by
  // default).
  static Widget _button(String label, VoidCallback onTap, {Color fill = const Color(0x00000000)}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 170,
        padding: const EdgeInsets.symmetric(vertical: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          border: Border.all(color: blood, width: 2),
          borderRadius: BorderRadius.circular(4),
          boxShadow: const [BoxShadow(color: Color(0x88d01818), blurRadius: 16)],
        ),
        child: Text(
          label,
          style: const TextStyle(color: Color(0xffffe0e0), fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 2),
        ),
      ),
    );
  }
}
