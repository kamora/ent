// The loading screen: it covers the view while the renderer's test round picks its quality, in the sky's colors.

import 'package:flutter/widgets.dart';

/// The sky's gradient, the game's name and a line saying it is loading.
class Loading extends StatelessWidget {
  const Loading({super.key});

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff4f86c6), Color(0xffc6dcec)],
        ),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'VOXELS',
                style: TextStyle(
                  color: Color(0xffffffff),
                  fontSize: 64,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 10,
                  shadows: [Shadow(color: Color(0x66000000), offset: Offset(0, 3), blurRadius: 6)],
                ),
              ),
              SizedBox(height: 12),
              Text('Loading…', style: TextStyle(color: Color(0xe6ffffff), fontSize: 20, letterSpacing: 2)),
            ],
          ),
        ),
      ),
    );
  }
}
