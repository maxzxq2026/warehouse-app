import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../providers/store_provider.dart';
import '../../providers/ledger_provider.dart';
import '../../providers/risk_dashboard_provider.dart';
import '../../database/database_helper.dart';
import '../../utils/excel_importer.dart';
import '../../utils/excel_check_exporter.dart';

class InventoryCheckScreen extends ConsumerStatefulWidget {
  const InventoryCheckScreen({super.key});

  @override
  ConsumerState<InventoryCheckScreen> createState() => _InventoryCheckScreenState();
}

class CheckComparisonItem {
  final String productName;
  final String batchCode;
  final int specPerBox;
  final int systemQuantity;
  final int actualQuantity;
  final int difference;

  CheckComparisonItem({
    required this.productName,
    required this.batchCode,
    required this.specPerBox,
    required this.systemQuantity,
    required this.actualQuantity,
    required this.difference,
  });

  String get status {
    if (difference < 0) return '盘亏';
    if (difference > 0) return '盘盈';
    return '一致';
  }
}

class _InventoryCheckScreenState extends ConsumerState<InventoryCheckScreen> {
  int? _selectedStoreId;
  String? _selectedFilePath;
  List<CheckComparisonItem>? _comparisonItems;
  int? _checkId;
  bool _isProcessing = false;
  bool _isLoading = false;
  bool _isExporting = false;
  String? _errorMessage;

  @override
  Widget build(BuildContext context) {
    final storesAsync = ref.watch(storeListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('盘点管理'),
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
                  return const Text('暂无可选门店');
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
                      _comparisonItems = null;
                    });
                  },
                );
              },
            ),
            const SizedBox(height: 20),

            // 选择文件
            const Text('选择盘点 Excel 文件', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.file_open),
              label: Text(_selectedFilePath != null
                  ? _selectedFilePath!.split('/').last
                  : '选择 Excel 文件'),
              onPressed: _pickAndCompare,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
            ),
            if (_isLoading) const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(),
            ),
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 20),

            // 对比结果
            if (_comparisonItems != null) ...[
              if (_checkId != null && _selectedStoreId != null)
                Text(
                  '盘点对比 — ${storesAsync.valueOrNull?.where((s) => s.id == _selectedStoreId).firstOrNull?.name ?? "门店"}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              if (_selectedFilePath != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '导入文件: ${_selectedFilePath!.split('/').last}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              const SizedBox(height: 12),

              // 汇总统计
              _buildSummary(),
              const SizedBox(height: 12),

              // 明细列表
              if (_comparisonItems!.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('无对比数据')),
                  ),
                )
              else
                ..._comparisonItems!.map((item) => _buildComparisonCard(item)),

              const SizedBox(height: 20),

              // 操作按钮
              if (_checkId != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('以企业版为准'),
                        onPressed: _isProcessing ? null : _finalizeEnterprise,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.upload_file),
                        label: const Text('以导入为准'),
                        onPressed: _isProcessing ? null : _finalizeImport,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.file_download_outlined),
                    label: const Text('导出盘点报告'),
                    onPressed: _isExporting ? null : _exportReport,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSummary() {
    if (_comparisonItems == null || _comparisonItems!.isEmpty) {
      return const SizedBox.shrink();
    }

    final loss = _comparisonItems!.where((i) => i.difference < 0).length;
    final gain = _comparisonItems!.where((i) => i.difference > 0).length;
    final match = _comparisonItems!.where((i) => i.difference == 0).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _summaryItem('盘亏', loss, Colors.red),
            _summaryItem('盘盈', gain, Colors.green),
            _summaryItem('一致', match, Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _summaryItem(String label, int count, Color color) {
    return Column(
      children: [
        Text(
          '$count',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color),
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }

  Widget _buildComparisonCard(CheckComparisonItem item) {
    Color bgColor;
    String icon;
    if (item.difference < 0) {
      bgColor = Colors.red.withValues(alpha: 0.05);
      icon = '❌';
    } else if (item.difference > 0) {
      bgColor = Colors.green.withValues(alpha: 0.05);
      icon = '✅';
    } else {
      bgColor = Colors.grey.withValues(alpha: 0.05);
      icon = '➖';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(icon, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.productName,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                Text(
                  '批次: ${item.batchCode}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text('系统: ${item.systemQuantity}瓶  '),
                Text('实际: ${item.actualQuantity}瓶  '),
                Text(
                  '差异: ${item.difference >= 0 ? '+' : ''}${item.difference}瓶',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: item.difference < 0
                        ? Colors.red
                        : item.difference > 0
                            ? Colors.green
                            : Colors.grey,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              item.status,
              style: TextStyle(
                fontSize: 12,
                color: item.difference < 0
                    ? Colors.red
                    : item.difference > 0
                        ? Colors.green
                        : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndCompare() async {
    if (_selectedStoreId == null) {
      setState(() => _errorMessage = '请先选择门店');
      return;
    }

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
      _isLoading = true;
      _comparisonItems = null;
      _checkId = null;
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
      );

      if (result == null || result.files.isEmpty) {
        setState(() => _isLoading = false);
        return;
      }

      final filePath = result.files.single.path;
      if (filePath == null) {
        setState(() {
          _errorMessage = '无法读取文件路径';
          _isLoading = false;
        });
        return;
      }

      // 解析 Excel
      final records = await ExcelImporter.parseExcel(filePath);
      if (records.isEmpty) {
        setState(() {
          _errorMessage = '未能从文件中解析到有效数据';
          _isLoading = false;
        });
        return;
      }

      // 查询系统库存
      final db = await DatabaseHelper.instance.database;
      final systemData = await db.rawQuery('''
        SELECT p.name AS product_name, b.batch_code, b.quantity_bottles, p.spec_per_box
        FROM batches b
        INNER JOIN products p ON p.id = b.product_id
        WHERE b.store_id = ? AND b.quantity_bottles > 0
        ORDER BY p.name, b.batch_code
      ''', [_selectedStoreId]);

      // 构建系统库存 Map
      final Map<String, int> systemMap = {};
      final Map<String, int> specMap = {};
      for (final row in systemData) {
        final key = '${row['product_name']}_${row['batch_code']}';
        systemMap[key] = row['quantity_bottles'] as int;
        specMap[row['product_name'] as String] = row['spec_per_box'] as int;
      }

      // 构建导入数据 Map
      final Map<String, int> importMap = {};
      for (final record in records) {
        final key = '${record.productName}_${record.batchCode ?? ''}';
        importMap[key] = (importMap[key] ?? 0) + record.quantityBottles;
        if (!specMap.containsKey(record.productName)) {
          specMap[record.productName] = record.specPerBox;
        }
      }

      // 合并所有 key
      final allKeys = <String>{...systemMap.keys, ...importMap.keys};

      final comparisons = <CheckComparisonItem>[];
      for (final key in allKeys) {
        final parts = key.split('_');
        final productName = parts.sublist(0, parts.length - 1).join('_');
        final batchCode = parts.last;
        final systemQty = systemMap[key] ?? 0;
        final importQty = importMap[key] ?? 0;
        final spec = specMap[productName] ?? 12;

        comparisons.add(CheckComparisonItem(
          productName: productName,
          batchCode: batchCode,
          specPerBox: spec,
          systemQuantity: systemQty,
          actualQuantity: importQty,
          difference: importQty - systemQty,
        ));
      }

      // 创建盘点记录
      final checkId = await ExcelImporter.createCheckRecord(
        storeId: _selectedStoreId!,
        records: records,
      );

      setState(() {
        _selectedFilePath = filePath;
        _comparisonItems = comparisons;
        _checkId = checkId;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = '处理失败: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _finalizeEnterprise() async {
    if (_checkId == null) return;

    setState(() => _isProcessing = true);
    try {
      await ExcelImporter.finalizeAsEnterprise(_checkId!);
      ref.invalidate(inventorySummaryProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(riskDashboardProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('盘点完成（以企业版为准）'), backgroundColor: Colors.green),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('操作失败: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _finalizeImport() async {
    if (_checkId == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认覆盖'),
        content: const Text('将以导入数据覆盖该门店的库存，确定继续？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认覆盖'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isProcessing = true);
    try {
      await ExcelImporter.finalizeAsImport(_checkId!);
      ref.invalidate(inventorySummaryProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(riskDashboardProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('盘点完成（以导入数据为准）'), backgroundColor: Colors.green),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('操作失败: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _exportReport() async {
    if (_checkId == null) return;

    final status = await Permission.storage.request();
    if (!status.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('需要存储权限才能导出文件，请在设置中授权'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    setState(() => _isExporting = true);

    try {
      final storeName = ref.read(storeListProvider).valueOrNull
          ?.where((s) => s.id == _selectedStoreId)
          .firstOrNull
          ?.name ?? '未知门店';

      final filePath = await ExcelCheckExporter.exportCheckReport(_checkId!, storeName);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('盘点报告已导出: $filePath'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出失败: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }
}
