import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import '../config/constants.dart';

class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, AppConstants.databaseName);

    return await openDatabase(
      path,
      version: AppConstants.databaseVersion,
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA journal_mode=WAL');
        await db.rawQuery('PRAGMA synchronous=NORMAL');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: (db) async {
        // 修复斜杠格式 2026/05/31 → 2026-05-31
        await db.execute("""
          UPDATE batches
          SET expiry_date = REPLACE(expiry_date, '/', '-')
          WHERE expiry_date LIKE '%/%'
        """);
        await db.execute("""
          UPDATE batches
          SET production_date = REPLACE(production_date, '/', '-')
          WHERE production_date LIKE '%/%'
        """);

        // 兼容已有数据库：加 low_stock_threshold 字段
        try {
          await db.execute(
            'ALTER TABLE products ADD COLUMN low_stock_threshold INTEGER NOT NULL DEFAULT 0'
          );
        } catch (_) {
          // 字段已存在则忽略
        }

        // 兼容已有数据库：加 unit 字段
        try {
          await db.execute(
            'ALTER TABLE inventory_transactions ADD COLUMN unit TEXT NOT NULL DEFAULT \'box\''
          );
        } catch (_) {
          // 字段已存在则忽略
        }

        // 兼容已有数据库：加 store_id 字段（处理旧版创建时漏掉 store_id 的情况）
        try {
          await db.execute('ALTER TABLE products ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE batches ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE inventory_transactions ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE transfers ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
        } catch (_) {}
      },
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        spec_per_box INTEGER NOT NULL DEFAULT 1,
        low_stock_threshold INTEGER NOT NULL DEFAULT 0,
        store_id INTEGER NOT NULL DEFAULT 0,
        location TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE batches (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        batch_code TEXT NOT NULL,
        production_date TEXT NOT NULL,
        shelf_life_days INTEGER NOT NULL,
        expiry_date TEXT NOT NULL,
        quantity_bottles INTEGER NOT NULL DEFAULT 0,
        store_id INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (product_id) REFERENCES products(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE inventory_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL CHECK(type IN ('in','out','damage','transfer')),
        product_id INTEGER NOT NULL,
        batch_id INTEGER NOT NULL,
        quantity_bottles INTEGER NOT NULL,
        unit TEXT NOT NULL DEFAULT 'box',
        store_id INTEGER NOT NULL DEFAULT 0,
        operator TEXT,
        note TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (product_id) REFERENCES products(id),
        FOREIGN KEY (batch_id) REFERENCES batches(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE transfers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        batch_id INTEGER NOT NULL,
        quantity_bottles INTEGER NOT NULL,
        store_id INTEGER NOT NULL DEFAULT 0,
        from_location TEXT,
        to_location TEXT,
        note TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (product_id) REFERENCES products(id),
        FOREIGN KEY (batch_id) REFERENCES batches(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    final batch = db.batch();
    batch.insert('settings', {'key': 'store_name', 'value': '我的仓库'});
    batch.insert('settings', {'key': 'near_expiry_days', 'value': '30'});
    await batch.commit(noResult: true);

    // v6: 门店表
    await db.execute('''
      CREATE TABLE IF NOT EXISTS stores (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL
      )
    ''');
    // v6: 盘点记录表
    await db.execute('''
      CREATE TABLE IF NOT EXISTS inventory_checks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        store_id INTEGER NOT NULL,
        check_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        notes TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    // v6: 盘点明细表
    await db.execute('''
      CREATE TABLE IF NOT EXISTS check_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        check_id INTEGER NOT NULL,
        product_name TEXT NOT NULL,
        batch_code TEXT,
        spec_per_box INTEGER NOT NULL DEFAULT 12,
        system_quantity INTEGER NOT NULL DEFAULT 0,
        actual_quantity INTEGER NOT NULL DEFAULT 0,
        difference INTEGER NOT NULL DEFAULT 0,
        is_updated INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
    // 默认创建总统计门店
    await db.insert('stores', {'name': '默认门店', 'created_at': DateTime.now().toIso8601String().substring(0, 19)});

    await _createIndexes(db);
  }

  Future<void> _createIndexes(Database db) async {
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_batches_expiry ON batches(expiry_date, product_id, quantity_bottles)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_created ON inventory_transactions(created_at, type, product_id, batch_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_batches_product_id ON batches(product_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_batches_expiry_date ON batches(expiry_date)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_batches_quantity ON batches(quantity_bottles)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_created_at ON inventory_transactions(created_at DESC)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_type ON inventory_transactions(type)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transactions_product_id ON inventory_transactions(product_id)');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createIndexes(db);
    }
    if (oldVersion < 3) {
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_batches_product_id ON batches(product_id)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_batches_expiry_date ON batches(expiry_date)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_batches_quantity ON batches(quantity_bottles)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_transactions_created_at ON inventory_transactions(created_at DESC)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_transactions_type ON inventory_transactions(type)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_transactions_product_id ON inventory_transactions(product_id)');
    }
    if (oldVersion < 4) {
      try {
        await db.execute(
          'ALTER TABLE products ADD COLUMN low_stock_threshold INTEGER NOT NULL DEFAULT 0'
        );
      } catch (_) {}
    }
    if (oldVersion < 5) {
      try {
        await db.execute(
          'ALTER TABLE inventory_transactions ADD COLUMN unit TEXT NOT NULL DEFAULT \'box\''
        );
      } catch (_) {}
    }
    if (oldVersion < 6) {
      // 门店表
      await db.execute('''
        CREATE TABLE IF NOT EXISTS stores (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL UNIQUE,
          created_at TEXT NOT NULL
        )
      ''');
      // 盘点记录表
      await db.execute('''
        CREATE TABLE IF NOT EXISTS inventory_checks (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          store_id INTEGER NOT NULL,
          check_date TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'pending',
          notes TEXT,
          created_at TEXT NOT NULL
        )
      ''');
      // 盘点明细表
      await db.execute('''
        CREATE TABLE IF NOT EXISTS check_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          check_id INTEGER NOT NULL,
          product_name TEXT NOT NULL,
          batch_code TEXT,
          spec_per_box INTEGER NOT NULL DEFAULT 12,
          system_quantity INTEGER NOT NULL DEFAULT 0,
          actual_quantity INTEGER NOT NULL DEFAULT 0,
          difference INTEGER NOT NULL DEFAULT 0,
          is_updated INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL
        )
      ''');
      // 给现有表加 store_id 字段
      try {
        await db.execute('ALTER TABLE products ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE batches ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE inventory_transactions ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE transfers ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
      // 默认创建总统计门店
      await db.insert('stores', {'name': '默认门店', 'created_at': DateTime.now().toIso8601String().substring(0, 19)});
    }
    if (oldVersion < 7) {
      // 为版本 >= 6 但数据库是在旧版 _onCreate（缺少 store_id）下创建的情况补加 store_id
      try {
        await db.execute('ALTER TABLE products ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE batches ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE inventory_transactions ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE transfers ADD COLUMN store_id INTEGER NOT NULL DEFAULT 0');
      } catch (_) {}
    }
  }

  Future<int> insert(String table, Map<String, dynamic> data) async {
    final db = await database;
    return await db.insert(table, data);
  }

  Future<List<Map<String, dynamic>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    final db = await database;
    return await db.query(
      table,
      distinct: distinct,
      columns: columns,
      where: where,
      whereArgs: whereArgs,
      groupBy: groupBy,
      having: having,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
  }

  Future<int> update(
    String table,
    Map<String, dynamic> data, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    final db = await database;
    return await db.update(table, data, where: where, whereArgs: whereArgs);
  }

  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    final db = await database;
    return await db.delete(table, where: where, whereArgs: whereArgs);
  }

  Future<Map<String, dynamic>?> getSetting(String key) async {
    final result = await query('settings', where: 'key = ?', whereArgs: [key]);
    return result.isNotEmpty ? result.first : null;
  }

  Future<void> setSetting(String key, String value) async {
    final existing = await getSetting(key);
    if (existing != null) {
      await update('settings', {'value': value}, where: 'key = ?', whereArgs: [key]);
    } else {
      await insert('settings', {'key': key, 'value': value});
    }
  }

  Future<void> close() async {
    final db = await database;
    db.close();
    _database = null;
  }
}
