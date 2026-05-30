import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vibration/vibration.dart';
import '../../config/theme.dart';
import '../../config/constants.dart';
import '../../providers/risk_dashboard_provider.dart';
import '../../providers/ledger_provider.dart';
import '../../providers/store_provider.dart';
import '../../database/database_helper.dart';
import '../../utils/quantity_converter.dart';
import '../../utils/excel_exporter.dart';
import 'widgets/risk_detail_sheet.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _hasVibrated = false;
  bool _isExporting = false;

  Future<void> _exportExcel() async {
    if (_isExporting) return;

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
      final filePath = await ExcelExporter.exportInventory();

      if (mounted) {
        HapticFeedback.lightImpact();
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green),
                SizedBox(width: 8),
                Text('导出成功'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('文件已保存至：'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    filePath,
                    style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('请在手机「文件管理」→「下载」中查看',
                    style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 8),
                const Text('包含：'),
                const Text('• 库存汇总表', style: TextStyle(fontSize: 13)),
                const Text('• 批次明细表', style: TextStyle(fontSize: 13)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('确定'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      debugPrint('导出失败: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('导出失败: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _maybeVibrate(int expired, int nearExpiry) {
    if (_hasVibrated) return;
    if (expired > 0 || nearExpiry > 0) {
      _hasVibrated = true;
      try {
        Vibration.vibrate(duration: 200);
      } catch (_) {}
    }
  }

  void _showStorePicker() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => const _StorePickerDialog(),
    );
  }

  Future<void> _addStoreDialog() async {
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加门店'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: '门店名称',
            hintText: '例如：天河路店',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, nameController.text.trim()),
            child: const Text('添加'),
          ),
        ],
      ),
    );

    if (name != null && name.isNotEmpty) {
      try {
        await addStore(name);
        if (mounted) {
          ref.invalidate(storeListProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('门店「$name」已添加')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('添加失败: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(riskDashboardProvider);
    final recentAsync = ref.watch(recentTransactionsProvider);
    final storeId = ref.watch(currentStoreIdProvider);
    final storeName = ref.watch(storeNameProvider);

    final expiredCount = dashboardAsync.valueOrNull?.expiredCount ?? 0;
    final nearCount = dashboardAsync.valueOrNull?.nearExpiryCount ?? 0;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeVibrate(expiredCount, nearCount);
    });

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.store_outlined),
          tooltip: '切换门店',
          onPressed: _showStorePicker,
        ),
        title: GestureDetector(
          onTap: _showStorePicker,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(storeName),
              const SizedBox(width: 4),
              const Icon(Icons.arrow_drop_down, size: 20),
            ],
          ),
        ),
        actions: [
          _isExporting
              ? const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : IconButton(
                  icon: const Icon(Icons.file_download),
                  tooltip: '导出库存',
                  onPressed: _exportExcel,
                ),
          IconButton(
            icon: const Icon(Icons.backup_outlined),
            tooltip: '数据备份',
            onPressed: () => Navigator.of(context).pushNamed('/backup'),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: '设置',
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            dashboardAsync.when(
              loading: () => const Card(
                margin: EdgeInsets.zero,
                child: SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                ),
              ),
              error: (e, _) => Card(
                margin: EdgeInsets.zero,
                child: SizedBox(
                  height: 80,
                  child: Center(child: Text('看板加载失败: $e')),
                ),
              ),
              data: (dashboard) => _buildRiskBoard(dashboard),
            ),
            const SizedBox(height: 20),
            _buildFunctionGrid(storeId),
            const SizedBox(height: 20),
            _buildRecentChanges(recentAsync),
          ],
        ),
      ),
    );
  }

  Widget _buildRiskBoard(RiskDashboardData dashboard) {
    return Row(
      children: [
        Expanded(child: _buildRiskCard(
          icon: Icons.warning_amber_rounded,
          count: dashboard.expiredCount,
          label: '已过期',
          color: Colors.red,
          items: dashboard.expiredItems,
          type: 'expiry',
        )),
        const SizedBox(width: 8),
        Expanded(child: _buildRiskCard(
          icon: Icons.access_time,
          count: dashboard.nearExpiryCount,
          label: '临期',
          color: Colors.orange,
          items: dashboard.nearExpiryItems,
          type: 'expiry',
        )),
        const SizedBox(width: 8),
        Expanded(child: _buildRiskCard(
          icon: Icons.inventory_2_outlined,
          count: dashboard.lowStockCount,
          label: '库存紧缺',
          color: Colors.blue,
          items: dashboard.lowStockItems,
          type: 'stock',
        )),
      ],
    );
  }

  Widget _buildRiskCard({
    required IconData icon,
    required int count,
    required String label,
    required Color color,
    required List<Map<String, dynamic>> items,
    required String type,
  }) {
    return GestureDetector(
      onTap: count > 0
          ? () => RiskDetailSheet.show(
                context,
                title: label,
                color: color,
                items: items,
                type: type,
              )
          : null,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, size: 28, color: color),
              const SizedBox(height: 8),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: count > 0 ? color : Colors.grey,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  color: count > 0 ? color : Colors.grey,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(height: 6),
                Text(
                  '点击查看详情',
                  style: TextStyle(fontSize: 11, color: color.withValues(alpha: 0.7)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFunctionGrid(int storeId) {
    final isGlobal = storeId == 0;

    // 总统计模式：只显示只读功能
    // 门店模式：显示全部功能
    final entries = <_GridEntry>[
      if (!isGlobal) ...[
        _GridEntry('入库登记', Icons.inventory_2_outlined, '/stock-in'),
        _GridEntry('货品出库', Icons.outbox_outlined, '/stock-out'),
        _GridEntry('库存报损', Icons.report_problem_outlined, '/damage'),
      ],
      _GridEntry('效期查询', Icons.date_range_outlined, '/expiry'),
      _GridEntry('库存台账', Icons.receipt_long_outlined, '/ledger'),
      if (isGlobal) ...[
        _GridEntry('调拨管理', Icons.swap_horiz_outlined, '/transfer'),
        _GridEntry('导入数据', Icons.file_upload_outlined, '/import'),
        _GridEntry('盘点管理', Icons.assignment_outlined, '/check'),
      ] else ...[
        _GridEntry('调拨管理', Icons.swap_horiz_outlined, '/transfer'),
        _GridEntry('导入数据', Icons.file_upload_outlined, '/import'),
        _GridEntry('盘点管理', Icons.assignment_outlined, '/check'),
      ],
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.0,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        return InkWell(
          onTap: () => Navigator.of(context).pushNamed(entry.route),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.cardColor,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(entry.icon, size: 32, color: AppTheme.primaryColor),
                const SizedBox(height: 8),
                Text(
                  entry.label,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRecentChanges(
      AsyncValue<List<TransactionHistoryItem>> recentAsync) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '最近变动',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed('/ledger'),
                  child: const Text('更多 →'),
                ),
              ],
            ),
            recentAsync.when(
              loading: () => const SizedBox(
                height: 80,
                child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              error: (_, _) => const Text('加载失败'),
              data: (items) {
                final display = items.take(10).toList();
                if (display.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('暂无变动记录',
                        style: TextStyle(color: AppTheme.textSecondary)),
                  );
                }
                return Column(
                  children: display.map((item) {
                    final timeStr = item.createdAt.length >= 16
                        ? item.createdAt.substring(5, 16)
                        : item.createdAt;
                    final (Color tagColor, String label) =
                        _transactionStyle(item.type);
                    final sign = item.isPositive ? '+' : '-';

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Text(timeStr,
                              style: const TextStyle(fontSize: 12)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: tagColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(label,
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: tagColor)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(item.productName,
                                overflow: TextOverflow.ellipsis),
                          ),
                          Text(
                            '$sign${QuantityConverter.formatWithUnit(item.quantityBottles, item.specPerBox, item.unit)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: item.isPositive
                                  ? const Color(0xFF27AE60)
                                  : const Color(0xFFE74C3C),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  (Color, String) _transactionStyle(String type) {
    return switch (type) {
      'in' => (const Color(0xFF27AE60), '入库'),
      'out' => (const Color(0xFF2980B9), '出库'),
      'damage' => (const Color(0xFFE74C3C), '报损'),
      'transfer' => (const Color(0xFF8E44AD), '调拨'),
      _ => (Colors.grey, type),
    };
  }
}

class _StorePickerDialog extends ConsumerWidget {
  const _StorePickerDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storeId = ref.watch(currentStoreIdProvider);
    final storesAsync = ref.watch(storeListProvider);

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.5,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.store, size: 20),
                const SizedBox(width: 8),
                const Text(
                  '选择门店',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // 总统计
          ListTile(
            leading: const Icon(Icons.analytics_outlined),
            title: const Text('📊 总统计'),
            trailing: storeId == 0 ? const Icon(Icons.check, color: Colors.green) : null,
            selected: storeId == 0,
            onTap: () {
              ref.read(currentStoreIdProvider.notifier).state = 0;
              Navigator.pop(context);
            },
          ),
          const Divider(),
          Expanded(
            child: storesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
              error: (e, _) => Center(child: Text('加载失败: $e')),
              data: (stores) => ListView(
                children: stores.map((store) {
                  final isSelected = store.id == storeId;
                  return ListTile(
                    leading: const Icon(Icons.store_outlined),
                    title: Text(store.name),
                    trailing: isSelected
                        ? const Icon(Icons.check, color: Colors.green)
                        : null,
                    selected: isSelected,
                    onTap: () {
                      ref.read(currentStoreIdProvider.notifier).state = store.id;
                      Navigator.pop(context);
                    },
                  );
                }).toList(),
              ),
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('添加门店'),
                    onPressed: () {
                      Navigator.pop(context);
                      // Trigger add store from HomeScreen
                      final homeState = context.findAncestorStateOfType<_HomeScreenState>();
                      homeState?._addStoreDialog();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    label: const Text('门店管理'),
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.of(context).pushNamed('/store-management');
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GridEntry {
  final String label;
  final IconData icon;
  final String route;

  const _GridEntry(this.label, this.icon, this.route);
}
