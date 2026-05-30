import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import '../database/database_helper.dart';

class ExcelExporter {
  /// 导出现有库存表，返回文件路径
  static Future<String> exportInventory() async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now();
    final dateStr =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';

    final excel = Excel.createExcel();
    excel.delete('Sheet1');

    // 标题行样式
    final headerStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#2C3E50'),
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      fontSize: 12,
    );

    // ── Sheet1：库存汇总 ──
    final Sheet summarySheet = excel['库存汇总'];
    final headers = [
      '序号', '酒水名称', '装箱规格', '库存(箱)', '库存(瓶)',
      '库存合计(瓶)', '预警线(箱)', '预警状态', '最早到期日', '效期状态'
    ];
    for (int i = 0; i < headers.length; i++) {
      final cell = summarySheet.cell(
          CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(headers[i]);
      cell.cellStyle = headerStyle;
    }

    final summaryData = await db.rawQuery('''
      SELECT p.id, p.name, p.spec_per_box, p.low_stock_threshold,
             COALESCE(SUM(b.quantity_bottles), 0) as total_bottles,
             MIN(b.expiry_date) as earliest_expiry
      FROM products p
      LEFT JOIN batches b ON p.id = b.product_id
      GROUP BY p.id, p.name, p.spec_per_box, p.low_stock_threshold
      ORDER BY p.name ASC
    ''');

    final today = DateTime(now.year, now.month, now.day);

    for (int i = 0; i < summaryData.length; i++) {
      final row = summaryData[i];
      final totalBottles = (row['total_bottles'] as int?) ?? 0;
      final specPerBox = (row['spec_per_box'] as int?) ?? 12;
      final threshold = (row['low_stock_threshold'] as int?) ?? 0;
      final boxes = totalBottles ~/ specPerBox;
      final remainBottles = totalBottles % specPerBox;
      final earliestExpiry = (row['earliest_expiry'] as String?) ?? '-';

      String stockStatus = '正常';
      if (threshold > 0 && totalBottles <= threshold) {
        stockStatus = '紧缺';
      }

      String expiryStatus = '-';
      if (earliestExpiry != '-' && earliestExpiry.length >= 10) {
        try {
          final expDate = DateTime.parse(earliestExpiry.substring(0, 10));
          final expDay = DateTime(expDate.year, expDate.month, expDate.day);
          final diff = expDay.difference(today).inDays;
          if (diff < 0) {
            expiryStatus = '已过期';
          } else if (diff <= 30) {
            expiryStatus = '临期($diff天)';
          } else {
            expiryStatus = '正常';
          }
        } catch (_) {}
      }

      final rowIndex = i + 1;
      final values = <dynamic>[
        rowIndex,
        row['name'] ?? '',
        '每箱$specPerBox瓶',
        boxes,
        remainBottles,
        totalBottles,
        threshold > 0 ? (threshold ~/ specPerBox) : '不预警',
        stockStatus,
        earliestExpiry.length >= 10 ? earliestExpiry.substring(0, 10) : '-',
        expiryStatus,
      ];

      for (int j = 0; j < values.length; j++) {
        final cell = summarySheet.cell(
            CellIndex.indexByColumnRow(columnIndex: j, rowIndex: rowIndex));
        final val = values[j];
        cell.value = val is int ? IntCellValue(val) : TextCellValue(val.toString());

        if (stockStatus == '紧缺' || expiryStatus == '已过期') {
          cell.cellStyle = CellStyle(
            backgroundColorHex: ExcelColor.fromHexString('#FFF0F0'),
          );
        }
      }
    }

    final colWidths = <double>[8, 25, 15, 10, 10, 12, 12, 12, 15, 15];
    for (int i = 0; i < colWidths.length; i++) {
      summarySheet.setColumnWidth(i, colWidths[i]);
    }

    // ── Sheet2：批次明细 ──
    final Sheet batchSheet = excel['批次明细'];
    final batchHeaders = [
      '序号', '酒水名称', '批次号', '生产日期', '到期日期',
      '库存(箱)', '库存(瓶)', '效期状态'
    ];
    for (int i = 0; i < batchHeaders.length; i++) {
      final cell = batchSheet.cell(
          CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(batchHeaders[i]);
      cell.cellStyle = headerStyle;
    }

    final batchData = await db.rawQuery('''
      SELECT b.batch_code, b.production_date, b.expiry_date, b.quantity_bottles,
             p.name as product_name, p.spec_per_box
      FROM batches b
      INNER JOIN products p ON b.product_id = p.id
      WHERE b.quantity_bottles > 0
      ORDER BY p.name ASC, b.expiry_date ASC
    ''');

    for (int i = 0; i < batchData.length; i++) {
      final row = batchData[i];
      final qty = (row['quantity_bottles'] as int?) ?? 0;
      final spec = (row['spec_per_box'] as int?) ?? 12;
      final expStr = (row['expiry_date'] as String?) ?? '';

      String expiryStatus = '-';
      if (expStr.length >= 10) {
        try {
          final diff = DateTime.parse(expStr.substring(0, 10))
              .difference(today).inDays;
          if (diff < 0) {
            expiryStatus = '已过期';
          } else if (diff <= 30) {
            expiryStatus = '临期($diff天)';
          } else {
            expiryStatus = '正常';
          }
        } catch (_) {}
      }

      final rowIndex = i + 1;
      final values = <dynamic>[
        rowIndex,
        row['product_name'] ?? '',
        row['batch_code'] ?? '',
        (row['production_date'] as String? ?? '').length >= 10
            ? (row['production_date'] as String).substring(0, 10)
            : '-',
        expStr.length >= 10 ? expStr.substring(0, 10) : '-',
        qty ~/ spec,
        qty % spec,
        expiryStatus,
      ];

      for (int j = 0; j < values.length; j++) {
        final cell = batchSheet.cell(
            CellIndex.indexByColumnRow(columnIndex: j, rowIndex: rowIndex));
        final val = values[j];
        cell.value = val is int ? IntCellValue(val) : TextCellValue(val.toString());
      }
    }

    final batchColWidths = <double>[8, 25, 18, 15, 15, 10, 10, 15];
    for (int i = 0; i < batchColWidths.length; i++) {
      batchSheet.setColumnWidth(i, batchColWidths[i]);
    }

    // ── 保存文件到手机「下载」文件夹 ──
    final fileName = '库存报表_${dateStr}_$timeStr.xlsx';

    String filePath;
    try {
      final downloads = Directory('/storage/emulated/0/Download');
      if (!await downloads.exists()) {
        await downloads.create(recursive: true);
      }
      filePath = '${downloads.path}/$fileName';
    } catch (_) {
      final dir = await getApplicationDocumentsDirectory();
      filePath = '${dir.path}/$fileName';
    }

    final fileBytes = excel.save();
    if (fileBytes == null) {
      throw Exception('Excel 生成失败');
    }

    await File(filePath).writeAsBytes(fileBytes);
    return filePath;
  }
}
