import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:intl/intl.dart';
import '../config/constants.dart';

class BackupManager {
  BackupManager._();

  /// Backup the current database to backups/ directory and Downloads/.
  /// Returns the Downloads file path.
  static Future<String> backup() async {
    final dbPath = await getDatabasesPath();
    final source = p.join(dbPath, AppConstants.databaseName);

    // Save to app backup dir
    final backupDir = await _getBackupDir();
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final fileName = '${AppConstants.databaseName}_$timestamp';
    final appDestination = p.join(backupDir.path, fileName);
    await File(source).copy(appDestination);

    // Also copy to Downloads directory
    final downloadsDir = Directory('/storage/emulated/0/Download/warehouse_backups');
    if (!await downloadsDir.exists()) {
      await downloadsDir.create(recursive: true);
    }
    final downloadsPath = p.join(downloadsDir.path, fileName);
    await File(source).copy(downloadsPath);

    return downloadsPath;
  }

  /// Restore database from a backup file.
  /// Returns true on success.
  static Future<bool> restore(String backupPath) async {
    try {
      final backupFile = File(backupPath);
      if (!await backupFile.exists()) return false;

      final dbPath = await getDatabasesPath();
      final destination = p.join(dbPath, AppConstants.databaseName);

      // Close current database connection first
      await databaseFactory.deleteDatabase(destination);

      await backupFile.copy(destination);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// List all backup files sorted by modification time (newest first).
  static Future<List<FileSystemEntity>> listBackups() async {
    final backupDir = await _getBackupDir();
    final entities = await backupDir.list().toList();

    entities.sort((a, b) {
      final aStat = a.statSync();
      final bStat = b.statSync();
      return bStat.modified.compareTo(aStat.modified);
    });

    return entities;
  }

  static Future<Directory> _getBackupDir() async {
    final appDir = await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(appDir.path, 'backups'));
    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }
    return backupDir;
  }
}
