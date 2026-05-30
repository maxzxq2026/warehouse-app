import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';
import '../config/constants.dart';
import '../utils/date_formatter.dart';

class ExpiryBill {
  final String productName;
  final String batchCode;
  final String productionDate;
  final String expiryDate;
  final int daysLeft;
  final String status;
  final int quantityBottles;
  final int specPerBox;

  const ExpiryBill({
    required this.productName,
    required this.batchCode,
    required this.productionDate,
    required this.expiryDate,
    required this.daysLeft,
    required this.status,
    required this.quantityBottles,
    required this.specPerBox,
  });
}

final expiryBillsProvider =
    FutureProvider.family<List<ExpiryBill>, ExpiryFilter>((ref, filter) async {
  try {
    final db = await DatabaseHelper.instance.database;
    final todayStr = DateFormatter.today();
    final nearDate =
        DateTime.now().add(Duration(days: filter.nearExpiryDays));
    final nearDateStr = DateFormatter.toDB(nearDate);

    final conditions = <String>['b.quantity_bottles > 0'];
    final params = <Object?>[];

    if (filter.keyword.isNotEmpty) {
      conditions.add('p.name LIKE ?');
      params.add('%${filter.keyword}%');
    }

    // 使用统一的 YYYY-MM-DD 字符串比较（不用 SQLite date() 函数）
    switch (filter.statusFilter) {
      case 'expired':
        conditions.add('b.expiry_date < ?');
        params.add(todayStr);
        break;
      case 'near_expiry':
        conditions.add('b.expiry_date >= ?');
        conditions.add('b.expiry_date <= ?');
        params.addAll([todayStr, nearDateStr]);
        break;
      case 'normal':
        conditions.add('b.expiry_date > ?');
        params.add(nearDateStr);
        break;
    }

    final whereClause = 'WHERE ${conditions.join(' AND ')}';

    final data = await db.rawQuery('''
      SELECT p.name AS product_name, p.spec_per_box,
             b.batch_code, b.production_date, b.expiry_date, b.quantity_bottles
      FROM batches b
      INNER JOIN products p ON p.id = b.product_id
      $whereClause
      ORDER BY
        CASE
          WHEN b.expiry_date < '$todayStr' THEN 0
          WHEN b.expiry_date <= '$nearDateStr' THEN 1
          ELSE 2
        END ASC,
        b.expiry_date ASC
      LIMIT 100
    ''', params);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final threshold = filter.nearExpiryDays;

    return data.map((row) {
      // 兼容处理：如果带T后缀，只取T前面的部分
      final expiryDate = DateFormatter.fromDB(row['expiry_date'] as String);
      final expiryDay =
          DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
      final daysLeft = expiryDay.difference(today).inDays;

      String status;
      if (daysLeft < 0) {
        status = 'expired';
      } else if (daysLeft <= threshold) {
        status = 'near_expiry';
      } else {
        status = 'normal';
      }

      return ExpiryBill(
        productName: row['product_name'] as String,
        batchCode: row['batch_code'] as String,
        productionDate: row['production_date'] as String,
        expiryDate: row['expiry_date'] as String,
        daysLeft: daysLeft,
        status: status,
        quantityBottles: row['quantity_bottles'] as int? ?? 0,
        specPerBox: row['spec_per_box'] as int? ?? 1,
      );
    }).toList();
  } catch (e, st) {
    debugPrint('expiryBillsProvider 错误: $e');
    debugPrint('堆栈: $st');
    rethrow;
  }
});

class ExpiryFilter {
  final String statusFilter;
  final String keyword;
  final int nearExpiryDays;

  const ExpiryFilter({
    this.statusFilter = 'all',
    this.keyword = '',
    this.nearExpiryDays = AppConstants.defaultNearExpiryDays,
  });

  ExpiryFilter copyWith({
    String? statusFilter,
    String? keyword,
    int? nearExpiryDays,
  }) {
    return ExpiryFilter(
      statusFilter: statusFilter ?? this.statusFilter,
      keyword: keyword ?? this.keyword,
      nearExpiryDays: nearExpiryDays ?? this.nearExpiryDays,
    );
  }
}
