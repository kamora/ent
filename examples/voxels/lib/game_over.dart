// The Game Over screen: shown over the view once the character's health is gone, with a way to play again.

import 'package:flutter/widgets.dart';

/// A dimmed screen saying the game is over, with a button that calls [onRestart] (Enter does the same in the game).
class GameOver extends StatelessWidget {
  const GameOver({required this.onRestart, super.key});

  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xb0000000),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'GAME OVER',
              style: TextStyle(color: Color(0xffffffff), fontSize: 56, fontWeight: FontWeight.w800, letterSpacing: 6),
            ),
            const SizedBox(height: 28),
            GestureDetector(
              onTap: onRestart,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                decoration: BoxDecoration(color: const Color(0xff4fc43a), borderRadius: BorderRadius.circular(6)),
                child: const Text(
                  'Play again',
                  style: TextStyle(color: Color(0xff102010), fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text('or press Enter', style: TextStyle(color: Color(0xccffffff), fontSize: 14)),
          ],
        ),
      ),
    );
  }
}
