import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';
import '../models/product.dart';
import 'store_provider.dart';

final productsProvider = FutureProvider<List<Product>>((ref) async {
  final storeId = ref.watch(currentStoreIdProvider);
  final where = storeId > 0 ? 'store_id = ?' : null;
  final whereArgs = storeId > 0 ? [storeId] : null;
  final data = await DatabaseHelper.instance.query(
    'products',
    where: where,
    whereArgs: whereArgs,
    orderBy: 'name ASC',
  );
  return data.map((m) => Product.fromMap(m)).toList();
});

final productsWithStockProvider = FutureProvider<List<Product>>((ref) async {
  final storeId = ref.watch(currentStoreIdProvider);
  final db = await DatabaseHelper.instance.database;
  final storeWhere = storeId > 0 ? 'AND b.store_id = ?' : '';
  final params = storeId > 0 ? [storeId] : <Object?>[];
  final data = await db.rawQuery('''
    SELECT DISTINCT p.* FROM products p
    INNER JOIN batches b ON b.product_id = p.id
    WHERE b.quantity_bottles > 0 $storeWhere
    ORDER BY p.name ASC
  ''', params);
  return data.map((m) => Product.fromMap(m)).toList();
});

final batchesByProductProvider =
    FutureProvider.family<List<BatchWithProduct>, int>((ref, productId) async {
  final storeId = ref.watch(currentStoreIdProvider);
  final db = await DatabaseHelper.instance.database;
  final storeWhere = storeId > 0 ? 'AND b.store_id = ?' : '';
  final params = storeId > 0 ? [productId, storeId] : [productId];
  final data = await db.rawQuery('''
    SELECT b.*, p.name AS product_name, p.spec_per_box
    FROM batches b
    INNER JOIN products p ON p.id = b.product_id
    WHERE b.product_id = ? AND b.quantity_bottles > 0 $storeWhere
    ORDER BY b.expiry_date ASC
  ''', params);
  return data.map((m) => BatchWithProduct.fromMap(m)).toList();
});

class BatchWithProduct {
  final int id;
  final int productId;
  final String batchCode;
  final String productionDate;
  final int shelfLifeDays;
  final String expiryDate;
  final int quantityBottles;
  final String productName;
  final int specPerBox;

  const BatchWithProduct({
    required this.id,
    required this.productId,
    required this.batchCode,
    required this.productionDate,
    required this.shelfLifeDays,
    required this.expiryDate,
    required this.quantityBottles,
    required this.productName,
    required this.specPerBox,
  });

  factory BatchWithProduct.fromMap(Map<String, dynamic> map) {
    return BatchWithProduct(
      id: map['id'] as int,
      productId: map['product_id'] as int,
      batchCode: map['batch_code'] as String,
      productionDate: map['production_date'] as String,
      shelfLifeDays: map['shelf_life_days'] as int,
      expiryDate: map['expiry_date'] as String,
      quantityBottles: map['quantity_bottles'] as int? ?? 0,
      productName: map['product_name'] as String,
      specPerBox: map['spec_per_box'] as int? ?? 1,
    );
  }
}
