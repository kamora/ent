// The on-screen controls for phones, which have no keyboard: a joystick in the bottom left corner walks the character,
// as WASD does, and a button in the bottom right makes it jump, as Space does. A tap on the ground still fires.

import 'package:ent_flutter/ent_flutter.dart' show Input, Joystick, TouchButton;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Whether this platform gets [TouchControls]: phones, which have no keyboard.
bool get touch => defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android;

/// A joystick reporting `'JoystickX'` and `'JoystickY'` to [input] and a Jump button (two chevrons pointing up)
/// holding `'TouchJump'`, in the bottom corners, clear of the screen's notches and edges.
class TouchControls extends StatelessWidget {
  const TouchControls(this.input, {super.key});

  final Input input;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Stack(
          children: [
            Positioned(left: 0, bottom: 0, child: Joystick(input: input, size: 140)),
            Positioned(
              right: 0,
              bottom: 0,
              child: TouchButton(
                input: input,
                source: 'TouchJump',
                child: Container(
                  width: 88,
                  height: 88,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: Color(0x66FFFFFF), shape: BoxShape.circle),
                  child: CustomPaint(size: const Size.square(40), painter: _Jump()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// The Jump button's icon: two white chevrons pointing up, one above the other.
class _Jump extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width / 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final top in [0.15, 0.5]) {
      canvas.drawPath(
        Path()
          ..moveTo(size.width * 0.15, size.height * (top + 0.3))
          ..lineTo(size.width * 0.5, size.height * top)
          ..lineTo(size.width * 0.85, size.height * (top + 0.3)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Jump oldDelegate) => false;
}
