import 'package:flutter/material.dart';
import '../utils/quantity_converter.dart';

class QuantityDisplay extends StatelessWidget {
  final int totalBottles;
  final int specPerBox;
  final bool large;

  const QuantityDisplay({
    super.key,
    required this.totalBottles,
    required this.specPerBox,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final display = QuantityConverter.bottlesToDisplay(totalBottles, specPerBox);

    if (large) {
      return Text(
        display,
        style: Theme.of(context).textTheme.headlineLarge?.copyWith(
          color: Theme.of(context).colorScheme.primary,
        ),
      );
    }

    return Text(
      display,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}
