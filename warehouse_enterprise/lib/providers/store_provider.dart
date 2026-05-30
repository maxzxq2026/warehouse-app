import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';

class Store {
  final int id;
  final String name;
  final String createdAt;

  const Store({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'created_at': createdAt,
  };
}

// 当前选中门店ID（0=总统计，>0=具体门店）
final currentStoreIdProvider = StateProvider<int>((ref) => 0);

// 门店列表
final storeListProvider = FutureProvider<List<Store>>((ref) async {
  final db = await DatabaseHelper.instance.database;
  final data = await db.rawQuery('SELECT * FROM stores ORDER BY name ASC');
  return data.map((row) => Store(
    id: row['id'] as int,
    name: row['name'] as String,
    createdAt: row['created_at'] as String,
  )).toList();
});

// 门店名称
final storeNameProvider = Provider<String>((ref) {
  final storeId = ref.watch(currentStoreIdProvider);
  if (storeId == 0) return '总统计';
  final stores = ref.watch(storeListProvider);
  return stores.when(
    data: (list) => list.where((s) => s.id == storeId).firstOrNull?.name ?? '未知门店',
    loading: () => '加载中...',
    error: (_, __) => '加载失败',
  );
});

Future<int> addStore(String name) async {
  final db = await DatabaseHelper.instance.database;
  final now = DateTime.now().toIso8601String().substring(0, 19);
  return await db.insert('stores', {'name': name, 'created_at': now});
}

Future<void> deleteStore(int storeId) async {
  final db = await DatabaseHelper.instance.database;
  await db.delete('stores', where: 'id = ?', whereArgs: [storeId]);
}
