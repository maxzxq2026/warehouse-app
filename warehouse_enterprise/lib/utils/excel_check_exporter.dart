import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import '../database/database_helper.dart';

class ExcelCheckExporter {
  /// 导出盘点报告
  static Future<String> exportCheckReport(int checkId, String storeName) async {
    final db = await DatabaseHelper.instance.database;

    // 读取盘点记录
    final checks = await db.query('inventory_checks', where: 'id = ?', whereArgs: [checkId]);
    if (checks.isEmpty) throw Exception('盘点记录不存在');

    // 读取盘点明细
    final items = await db.query('check_items', where: 'check_id = ?', whereArgs: [checkId]);

    final excel = Excel.createExcel();
    final sheet = excel['盘点报告'];

    // 标题行
    sheet.appendRow([
      TextCellValue('酒水名称'),
      TextCellValue('批次号'),
      TextCellValue('规格(瓶/箱)'),
      TextCellValue('系统数量(瓶)'),
      TextCellValue('实际数量(瓶)'),
      TextCellValue('差异(瓶)'),
      TextCellValue('状态'),
    ]);

    // 数据行
    for (final item in items) {
      final diff = item['difference'] as int;
      String status;
      if (diff < 0) {
        status = '盘亏';
      } else if (diff > 0) {
        status = '盘盈';
      } else {
        status = '一致';
      }

      sheet.appendRow([
        TextCellValue(item['product_name'] as String),
        TextCellValue(item['batch_code'] as String? ?? ''),
        IntCellValue(item['spec_per_box'] as int),
        IntCellValue(item['system_quantity'] as int),
        IntCellValue(item['actual_quantity'] as int),
        IntCellValue(diff),
        TextCellValue(status),
      ]);
    }

    // 保存到下载目录
    final directory = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${directory.path}/Download');
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }

    final now = DateTime.now();
    final filename = '盘点报告_${storeName}_${now.millisecondsSinceEpoch}.xlsx';
    final filePath = '${downloadDir.path}/$filename';
    final fileBytes = excel.save();
    if (fileBytes == null) throw Exception('生成Excel失败');
    await File(filePath).writeAsBytes(fileBytes);

    return filePath;
  }
}
