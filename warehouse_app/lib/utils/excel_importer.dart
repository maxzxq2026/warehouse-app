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
  static Future<List<ImportedRecord>> parseExcel(String filePath) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    final excel = excel_lib.Excel.decodeBytes(bytes);

    // 从 库存汇总 Sheet 获取 酒水名称→规格 映射
    final Map<String, int> specMap = {};
    final summarySheet = excel.tables['库存汇总'];
    if (summarySheet != null) {
      for (int i = 1; i < summarySheet.rows.length; i++) {
        final row = summarySheet.rows[i];
        if (row.length < 2) continue;
        final name = row[1]?.value?.toString().trim() ?? '';
        if (name.isEmpty) continue;
        final specStr = row.length > 2 ? row[2]?.value?.toString() ?? '' : '';
        final specMatch = RegExp(r'(\d+)').firstMatch(specStr);
        final spec = specMatch != null ? int.tryParse(specMatch.group(1) ?? '12') ?? 12 : 12;
        specMap[name] = spec;
      }
    }

    // 从 批次明细 Sheet 解析逐条批次数据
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

      final boxesStr = row.length > 5 ? row[5]?.value?.toString() ?? '0' : '0';
      final boxes = int.tryParse(boxesStr) ?? 0;

      final bottlesStr = row.length > 6 ? row[6]?.value?.toString() ?? '0' : '0';
      final bottles = int.tryParse(bottlesStr) ?? 0;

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

  /// 导入初始数据：清空所有库存，按 Excel 重建
  static Future<void> importInitialData(List<ImportedRecord> records) async {
    final db = await DatabaseHelper.instance.database;

    await db.transaction((txn) async {
      // 清空所有库存数据
      await txn.delete('batches');
      await txn.delete('inventory_transactions');
      await txn.delete('products');

      final now = DateTime.now().toIso8601String();

      for (final record in records) {
        // 查找或创建产品
        var products = await txn.query(
          'products',
          where: 'name = ?',
          whereArgs: [record.productName],
        );

        int productId;
        if (products.isEmpty) {
          productId = await txn.insert('products', {
            'name': record.productName,
            'spec_per_box': record.specPerBox,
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
          'note': '初始导入',
          'created_at': now,
        });
      }
    });
  }
}
