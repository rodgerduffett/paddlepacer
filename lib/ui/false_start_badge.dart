import 'package:flutter/material.dart';

/// Red "FALSE START" label for runs where the boat was moving at the beep.
class FalseStartBadge extends StatelessWidget {
  final bool large;

  const FalseStartBadge({super.key, this.large = false});

  static const red = Color(0xFFD50000);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: EdgeInsets.symmetric(
        horizontal: large ? 12 : 6,
        vertical: large ? 4 : 1,
      ),
      decoration: BoxDecoration(
        color: red,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'FALSE START',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: large ? 18 : 10,
          letterSpacing: 1,
        ),
      ),
    );
  }
}
