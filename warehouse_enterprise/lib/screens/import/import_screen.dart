import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../providers/store_provider.dart';
import '../../providers/ledger_provider.dart';
import '../../providers/risk_dashboard_provider.dart';
import '../../utils/excel_importer.dart';

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  int? _selectedStoreId;
  bool _isInitialDataMode = true;
  String? _selectedFilePath;
  List<ImportedRecord>? _parsedRecords;
  bool _isImporting = false;
  bool _isParsing = false;
  String? _errorMessage;

  @override
  Widget build(BuildContext context) {
    final storesAsync = ref.watch(storeListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('导入数据'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 门店选择
            const Text('选择门店', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            storesAsync.when(
              loading: () => const CircularProgressIndicator(strokeWidth: 2),
              error: (e, _) => Text('加载失败: $e'),
              data: (stores) {
                if (stores.isEmpty) {
                  return const Text('暂无可选门店，请先在首页添加门店');
                }
                return DropdownButtonFormField<int>(
                  initialValue: _selectedStoreId,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: '请选择门店',
                  ),
                  items: stores.map((store) {
                    return DropdownMenuItem(
                      value: store.id,
                      child: Text(store.name),
                    );
                  }).toList(),
                  onChanged: (val) {
                    setState(() {
                      _selectedStoreId = val;
                      _errorMessage = null;
                    });
                  },
                );
              },
            ),
            const SizedBox(height: 20),

            // 导入模式
            const Text('导入模式', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('初始数据'), icon: Icon(Icons.upload_file)),
                ButtonSegment(value: false, label: Text('盘点对比'), icon: Icon(Icons.compare_arrows)),
              ],
              selected: {_isInitialDataMode},
              onSelectionChanged: (set) {
                setState(() {
                  _isInitialDataMode = set.first;
                  _errorMessage = null;
                });
              },
            ),
            const SizedBox(height: 8),
            Text(
              _isInitialDataMode
                  ? '清空该门店所有库存，按导入文件重建'
                  : '不修改库存，生成盘点记录进行对比',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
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
                child: FilledButton.icon(
                  icon: _isImporting
                      ? const SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_circle),
                  label: Text(_isInitialDataMode ? '确认导入' : '生成盘点记录'),
                  onPressed: (_isImporting || _selectedStoreId == null) ? null : _confirmImport,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _pickFile() async {
    // 请求存储权限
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
    if (_selectedStoreId == null || _parsedRecords == null || _parsedRecords!.isEmpty) return;

    final confirm = _isInitialDataMode
        ? await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('确认导入'),
              content: Text(
                '将清空该门店所有库存，导入 ${_parsedRecords!.length} 条记录，\n确定继续？',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('确认导入'),
                ),
              ],
            ),
          )
        : true;

    if (confirm != true) return;

    setState(() => _isImporting = true);

    try {
      if (_isInitialDataMode) {
        await ExcelImporter.importInitialData(_selectedStoreId!, _parsedRecords!);
      } else {
        await ExcelImporter.createCheckRecord(
          storeId: _selectedStoreId!,
          records: _parsedRecords!,
        );
      }

      // 刷新相关 provider
      ref.invalidate(inventorySummaryProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(riskDashboardProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isInitialDataMode ? '导入成功' : '盘点记录已生成'),
            backgroundColor: Colors.green,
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
