// The on-screen controls for phones, which have no keyboard: a joystick in the bottom left corner walks the character,
// as WASD does, and a button in the bottom right makes it jump, as Space does. A tap on the ground still fires.

import 'package:ent_flutter/ent_flutter.dart' show Input, Joystick, TouchButton;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Whether this platform gets [TouchControls]: phones, which have no keyboard.
bool get touch => defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android;

/// A joystick reporting `'JoystickX'` and `'JoystickY'` to [input] and a Jump button holding `'TouchJump'`, in the
/// bottom corners, clear of the screen's notches and edges.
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
                  child: const Text(
                    'Jump',
                    style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
