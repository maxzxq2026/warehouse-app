import 'dart:io';
import 'package:excel/excel.dart' as excel_lib;
import '../database/database_helper.dart';

class ImportedRecord {
  final String productName;
  final int specPerBox;
  final String? batchCode;
  final String? productionDate;
  final String? expiryDate;
  final int quantityBottles;

  const ImportedRecord({
    required this.productName,
    required this.specPerBox,
    this.batchCode,
    this.productionDate,
    this.expiryDate,
    required this.quantityBottles,
  });
}

class ExcelImporter {
  /// 解析 Excel 文件，返回解析结果
  /// [filePath] Excel 文件路径
  /// [storeId] 目标门店ID
  /// 返回 [ImportedRecord] 列表
  static Future<List<ImportedRecord>> parseExcel(String filePath) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    final excel = excel_lib.Excel.decodeBytes(bytes);

    // 第一步：从 库存汇总 Sheet 获取 酒水名称→规格 映射
    final Map<String, int> specMap = {};
    final summarySheet = excel.tables['库存汇总'];
    if (summarySheet != null) {
      for (int i = 1; i < summarySheet.rows.length; i++) {
        final row = summarySheet.rows[i];
        if (row.length < 2) continue;
        final name = row[1]?.value?.toString().trim() ?? '';
        if (name.isEmpty) continue;
        // 规格在第3列，格式为 "每箱24瓶" → 24
        final specStr = row.length > 2 ? row[2]?.value?.toString() ?? '' : '';
        final specMatch = RegExp(r'(\d+)').firstMatch(specStr);
        final spec = specMatch != null ? int.tryParse(specMatch.group(1) ?? '12') ?? 12 : 12;
        specMap[name] = spec;
      }
    }

    // 第二步：从 批次明细 Sheet 解析逐条批次数据
    final records = <ImportedRecord>[];
    final detailSheet = excel.tables['批次明细'];
    if (detailSheet == null) return records;

    for (int i = 1; i < detailSheet.rows.length; i++) {
      final row = detailSheet.rows[i];
      if (row.length < 5) continue;

      final productName = row[1]?.value?.toString().trim() ?? '';
      if (productName.isEmpty) continue;

      final batchCode = row.length > 2 ? row[2]?.value?.toString().trim() : null;
      final productionDate = row.length > 3 ? row[3]?.value?.toString().trim() : null;
      final expiryDate = row.length > 4 ? row[4]?.value?.toString().trim() : null;

      // 库存(箱) 在第5列 (index 5)
      final boxesStr = row.length > 5 ? row[5]?.value?.toString() ?? '0' : '0';
      final boxes = int.tryParse(boxesStr) ?? 0;

      // 库存(瓶) 在第6列 (index 6)
      final bottlesStr = row.length > 6 ? row[6]?.value?.toString() ?? '0' : '0';
      final bottles = int.tryParse(bottlesStr) ?? 0;

      // 规格优先从汇总表读取，否则默认12
      final specPerBox = specMap[productName] ?? 12;
      final quantityBottles = boxes * specPerBox + bottles;

      records.add(ImportedRecord(
        productName: productName,
        specPerBox: specPerBox,
        batchCode: batchCode,
        productionDate: productionDate,
        expiryDate: expiryDate,
        quantityBottles: quantityBottles,
      ));
    }

    return records;
  }

  /// 初始数据模式：清空该门店所有库存数据，按 Excel 导入
  static Future<void> importInitialData(int storeId, List<ImportedRecord> records) async {
    if (storeId <= 0) {
      throw Exception('请选择一个门店进行导入');
    }

    final db = await DatabaseHelper.instance.database;

    await db.transaction((txn) async {
      // 清空该门店的所有库存数据
      await txn.delete('batches', where: 'store_id = ?', whereArgs: [storeId]);
      await txn.delete('inventory_transactions', where: 'store_id = ?', whereArgs: [storeId]);
      await txn.delete('products', where: 'store_id = ?', whereArgs: [storeId]);

      final now = DateTime.now().toIso8601String();

      for (final record in records) {
        // 查找或创建产品
        var products = await txn.query(
          'products',
          where: 'name = ? AND store_id = ?',
          whereArgs: [record.productName, storeId],
        );

        int productId;
        if (products.isEmpty) {
          productId = await txn.insert('products', {
            'name': record.productName,
            'spec_per_box': record.specPerBox,
            'store_id': storeId,
            'created_at': now,
            'updated_at': now,
          });
        } else {
          productId = products.first['id'] as int;
        }

        // 插入批次
        final batchId = await txn.insert('batches', {
          'product_id': productId,
          'batch_code': record.batchCode ?? '',
          'production_date': record.productionDate ?? '',
          'shelf_life_days': 0,
          'expiry_date': record.expiryDate ?? '',
          'quantity_bottles': record.quantityBottles,
          'store_id': storeId,
          'created_at': now,
          'updated_at': now,
        });

        // 插入初始库存流水
        await txn.insert('inventory_transactions', {
          'type': 'in',
          'product_id': productId,
          'batch_id': batchId,
          'quantity_bottles': record.quantityBottles,
          'unit': 'box',
          'store_id': storeId,
          'note': '初始导入',
          'created_at': now,
        });
      }
    });
  }

  /// 盘点对比模式：生成一条盘点记录，不修改库存
  static Future<int> createCheckRecord({
    required int storeId,
    required List<ImportedRecord> records,
    String? notes,
  }) async {
    if (storeId <= 0) {
      throw Exception('请选择一个门店进行盘点');
    }

    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();
    final today = now.substring(0, 10);

    // 查询系统库存
    final systemData = await db.rawQuery('''
      SELECT p.name AS product_name, b.batch_code, b.quantity_bottles, p.spec_per_box
      FROM batches b
      INNER JOIN products p ON p.id = b.product_id
      WHERE b.store_id = ? AND b.quantity_bottles > 0
      ORDER BY p.name, b.batch_code
    ''', [storeId]);

    // 构建系统库存 Map: {productName_batchCode: quantity}
    final Map<String, int> systemMap = {};
    final Map<String, int> specMap = {};
    for (final row in systemData) {
      final key = '${row['product_name']}_${row['batch_code']}';
      systemMap[key] = row['quantity_bottles'] as int;
      specMap[row['product_name'] as String] = row['spec_per_box'] as int;
    }

    // 构建导入数据 Map
    final Map<String, int> importMap = {};
    for (final record in records) {
      final key = '${record.productName}_${record.batchCode ?? ''}';
      importMap[key] = (importMap[key] ?? 0) + record.quantityBottles;
      if (!specMap.containsKey(record.productName)) {
        specMap[record.productName] = record.specPerBox;
      }
    }

    // 合并所有 key
    final allKeys = <String>{...systemMap.keys, ...importMap.keys};

    // 创建盘点记录
    final checkId = await db.insert('inventory_checks', {
      'store_id': storeId,
      'check_date': today,
      'status': 'pending',
      'notes': notes,
      'created_at': now,
    });

    // 插入盘点明细
    for (final key in allKeys) {
      final parts = key.split('_');
      final productName = parts.sublist(0, parts.length - 1).join('_');
      final batchCode = parts.last;
      final systemQty = systemMap[key] ?? 0;
      final importQty = importMap[key] ?? 0;
      final diff = importQty - systemQty;
      final spec = specMap[productName] ?? 12;

      await db.insert('check_items', {
        'check_id': checkId,
        'product_name': productName,
        'batch_code': batchCode,
        'spec_per_box': spec,
        'system_quantity': systemQty,
        'actual_quantity': importQty,
        'difference': diff,
        'is_updated': 0,
        'created_at': now,
      });
    }

    return checkId;
  }

  /// 以企业版为准：盘点完成，库存不变
  static Future<void> finalizeAsEnterprise(int checkId) async {
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'inventory_checks',
      {'status': 'done'},
      where: 'id = ?',
      whereArgs: [checkId],
    );
  }

  /// 以导入数据为准：用导入数据覆盖库存
  static Future<void> finalizeAsImport(int checkId) async {
    final db = await DatabaseHelper.instance.database;

    final checkData = await db.query('inventory_checks', where: 'id = ?', whereArgs: [checkId]);
    if (checkData.isEmpty) throw Exception('盘点记录不存在');
    final storeId = checkData.first['store_id'] as int;

    final items = await db.query('check_items', where: 'check_id = ?', whereArgs: [checkId]);

    await db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      for (final item in items) {
        final productName = item['product_name'] as String;
        final batchCode = item['batch_code'] as String;
        final actualQty = item['actual_quantity'] as int;
        final spec = item['spec_per_box'] as int;

        // 查找产品
        var products = await txn.query(
          'products',
          where: 'name = ? AND store_id = ?',
          whereArgs: [productName, storeId],
        );

        int productId;
        if (products.isEmpty) {
          productId = await txn.insert('products', {
            'name': productName,
            'spec_per_box': spec,
            'store_id': storeId,
            'created_at': now,
            'updated_at': now,
          });
        } else {
          productId = products.first['id'] as int;
        }

        // 更新或插入批次
        var existingBatches = await txn.query(
          'batches',
          where: 'product_id = ? AND batch_code = ? AND store_id = ?',
          whereArgs: [productId, batchCode, storeId],
        );

        if (existingBatches.isNotEmpty) {
          final existingBatch = existingBatches.first;
          final oldQty = existingBatch['quantity_bottles'] as int;
          final diff = actualQty - oldQty;

          await txn.update(
            'batches',
            {'quantity_bottles': actualQty, 'updated_at': now},
            where: 'id = ?',
            whereArgs: [existingBatch['id']],
          );

          // 记录调整流水
          if (diff != 0) {
            await txn.insert('inventory_transactions', {
              'type': diff > 0 ? 'in' : 'out',
              'product_id': productId,
              'batch_id': existingBatch['id'],
              'quantity_bottles': diff.abs(),
              'unit': 'box',
              'store_id': storeId,
              'note': '盘点调整（以导入为准）',
              'created_at': now,
            });
          }
        } else {
          // 新增批次
          final batchId = await txn.insert('batches', {
            'product_id': productId,
            'batch_code': batchCode,
            'production_date': '',
            'shelf_life_days': 0,
            'expiry_date': '',
            'quantity_bottles': actualQty,
            'store_id': storeId,
            'created_at': now,
            'updated_at': now,
          });

          if (actualQty > 0) {
            await txn.insert('inventory_transactions', {
              'type': 'in',
              'product_id': productId,
              'batch_id': batchId,
              'quantity_bottles': actualQty,
              'unit': 'box',
              'store_id': storeId,
              'note': '盘点新增（以导入为准）',
              'created_at': now,
            });
          }
        }
      }

      // 标记盘点完成
      await txn.update(
        'inventory_checks',
        {'status': 'done'},
        where: 'id = ?',
        whereArgs: [checkId],
      );
    });
  }
}
