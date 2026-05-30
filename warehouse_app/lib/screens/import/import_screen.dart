import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../config/theme.dart';
import '../../utils/excel_importer.dart';

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  String? _selectedFilePath;
  List<ImportedRecord>? _parsedRecords;
  bool _isImporting = false;
  bool _isParsing = false;
  String? _errorMessage;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('导入数据'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 说明
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, color: AppTheme.accentColor, size: 20),
                        const SizedBox(width: 8),
                        const Text('导入说明', style: TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text('1. 准备 Excel 文件，需包含"批次明细"Sheet'),
                    const Text('2. 列格式：序号 | 酒水名称 | 批次号 | 生产日期 | 到期日期 | 库存(箱) | 库存(瓶)'),
                    const Text('3. 可选"库存汇总"Sheet设置规格（每箱瓶数）'),
                    const SizedBox(height: 8),
                    Text(
                      '注意：导入会清空当前所有库存数据',
                      style: TextStyle(
                        color: AppTheme.errorColor,
                        fontWeight: FontWeight.w500,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 选择文件
            const Text('选择文件', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.file_open),
              label: Text(_selectedFilePath != null
                  ? _selectedFilePath!.split('/').last
                  : '选择 Excel 文件'),
              onPressed: _pickFile,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
            ),
            if (_isParsing) const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(),
            ),
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 20),

            // 预览
            if (_parsedRecords != null && _parsedRecords!.isNotEmpty) ...[
              const Text('预览', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: SizedBox(
                  height: 200,
                  child: ListView.builder(
                    itemCount: _parsedRecords!.length,
                    itemBuilder: (context, index) {
                      final record = _parsedRecords![index];
                      return ListTile(
                        dense: true,
                        title: Text(record.productName),
                        subtitle: Text('批次: ${record.batchCode ?? "无"} | ${record.quantityBottles}瓶'),
                        trailing: Text('规格: ${record.specPerBox}瓶/箱'),
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  '共 ${_parsedRecords!.length} 条记录',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
              const SizedBox(height: 16),

              // 确认导入按钮
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  icon: _isImporting
                      ? const SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_circle),
                  label: Text(_isImporting ? '导入中...' : '确认导入'),
                  onPressed: _isImporting ? null : _confirmImport,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _pickFile() async {
    final status = await Permission.storage.request();
    if (!status.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('需要存储权限才能选择文件，请在设置中授权'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    setState(() {
      _errorMessage = null;
      _isParsing = true;
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
      );

      if (result == null || result.files.isEmpty) {
        setState(() => _isParsing = false);
        return;
      }

      final filePath = result.files.single.path;
      if (filePath == null) {
        setState(() {
          _errorMessage = '无法读取文件路径';
          _isParsing = false;
        });
        return;
      }

      final records = await ExcelImporter.parseExcel(filePath);
      setState(() {
        _selectedFilePath = filePath;
        _parsedRecords = records;
        _isParsing = false;
        if (records.isEmpty) {
          _errorMessage = '未能从文件中解析到有效数据，请检查 Excel 格式';
        }
      });
    } catch (e) {
      setState(() {
        _errorMessage = '解析失败: $e';
        _isParsing = false;
      });
    }
  }

  Future<void> _confirmImport() async {
    if (_parsedRecords == null || _parsedRecords!.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认导入'),
        content: Text(
          '将清空当前所有库存，导入 ${_parsedRecords!.length} 条记录，\n此操作不可撤销，确定继续？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认导入'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isImporting = true);

    try {
      await ExcelImporter.importInitialData(_parsedRecords!);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('导入成功，共 ${_parsedRecords!.length} 条记录'),
            backgroundColor: AppTheme.successColor,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = '导入失败: $e';
          _isImporting = false;
        });
      }
    }
  }
}
