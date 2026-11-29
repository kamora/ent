// The character's health as a bar over the view: green when full, through yellow, to red when nearly gone.

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'character.dart';

/// A bar showing [health] out of [Character.fullHealth].
class HealthBar extends StatelessWidget {
  const HealthBar(this.health, {super.key});

  final ValueListenable<double> health;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: health,
      builder: (context, value, _) {
        final share = (value / Character.fullHealth).clamp(0.0, 1.0);

        return Container(
          width: 220,
          height: 18,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: const Color(0x99000000),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0xccffffff)),
          ),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: share,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                // By hue, from red (0°) through yellow to green (120°).
                color: HSVColor.fromAHSV(1, 120 * share, 0.75, 0.85).toColor(),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        );
      },
    );
  }
}
