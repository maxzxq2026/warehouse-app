import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';
import '../config/constants.dart';
import '../utils/date_formatter.dart';
import 'store_provider.dart';

/// 聚合后的效期条目（按酒水名聚合）
class ExpiryBill {
  final String productName;
  final String expiryDate;
  final int daysLeft;
  final String status;
  final int quantityBottles;
  final int specPerBox;
  final String storeName;

  const ExpiryBill({
    required this.productName,
    required this.expiryDate,
    required this.daysLeft,
    required this.status,
    required this.quantityBottles,
    required this.specPerBox,
    required this.storeName,
  });
}

/// 一次性加载所有效期数据（不分页、不按筛选条件查库）
final expiryAllProvider =
    FutureProvider<List<ExpiryBill>>((ref) async {
  try {
    final storeId = ref.watch(currentStoreIdProvider);
    final db = await DatabaseHelper.instance.database;
    final nearDays = AppConstants.defaultNearExpiryDays;

    final storeCondition = storeId > 0 ? 'AND b.store_id = $storeId' : '';

    // 一次查出所有有库存的批次
    final data = await db.rawQuery('''
      SELECT p.name AS product_name, p.spec_per_box,
             b.expiry_date, b.quantity_bottles,
             COALESCE(s.name, '未知门店') AS store_name
      FROM batches b
      INNER JOIN products p ON p.id = b.product_id
      LEFT JOIN stores s ON s.id = b.store_id
      WHERE b.quantity_bottles > 0 $storeCondition
      ORDER BY p.name ASC, b.expiry_date ASC
    ''');

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // 按酒水名聚合
    final Map<String, _AggregatedItem> aggMap = {};
    for (final row in data) {
      final name = row['product_name'] as String;
      final expiryDate = row['expiry_date'] as String;
      final qty = (row['quantity_bottles'] as int?) ?? 0;
      final spec = (row['spec_per_box'] as int?) ?? 1;
      final storeName = (row['store_name'] as String?) ?? '未知门店';

      if (aggMap.containsKey(name)) {
        final existing = aggMap[name]!;
        existing.totalBottles += qty;
        if (expiryDate.compareTo(existing.earliestExpiry) < 0) {
          existing.earliestExpiry = expiryDate;
          existing.earliestStoreName = storeName;
        }
      } else {
        aggMap[name] = _AggregatedItem(
          productName: name,
          specPerBox: spec,
          totalBottles: qty,
          earliestExpiry: expiryDate,
          earliestStoreName: storeName,
        );
      }
    }

    // 转换为 ExpiryBill，计算状态
    final results = aggMap.values.map((agg) {
      final expiryDay = DateFormatter.fromDB(agg.earliestExpiry);
      final expDay = DateTime(expiryDay.year, expiryDay.month, expiryDay.day);
      final daysLeft = expDay.difference(today).inDays;

      String status;
      if (daysLeft < 0) {
        status = 'expired';
      } else if (daysLeft <= nearDays) {
        status = 'near_expiry';
      } else {
        status = 'normal';
      }

      return ExpiryBill(
        productName: agg.productName,
        expiryDate: agg.earliestExpiry,
        daysLeft: daysLeft,
        status: status,
        quantityBottles: agg.totalBottles,
        specPerBox: agg.specPerBox,
        storeName: agg.earliestStoreName,
      );
    }).toList();

    // 排序：过期 → 临期 → 正常，再按到期日升序
    results.sort((a, b) {
      const order = {'expired': 0, 'near_expiry': 1, 'normal': 2};
      final cmp = (order[a.status] ?? 3).compareTo(order[b.status] ?? 3);
      if (cmp != 0) return cmp;
      return a.expiryDate.compareTo(b.expiryDate);
    });

    debugPrint('效期查询: 加载 ${results.length} 条聚合数据');
    return results;
  } catch (e, st) {
    debugPrint('expiryAllProvider 错误: $e');
    debugPrint('堆栈: $st');
    rethrow;
  }
});

class _AggregatedItem {
  final String productName;
  final int specPerBox;
  int totalBottles;
  String earliestExpiry;
  String earliestStoreName;

  _AggregatedItem({
    required this.productName,
    required this.specPerBox,
    required this.totalBottles,
    required this.earliestExpiry,
    required this.earliestStoreName,
  });
}
