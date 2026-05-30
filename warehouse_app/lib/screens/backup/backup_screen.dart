import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../../config/theme.dart';
import '../../utils/backup_manager.dart';
import '../../widgets/confirm_dialog.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  List<FileSystemEntity> _backups = [];
  bool _loading = true;
  bool _backingUp = false;
  bool _restoring = false;

  @override
  void initState() {
    super.initState();
    _loadBackups();
  }

  Future<void> _loadBackups() async {
    setState(() => _loading = true);
    try {
      final backups = await BackupManager.listBackups();
      if (mounted) setState(() => _backups = backups);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _doBackup() async {
    setState(() => _backingUp = true);
    try {
      final path = await BackupManager.backup();
      await _loadBackups();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已备份至: $path'),
          backgroundColor: AppTheme.successColor,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('备份失败: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  Future<void> _doRestore() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['db'],
    );

    if (result == null || result.files.single.path == null) return;

    if (!mounted) return;
    final confirmed = await ConfirmDialog.show(
      context,
      title: '恢复数据',
      content: '恢复将覆盖当前数据，确认？',
      confirmText: '确认恢复',
      isDanger: true,
    );

    if (!confirmed || !mounted) return;

    setState(() => _restoring = true);
    try {
      final success =
          await BackupManager.restore(result.files.single.path!);
      if (!mounted) return;

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('恢复成功，请重启应用'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('恢复失败，请检查文件格式'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('恢复失败: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _deleteBackup(String path) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: '删除备份',
      content: '确定删除此备份文件？',
      confirmText: '删除',
      isDanger: true,
    );

    if (!confirmed) return;

    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
        await _loadBackups();
      }
    } catch (_) {}
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _formatTime(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('数据备份')),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _backingUp ? null : _doBackup,
                      icon: _backingUp
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.backup),
                      label: Text(_backingUp ? '备份中...' : '备份数据'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: _restoring ? null : _doRestore,
                      icon: _restoring
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.restore),
                      label: Text(_restoring ? '恢复中...' : '恢复数据'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Text(
                  '历史备份',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (!_loading)
                  Text('共 ${_backups.length} 个',
                      style: const TextStyle(
                          color: AppTheme.textSecondary, fontSize: 13)),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _backups.isEmpty
                    ? const Center(child: Text('暂无备份文件'))
                    : RefreshIndicator(
                        onRefresh: _loadBackups,
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 4),
                          itemCount: _backups.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final entity = _backups[index];
                            final file = File(entity.path);
                            final stat = file.statSync();
                            final name = entity.path.split('/').last;
                            final size = _formatSize(stat.size);
                            final time = _formatTime(stat.modified);

                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                  vertical: 4, horizontal: 4),
                              title: Text(name,
                                  style: const TextStyle(fontSize: 13),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              subtitle: Text('$size  |  $time',
                                  style: const TextStyle(fontSize: 12)),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    size: 20, color: Colors.red),
                                onPressed: () =>
                                    _deleteBackup(entity.path),
                              ),
                              dense: true,
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
