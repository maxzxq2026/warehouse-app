class QuantityConverter {
  QuantityConverter._();

  /// Convert total bottles to display string like "2箱1瓶".
  /// Example: bottles=25, specPerBox=12 → "2箱1瓶"
  static String bottlesToDisplay(int bottles, int specPerBox) {
    if (specPerBox <= 0) return '$bottles瓶';
    final boxes = bottles ~/ specPerBox;
    final remaining = bottles % specPerBox;
    if (boxes == 0) return '$remaining瓶';
    if (remaining == 0) return '$boxes箱';
    return '$boxes箱$remaining瓶';
  }

  /// Convert boxes + bottles back to total bottles.
  static int toBottles(int boxes, int bottles, int specPerBox) {
    return boxes * specPerBox + bottles;
  }

  /// Format bottles according to the unit the user originally selected.
  /// When unit is 'box', shows "X箱Y瓶"; when 'bottle', shows "X瓶".
  static String formatWithUnit(int bottles, int specPerBox, String unit) {
    if (unit == 'bottle') return '$bottles瓶';
    return bottlesToDisplay(bottles, specPerBox);
  }

  /// Split total bottles into [boxes, remainingBottles].
  static List<int> toBoxesAndBottles(int bottles, int specPerBox) {
    if (specPerBox <= 0) return [0, bottles];
    final boxes = bottles ~/ specPerBox;
    final remaining = bottles % specPerBox;
    return [boxes, remaining];
  }
}
