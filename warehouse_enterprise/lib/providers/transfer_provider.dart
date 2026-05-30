import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';
import '../models/transfer.dart';
import 'ledger_provider.dart';
import 'risk_dashboard_provider.dart';
import 'store_provider.dart';

class TransferService {
  final Ref _ref;

  TransferService(this._ref);

  /// 自动按最早到期日分配批次进行调拨（FIFO）
  Future<void> transfer({
    required int productId,
    required int fromStoreId,
    required int toStoreId,
    required String fromStoreName,
    required String toStoreName,
    required int quantityBottles,
    String unit = 'box',
    String? note,
  }) async {
    final db = DatabaseHelper.instance;
    final rawDb = await db.database;
    final now = DateTime.now().toIso8601String();

    // 查询调出门店的可用批次，按到期日升序（最早到期优先）
    final batches = await rawDb.query(
      'batches',
      where: 'product_id = ? AND store_id = ? AND quantity_bottles > 0',
      whereArgs: [productId, fromStoreId],
      orderBy: 'expiry_date ASC',
    );

    if (batches.isEmpty) {
      throw Exception('调出门店没有该货品的库存');
    }

    // 计算总可用库存
    int totalAvailable = 0;
    for (final b in batches) {
      totalAvailable += (b['quantity_bottles'] as int?) ?? 0;
    }
    if (totalAvailable < quantityBottles) {
      throw Exception('调出门店库存不足（可用$totalAvailable瓶）');
    }

    // FIFO 扣减：从最早到期的批次开始扣
    int remaining = quantityBottles;
    final List<Map<String, dynamic>> deductions = [];

    for (final batch in batches) {
      if (remaining <= 0) break;
      final batchQty = (batch['quantity_bottles'] as int?) ?? 0;
      if (batchQty <= 0) continue;

      final deduct = remaining > batchQty ? batchQty : remaining;
      deductions.add({
        'batch_id': batch['id'] as int,
        'deduct': deduct,
        'new_qty': batchQty - deduct,
      });
      remaining -= deduct;
    }

    // 在事务中执行：扣调出门店、加调入门店、记录流水
    await rawDb.transaction((txn) async {
      // 1. 扣减调出门店的批次库存
      for (final d in deductions) {
        await txn.update(
          'batches',
          {'quantity_bottles': d['new_qty'], 'updated_at': now},
          where: 'id = ?',
          whereArgs: [d['batch_id']],
        );
      }

      // 2. 查找调入门店是否已有同产品的最早到期批次
      final firstBatch = batches.first;
      final expiryDate = firstBatch['expiry_date'] as String;
      final productionDate = firstBatch['production_date'] as String;
      final shelfLifeDays = (firstBatch['shelf_life_days'] as int?) ?? 0;
      final batchCode = firstBatch['batch_code'] as String;

      // 查找调入门店是否有同批次号的记录
      final existingInTo = await txn.query(
        'batches',
        where: 'product_id = ? AND store_id = ? AND batch_code = ?',
        whereArgs: [productId, toStoreId, batchCode],
      );

      int toBatchId;
      if (existingInTo.isNotEmpty) {
        // 追加到已有批次
        toBatchId = existingInTo.first['id'] as int;
        final oldQty = (existingInTo.first['quantity_bottles'] as int?) ?? 0;
        await txn.update(
          'batches',
          {'quantity_bottles': oldQty + quantityBottles, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [toBatchId],
        );
      } else {
        // 在调入门店新建批次
        toBatchId = await txn.insert('batches', {
          'product_id': productId,
          'batch_code': batchCode,
          'production_date': productionDate,
          'shelf_life_days': shelfLifeDays,
          'expiry_date': expiryDate,
          'quantity_bottles': quantityBottles,
          'store_id': toStoreId,
          'created_at': now,
          'updated_at': now,
        });
      }

      // 3. 记录调拨流水 — 同时记录调出和调入两个视角
      final fromBatchId = deductions.first['batch_id'] as int;

      // 调出门店视角
      await txn.insert('transfers', {
        'product_id': productId,
        'batch_id': fromBatchId,
        'quantity_bottles': quantityBottles,
        'from_location': fromStoreId.toString(),
        'to_location': toStoreId.toString(),
        'store_id': fromStoreId,
        'note': '调出至$toStoreName${note != null ? " ($note)" : ""}',
        'created_at': now,
      });

      await txn.insert('inventory_transactions', {
        'type': 'transfer',
        'product_id': productId,
        'batch_id': fromBatchId,
        'quantity_bottles': quantityBottles,
        'unit': unit,
        'store_id': fromStoreId,
        'note': '调出至$toStoreName${note != null ? " ($note)" : ""}',
        'created_at': now,
      });

      // 调入门店视角
      await txn.insert('transfers', {
        'product_id': productId,
        'batch_id': toBatchId,
        'quantity_bottles': quantityBottles,
        'from_location': fromStoreId.toString(),
        'to_location': toStoreId.toString(),
        'store_id': toStoreId,
        'note': '从$fromStoreName调入${note != null ? " ($note)" : ""}',
        'created_at': now,
      });

      await txn.insert('inventory_transactions', {
        'type': 'transfer',
        'product_id': productId,
        'batch_id': toBatchId,
        'quantity_bottles': quantityBottles,
        'unit': unit,
        'store_id': toStoreId,
        'note': '从$fromStoreName调入${note != null ? " ($note)" : ""}',
        'created_at': now,
      });
    });

    _ref.invalidate(inventorySummaryProvider);
    _ref.invalidate(transactionHistoryProvider);
    _ref.invalidate(recentTransactionsProvider);
    _ref.invalidate(riskDashboardProvider);
  }
}

final transferProvider = Provider<TransferService>((ref) {
  return TransferService(ref);
});

final recentTransfersProvider = FutureProvider<List<Transfer>>((ref) async {
  final storeId = ref.watch(currentStoreIdProvider);
  final where = storeId > 0 ? 'store_id = ?' : null;
  final whereArgs = storeId > 0 ? [storeId] : null;
  final data = await DatabaseHelper.instance.query(
    'transfers',
    where: where,
    whereArgs: whereArgs,
    orderBy: 'created_at DESC',
    limit: 20,
  );
  return data.map((m) => Transfer.fromMap(m)).toList();
});
