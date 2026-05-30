import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';
import '../utils/date_formatter.dart';
import 'store_provider.dart';

class RiskDashboardData {
  final int expiredCount;
  final int nearExpiryCount;
  final int lowStockCount;
  final List<Map<String, dynamic>> expiredItems;
  final List<Map<String, dynamic>> nearExpiryItems;
  final List<Map<String, dynamic>> lowStockItems;

  RiskDashboardData({
    required this.expiredCount,
    required this.nearExpiryCount,
    required this.lowStockCount,
    required this.expiredItems,
    required this.nearExpiryItems,
    required this.lowStockItems,
  });
}

final riskDashboardProvider =
    FutureProvider.autoDispose<RiskDashboardData>((ref) async {
  final storeId = ref.watch(currentStoreIdProvider);
  try {
    final db = await DatabaseHelper.instance.database;

    // 读临期天数
    final settingsResult =
        await db.query('settings', where: "key = 'near_expiry_days'");
    final nearDays = settingsResult.isNotEmpty
        ? int.tryParse(settingsResult.first['value'].toString()) ?? 30
        : 30;

    final storeWhere = storeId > 0 ? 'AND b.store_id = $storeId AND p.store_id = $storeId' : '';

    // 查所有有库存的批次
    final allBatches = await db.rawQuery('''
      SELECT b.id as batch_id, b.batch_code, b.production_date,
             b.expiry_date, b.quantity_bottles,
             p.name as product_name, p.spec_per_box
      FROM batches b
      INNER JOIN products p ON b.product_id = p.id
      WHERE b.quantity_bottles > 0 $storeWhere
    ''');

    final List<Map<String, dynamic>> expiredItems = [];
    final List<Map<String, dynamic>> nearExpiryItems = [];

    for (final batch in allBatches) {
      final status = DateFormatter.getExpiryStatus(batch['expiry_date'], nearDays);
      final diff = DateFormatter.daysUntilExpiry(batch['expiry_date']);

      final item = {
        ...batch,
        'status': status,
        'days_left': diff ?? 999,
      };

      if (status == 'expired') {
        expiredItems.add(item);
      } else if (status == 'near_expiry') {
        nearExpiryItems.add(item);
      }
    }

    final productStoreWhere = storeId > 0 ? 'WHERE p.store_id = $storeId' : 'WHERE 1=1';

    // 紧缺：按每个产品的独立预警线判断
    final lowStockItems = await db.rawQuery('''
      SELECT p.id as product_id, p.name as product_name, p.spec_per_box,
             p.low_stock_threshold,
             COALESCE(SUM(b.quantity_bottles), 0) as total_bottles
      FROM products p
      LEFT JOIN batches b ON p.id = b.product_id ${storeId > 0 ? 'AND b.store_id = $storeId' : ''}
      $productStoreWhere
      GROUP BY p.id, p.name, p.spec_per_box, p.low_stock_threshold
      HAVING p.low_stock_threshold > 0 AND total_bottles > 0 AND total_bottles <= p.low_stock_threshold
      ORDER BY (total_bottles * 1.0 / p.low_stock_threshold) ASC
    ''');

    debugPrint('看板: 过期=${expiredItems.length} 临期=${nearExpiryItems.length} 紧缺=${lowStockItems.length}');

    return RiskDashboardData(
      expiredCount: expiredItems.length,
      nearExpiryCount: nearExpiryItems.length,
      lowStockCount: lowStockItems.length,
      expiredItems: expiredItems,
      nearExpiryItems: nearExpiryItems,
      lowStockItems: lowStockItems,
    );
  } catch (e, st) {
    debugPrint('riskDashboardProvider 错误: $e\n$st');
    rethrow;
  }
});
