import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';
import '../models/product.dart';
import '../models/batch.dart';
import 'ledger_provider.dart';
import 'risk_dashboard_provider.dart';
import 'store_provider.dart';

class InventoryService {
  final Ref _ref;

  InventoryService(this._ref);

  int _getStoreId() {
    return _ref.read(currentStoreIdProvider);
  }

  Future<void> stockIn({
    required String productName,
    required int specPerBox,
    int lowStockThreshold = 0,
    int? existingProductId,
    String? location,
    required String batchCode,
    required String productionDate,
    required int shelfLifeDays,
    required String expiryDate,
    required int quantityBottles,
    String unit = 'box',
    String? note,
  }) async {
    final storeId = _getStoreId();
    debugPrint('====== 入库开始 ======');
    debugPrint('门店ID: $storeId');
    debugPrint('产品名: $productName');
    debugPrint('规格: $specPerBox 瓶/箱');
    debugPrint('预警线: $lowStockThreshold 瓶');
    debugPrint('已有产品ID: $existingProductId');
    debugPrint('批次: $batchCode');
    debugPrint('生产日期: $productionDate');
    debugPrint('保质期: $shelfLifeDays 天');
    debugPrint('到期日期: $expiryDate');
    debugPrint('数量: $quantityBottles 瓶');
    debugPrint('位置: $location');
    debugPrint('备注: $note');

    final db = DatabaseHelper.instance;
    final rawDb = await db.database;

    await rawDb.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      int productId;
      if (existingProductId != null) {
        productId = existingProductId;
        debugPrint('使用已有产品ID: $productId');
        await txn.update(
          'products',
          {
            'spec_per_box': specPerBox,
            'low_stock_threshold': lowStockThreshold,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [productId],
        );
      } else {
        debugPrint('查询产品: $productName');
        final existing = await txn.query(
          'products',
          where: storeId > 0 ? 'name = ? AND store_id = ?' : 'name = ?',
          whereArgs: storeId > 0 ? [productName, storeId] : [productName],
        );

        if (existing.isEmpty) {
          debugPrint('产品不存在，创建新产品');
          productId = await txn.insert('products', {
            'name': productName,
            'spec_per_box': specPerBox,
            'low_stock_threshold': lowStockThreshold,
            'location': location,
            'store_id': storeId,
            'created_at': now,
            'updated_at': now,
          });
          debugPrint('新产品ID: $productId');
        } else {
          final product = Product.fromMap(existing.first);
          productId = product.id!;
          if (lowStockThreshold != product.lowStockThreshold || specPerBox != product.specPerBox) {
            debugPrint('更新产品: spec=${product.specPerBox}→$specPerBox, threshold=${product.lowStockThreshold}→$lowStockThreshold');
            await txn.update(
              'products',
              {
                'spec_per_box': specPerBox,
                'low_stock_threshold': lowStockThreshold,
                'updated_at': now,
              },
              where: 'id = ?',
              whereArgs: [productId],
            );
          }
          debugPrint('已有产品ID: $productId');
        }
      }

      debugPrint('插入批次记录');
      final batchId = await txn.insert('batches', {
        'product_id': productId,
        'batch_code': batchCode,
        'production_date': productionDate,
        'shelf_life_days': shelfLifeDays,
        'expiry_date': expiryDate,
        'quantity_bottles': quantityBottles,
        'store_id': storeId,
        'created_at': now,
        'updated_at': now,
      });
      debugPrint('批次ID: $batchId');

      debugPrint('插入库存流水');
      await txn.insert('inventory_transactions', {
        'type': 'in',
        'product_id': productId,
        'batch_id': batchId,
        'quantity_bottles': quantityBottles,
        'unit': unit,
        'store_id': storeId,
        'note': note,
        'created_at': now,
      });
      debugPrint('库存流水插入成功');
    });

    debugPrint('事务完成，执行震动反馈');
    try {
      HapticFeedback.lightImpact();
    } catch (_) {
      // 忽略震动失败
    }

    debugPrint('刷新相关Provider');
    _invalidate();
    debugPrint('====== 入库完成 ======');
  }

  Future<int> stockOutFIFO({
    required int productId,
    required int totalBottles,
    String unit = 'box',
    String? note,
  }) async {
    final storeId = _getStoreId();
    debugPrint('====== FIFO出库开始 ======');
    debugPrint('产品ID: $productId, 数量: $totalBottles 瓶');

    final db = DatabaseHelper.instance;
    final rawDb = await db.database;

    await rawDb.transaction((txn) async {
      final batchWhere = storeId > 0
          ? 'product_id = ? AND quantity_bottles > 0 AND store_id = ?'
          : 'product_id = ? AND quantity_bottles > 0';
      final batchArgs = storeId > 0 ? [productId, storeId] : [productId];

      final batches = await txn.query(
        'batches',
        where: batchWhere,
        whereArgs: batchArgs,
        orderBy: 'production_date ASC',
      );

      if (batches.isEmpty) {
        throw Exception('该产品无库存');
      }

      int totalStock = 0;
      for (final b in batches) {
        totalStock += (b['quantity_bottles'] as int);
      }

      if (totalBottles > totalStock) {
        throw Exception('库存不足，当前总库存 $totalStock 瓶');
      }

      int remaining = totalBottles;

      for (final batch in batches) {
        if (remaining <= 0) break;

        final batchId = batch['id'] as int;
        final batchQty = batch['quantity_bottles'] as int;
        final deduct = remaining > batchQty ? batchQty : remaining;
        final now = DateTime.now().toIso8601String();

        final newQty = batchQty - deduct;
        if (newQty <= 0) {
          debugPrint('批次 $batchId 清空，删除记录');
          await txn.delete('batches', where: 'id = ?', whereArgs: [batchId]);
        } else {
          debugPrint('批次 $batchId 扣减 $deduct 瓶，剩余 $newQty 瓶');
          await txn.update(
            'batches',
            {'quantity_bottles': newQty, 'updated_at': now},
            where: 'id = ?',
            whereArgs: [batchId],
          );
        }

        await txn.insert('inventory_transactions', {
          'type': 'out',
          'product_id': productId,
          'batch_id': batchId,
          'quantity_bottles': deduct,
          'unit': unit,
          'store_id': storeId,
          'operator': null,
          'note': note ?? 'FIFO自动出库',
          'created_at': now,
        });

        remaining -= deduct;
      }

      debugPrint('====== FIFO出库完成，共扣减 $totalBottles 瓶 ======');
      return totalBottles;
    });

    _invalidate();
    return totalBottles;
  }

  Future<void> stockOut({
    required int productId,
    required int batchId,
    required int quantityBottles,
    String unit = 'box',
    String? operator,
    String? note,
  }) async {
    final storeId = _getStoreId();
    final db = DatabaseHelper.instance;

    final batchData = await db.query(
      'batches',
      where: 'id = ?',
      whereArgs: [batchId],
    );
    if (batchData.isEmpty) throw Exception('批次不存在');

    final batch = Batch.fromMap(batchData.first);
    if (batch.quantityBottles < quantityBottles) {
      throw Exception('库存不足: 当前库存 ${batch.quantityBottles} 瓶');
    }

    final now = DateTime.now().toIso8601String();
    final newQuantity = batch.quantityBottles - quantityBottles;

    await db.update(
      'batches',
      {'quantity_bottles': newQuantity, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [batchId],
    );

    await db.insert('inventory_transactions', {
      'type': 'out',
      'product_id': productId,
      'batch_id': batchId,
      'quantity_bottles': quantityBottles,
      'unit': unit,
      'store_id': storeId,
      'operator': operator,
      'note': note,
      'created_at': now,
    });

    await _vibrate();
    _invalidate();
  }

  Future<void> damage({
    required int productId,
    required int batchId,
    required int quantityBottles,
    required String reason,
    String unit = 'box',
    String? note,
  }) async {
    final storeId = _getStoreId();
    final db = DatabaseHelper.instance;

    final batchData = await db.query(
      'batches',
      where: 'id = ?',
      whereArgs: [batchId],
    );
    if (batchData.isEmpty) throw Exception('批次不存在');

    final batch = Batch.fromMap(batchData.first);
    if (batch.quantityBottles < quantityBottles) {
      throw Exception('库存不足: 当前库存 ${batch.quantityBottles} 瓶');
    }

    final now = DateTime.now().toIso8601String();
    final newQuantity = batch.quantityBottles - quantityBottles;

    await db.update(
      'batches',
      {'quantity_bottles': newQuantity, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [batchId],
    );

    final combinedNote = note != null ? '$reason: $note' : reason;

    await db.insert('inventory_transactions', {
      'type': 'damage',
      'product_id': productId,
      'batch_id': batchId,
      'quantity_bottles': quantityBottles,
      'unit': unit,
      'store_id': storeId,
      'note': combinedNote,
      'created_at': now,
    });

    await _vibrate();
    _invalidate();
  }

  void _invalidate() {
    _ref.invalidate(inventorySummaryProvider);
    _ref.invalidate(transactionHistoryProvider);
    _ref.invalidate(recentTransactionsProvider);
    _ref.invalidate(riskDashboardProvider);
  }

  Future<void> _vibrate() async {
    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (hasVibrator == true) {
        Vibration.vibrate(duration: 100);
      }
    } catch (_) {
      // Silently ignore if vibration is not available
    }
  }
}

final inventoryProvider = Provider<InventoryService>((ref) {
  return InventoryService(ref);
});
