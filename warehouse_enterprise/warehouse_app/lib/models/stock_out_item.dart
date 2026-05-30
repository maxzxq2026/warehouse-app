import '../utils/quantity_converter.dart';

class StockOutItem {
  final int productId;
  final String productName;
  final int specPerBox;
  final int totalStockBottles;
  final int outBottles;
  final String unit;

  StockOutItem({
    required this.productId,
    required this.productName,
    required this.specPerBox,
    required this.totalStockBottles,
    required this.outBottles,
    this.unit = 'box',
  });

  String get stockDisplay =>
      QuantityConverter.bottlesToDisplay(totalStockBottles, specPerBox);

  String get outDisplay =>
      QuantityConverter.formatWithUnit(outBottles, specPerBox, unit);
}
