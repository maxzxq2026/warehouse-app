import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';
import '../utils/quantity_converter.dart';
import 'store_provider.dart';

class InventorySummaryItem {
  final int productId;
  final String productName;
  final int totalBottles;
  final int specPerBox;
  final int lowStockThreshold;
  final String earliestExpiry;
  final List<BatchDetail> batches;

  const InventorySummaryItem({
    required this.productId,
    required this.productName,
    required this.totalBottles,
    required this.specPerBox,
    this.lowStockThreshold = 0,
    required this.earliestExpiry,
    required this.batches,
  });

  bool get isLowStock =>
      lowStockThreshold > 0 && totalBottles > 0 && totalBottles <= lowStockThreshold;

  String get lowStockDisplay =>
      QuantityConverter.bottlesToDisplay(lowStockThreshold, specPerBox);

  String get displayQuantity =>
      QuantityConverter.bottlesToDisplay(totalBottles, specPerBox);
}

class BatchDetail {
  final String batchCode;
  final int quantityBottles;
  final String expiryDate;

  const BatchDetail({
    required this.batchCode,
    required this.quantityBottles,
    required this.expiryDate,
  });
}

final recentTransactionsProvider =
    FutureProvider<List<TransactionHistoryItem>>((ref) async {
  final storeId = ref.watch(currentStoreIdProvider);
  try {
    final db = await DatabaseHelper.instance.database;
    
    String storeWhere = '';
    List<Object?> storeParams = [];
    if (storeId > 0) {
      storeWhere = 'WHERE t.store_id = ? ';
      storeParams = [storeId];
    }

    final data = await db.rawQuery('''
      SELECT t.id, t.type, t.quantity_bottles, t.unit, t.operator, t.note, t.created_at,
             COALESCE(p.name, '未知产品') AS product_name,
             COALESCE(p.spec_per_box, 12) AS spec_per_box,
             COALESCE(b.batch_code, '已删除') AS batch_code
      FROM inventory_transactions t
      LEFT JOIN products p ON p.id = t.product_id
      LEFT JOIN batches b ON b.id = t.batch_id
      $storeWhere
      ORDER BY t.created_at DESC
      LIMIT 20
    ''', storeParams);
    return data.map((row) {
      return TransactionHistoryItem(
        id: row['id'] as int,
        type: row['type'] as String,
        productName: (row['product_name'] as String?) ?? '未知产品',
        batchCode: (row['batch_code'] as String?) ?? '已删除',
        quantityBottles: (row['quantity_bottles'] as int?) ?? 0,
        specPerBox: (row['spec_per_box'] as int?) ?? 12,
        unit: (row['unit'] as String?) ?? 'box',
        operator: row['operator'] as String?,
        note: row['note'] as String?,
        createdAt: (row['created_at'] as String?) ?? '',
      );
    }).toList();
  } catch (e, st) {
    debugPrint('recentTransactionsProvider 错误: $e');
    debugPrint('堆栈: $st');
    rethrow;
  }
});

final inventorySummaryProvider = FutureProvider<List<InventorySummaryItem>>((ref) async {
  final storeId = ref.watch(currentStoreIdProvider);
  try {
    final db = await DatabaseHelper.instance.database;

    final productWhere = storeId > 0 ? 'WHERE p.store_id = $storeId' : '';
    final batchJoinWhere = storeId > 0
        ? 'AND b.store_id = $storeId'
        : '';

    final data = await db.rawQuery('''
      SELECT p.id AS product_id, p.name AS product_name, p.spec_per_box,
             p.low_stock_threshold,
             b.batch_code, b.quantity_bottles, b.expiry_date
      FROM products p
      INNER JOIN batches b ON b.product_id = p.id $batchJoinWhere
      $productWhere
      AND b.quantity_bottles > 0
      ORDER BY p.name ASC, b.expiry_date ASC
    ''');

  final Map<int, InventorySummaryItem> summaryMap = {};

  for (final row in data) {
    final productId = row['product_id'] as int;
    final productName = row['product_name'] as String;
    final specPerBox = row['spec_per_box'] as int? ?? 1;
    final lowStockThreshold = (row['low_stock_threshold'] as int?) ?? 0;
    final batchCode = row['batch_code'] as String;
    final quantity = row['quantity_bottles'] as int? ?? 0;
    final expiryDate = row['expiry_date'] as String;

    final detail = BatchDetail(
      batchCode: batchCode,
      quantityBottles: quantity,
      expiryDate: expiryDate,
    );

    if (summaryMap.containsKey(productId)) {
      final existing = summaryMap[productId]!;
      summaryMap[productId] = InventorySummaryItem(
        productId: productId,
        productName: productName,
        totalBottles: existing.totalBottles + quantity,
        specPerBox: specPerBox,
        lowStockThreshold: lowStockThreshold,
        earliestExpiry: existing.earliestExpiry.compareTo(expiryDate) <= 0
            ? existing.earliestExpiry
            : expiryDate,
        batches: [...existing.batches, detail],
      );
    } else {
      summaryMap[productId] = InventorySummaryItem(
        productId: productId,
        productName: productName,
        totalBottles: quantity,
        specPerBox: specPerBox,
        lowStockThreshold: lowStockThreshold,
        earliestExpiry: expiryDate,
        batches: [detail],
      );
    }
  }

  return summaryMap.values.toList()
    ..sort((a, b) => a.productName.compareTo(b.productName));
  } catch (e, st) {
    debugPrint('inventorySummaryProvider 错误: $e');
    debugPrint('堆栈: $st');
    rethrow;
  }
});

class TransactionHistoryItem {
  final int id;
  final String type;
  final String productName;
  final String batchCode;
  final int quantityBottles;
  final int specPerBox;
  final String unit;
  final String? operator;
  final String? note;
  final String createdAt;

  const TransactionHistoryItem({
    required this.id,
    required this.type,
    required this.productName,
    required this.batchCode,
    required this.quantityBottles,
    this.specPerBox = 1,
    this.unit = 'box',
    this.operator,
    this.note,
    required this.createdAt,
  });

  String get typeLabel {
    switch (type) {
      case 'in':
        return '入库';
      case 'out':
        return '出库';
      case 'damage':
        return '报损';
      case 'transfer':
        return '调拨';
      default:
        return type;
    }
  }

  bool get isPositive => type == 'in' || (type == 'transfer' && (note?.contains('调入') ?? false));
}

class TransactionFilter {
  final int storeId;
  final String typeFilter;
  final String? dateStart;
  final String? dateEnd;
  final int offset;
  final int limit;

  const TransactionFilter({
    this.storeId = 0,
    this.typeFilter = 'all',
    this.dateStart,
    this.dateEnd,
    this.offset = 0,
    this.limit = 50,
  });

  TransactionFilter copyWith({
    int? storeId,
    String? typeFilter,
    String? dateStart,
    String? dateEnd,
    int? offset,
    int? limit,
  }) {
    return TransactionFilter(
      storeId: storeId ?? this.storeId,
      typeFilter: typeFilter ?? this.typeFilter,
      dateStart: dateStart ?? this.dateStart,
      dateEnd: dateEnd ?? this.dateEnd,
      offset: offset ?? this.offset,
      limit: limit ?? this.limit,
    );
  }
}

final transactionHistoryProvider =
    FutureProvider.family<List<TransactionHistoryItem>, TransactionFilter>(
        (ref, filter) async {
  try {
    final db = await DatabaseHelper.instance.database;

    final conditions = <String>[];
    final params = <Object?>[];

    if (filter.storeId > 0) {
      conditions.add('t.store_id = ?');
      params.add(filter.storeId);
    }

    if (filter.typeFilter != 'all') {
      conditions.add('t.type = ?');
      params.add(filter.typeFilter);
    }
    if (filter.dateStart != null) {
      conditions.add('t.created_at >= ?');
      params.add('${filter.dateStart} 00:00:00');
    }
    if (filter.dateEnd != null) {
      conditions.add('t.created_at <= ?');
      params.add('${filter.dateEnd} 23:59:59');
    }

    final whereClause =
        conditions.isNotEmpty ? 'WHERE ${conditions.join(' AND ')}' : '';

    final data = await db.rawQuery('''
      SELECT t.id, t.type, t.quantity_bottles, t.unit, t.operator, t.note, t.created_at,
             COALESCE(p.name, '未知产品') AS product_name,
             COALESCE(p.spec_per_box, 12) AS spec_per_box,
             COALESCE(b.batch_code, '已删除') AS batch_code
      FROM inventory_transactions t
      LEFT JOIN products p ON p.id = t.product_id
      LEFT JOIN batches b ON b.id = t.batch_id
      $whereClause
      ORDER BY t.created_at DESC
      LIMIT ? OFFSET ?
    ''', [...params, filter.limit, filter.offset]);

    return data.map((row) {
      return TransactionHistoryItem(
        id: row['id'] as int,
        type: row['type'] as String,
        productName: (row['product_name'] as String?) ?? '未知产品',
        batchCode: (row['batch_code'] as String?) ?? '已删除',
        quantityBottles: (row['quantity_bottles'] as int?) ?? 0,
        specPerBox: (row['spec_per_box'] as int?) ?? 12,
        unit: (row['unit'] as String?) ?? 'box',
        operator: row['operator'] as String?,
        note: row['note'] as String?,
        createdAt: (row['created_at'] as String?) ?? '',
      );
    }).toList();
  } catch (e, st) {
    debugPrint('transactionHistoryProvider 错误: $e');
    debugPrint('堆栈: $st');
    rethrow;
  }
});
