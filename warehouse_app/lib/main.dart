import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'database/database_helper.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await DatabaseHelper.instance.database;
  } catch (e) {
    debugPrint('数据库初始化失败: $e');
  }

  // ===== 临时调试 =====
  final db = await DatabaseHelper.instance.database;
  final allBatches = await db.rawQuery('SELECT id, product_id, production_date, expiry_date, quantity_bottles FROM batches');
  for (final b in allBatches) {
    debugPrint('批次数据 => id:${b['id']} prod:${b['production_date']} exp:${b['expiry_date']} qty:${b['quantity_bottles']} exp类型:${b['expiry_date'].runtimeType} exp长度:${(b['expiry_date']?.toString() ?? '').length}');
  }
  debugPrint('今天: ${DateTime.now()}');
  // ===== 调试结束 =====

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  runApp(
    const ProviderScope(
      child: WarehouseApp(),
    ),
  );
}
