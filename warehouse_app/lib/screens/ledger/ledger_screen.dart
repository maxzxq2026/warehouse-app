import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../config/theme.dart';
import '../../database/database_helper.dart';
import '../../providers/ledger_provider.dart';
import '../../utils/excel_exporter.dart';
import '../../widgets/quantity_display.dart';
import '../../utils/quantity_converter.dart';

class LedgerScreen extends ConsumerStatefulWidget {
  const LedgerScreen({super.key});

  @override
  ConsumerState<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends ConsumerState<LedgerScreen> {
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

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('台账'),
          actions: [
            _isExporting
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                : IconButton(
                    icon: const Icon(Icons.file_download),
                    tooltip: '导出Excel',
                    onPressed: _exportExcel,
                  ),
          ],
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Color(0xB3FFFFFF),
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: '库存汇总'),
              Tab(text: '流水明细'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _InventorySummaryTab(),
            _TransactionHistoryTab(),
          ],
        ),
      ),
    );
  }
}

class _InventorySummaryTab extends ConsumerStatefulWidget {
  const _InventorySummaryTab();

  @override
  ConsumerState<_InventorySummaryTab> createState() =>
      _InventorySummaryTabState();
}

class _InventorySummaryTabState
    extends ConsumerState<_InventorySummaryTab> {
  final _searchController = TextEditingController();
  String _searchKeyword = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() => _searchKeyword = _searchController.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(inventorySummaryProvider);

    return Column(
      children: [
        // ── 搜索框 ──
        Container(
          color: AppTheme.cardColor,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: '搜索酒水名称...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              isDense: true,
              suffixIcon: _searchKeyword.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _searchController.clear();
                      },
                    )
                  : null,
            ),
          ),
        ),
        const Divider(height: 1),
        // ── 列表 ──
        Expanded(
          child: summaryAsync.when(
            loading: () => const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            error: (e, _) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 48),
                  const SizedBox(height: 16),
                  Text('加载失败',
                      style: TextStyle(fontSize: 18, color: Colors.red)),
                  const SizedBox(height: 8),
                  Text('$e',
                      style:
                          const TextStyle(fontSize: 14, color: Colors.grey)),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => ref.invalidate(inventorySummaryProvider),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
            data: (items) {
              final filtered = _searchKeyword.isEmpty
                  ? items
                  : items
                      .where((item) =>
                          item.productName.toLowerCase().contains(_searchKeyword))
                      .toList();

              if (filtered.isEmpty) {
                return Center(
                  child: Text(
                    _searchKeyword.isNotEmpty ? '未找到匹配的货品' : '暂无库存数据',
                    style: const TextStyle(color: Colors.grey),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  return _SummaryTile(item: filtered[index]);
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SummaryTile extends ConsumerStatefulWidget {
  final InventorySummaryItem item;

  const _SummaryTile({required this.item});

  @override
  ConsumerState<_SummaryTile> createState() => _SummaryTileState();
}

class _SummaryTileState extends ConsumerState<_SummaryTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            item.productName,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (item.isLowStock) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.red.shade50,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text('低库存',
                                  style: TextStyle(
                                      color: Colors.red.shade700,
                                      fontSize: 11)),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          QuantityDisplay(
                            totalBottles: item.totalBottles,
                            specPerBox: item.specPerBox,
                          ),
                          if (item.isLowStock) ...[
                            const SizedBox(width: 8),
                            Text(
                              '预警线: ${item.lowStockDisplay}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontSize: 11, color: Colors.red),
                            ),
                          ],
                          const SizedBox(width: 16),
                          Text(
                            '最早到期: ${item.earliestExpiry}',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  color: AppTheme.textSecondary,
                ),
              ],
            ),
          ),
        ),
        AnimatedCrossFade(
          firstChild: const SizedBox.shrink(),
          secondChild: _buildBatchDetails(context, item),
          crossFadeState: _expanded
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          duration: const Duration(milliseconds: 200),
        ),
      ],
    );
  }

  Widget _buildBatchDetails(BuildContext context, InventorySummaryItem item) {
    return Container(
      color: AppTheme.backgroundColor,
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: item.batches.map((batch) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Text(
                  batch.batchCode,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const Spacer(),
                Text(
                  QuantityConverter.bottlesToDisplay(
                      batch.quantityBottles, item.specPerBox),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  '到期:${batch.expiryDate}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _TransactionHistoryTab extends ConsumerStatefulWidget {
  const _TransactionHistoryTab();

  @override
  ConsumerState<_TransactionHistoryTab> createState() =>
      _TransactionHistoryTabState();
}

class _TransactionHistoryTabState
    extends ConsumerState<_TransactionHistoryTab> {
  final List<Map<String, dynamic>> _items = [];
  int _currentPage = 0;
  bool _isLoading = false;
  bool _hasMore = true;
  static const int _pageSize = 10;

  String _typeFilter = 'all';
  DateTime? _dateStart;
  DateTime? _dateEnd;
  final _searchController = TextEditingController();
  String _searchKeyword = '';

  @override
  void initState() {
    super.initState();
    _loadPage();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _loadPage() async {
    if (_isLoading || !_hasMore) return;
    setState(() => _isLoading = true);

    try {
      final db = await DatabaseHelper.instance.database;

      final conditions = <String>[];
      final params = <Object?>[];

      if (_typeFilter != 'all') {
        conditions.add('t.type = ?');
        params.add(_typeFilter);
      }
      if (_dateStart != null) {
        conditions.add('t.created_at >= ?');
        params.add('${_formatDate(_dateStart!)} 00:00:00');
      }
      if (_dateEnd != null) {
        conditions.add('t.created_at <= ?');
        params.add('${_formatDate(_dateEnd!)} 23:59:59');
      }
      if (_searchKeyword.isNotEmpty) {
        conditions.add('p.name LIKE ?');
        params.add('%$_searchKeyword%');
      }

      final whereClause =
          conditions.isNotEmpty ? 'WHERE ${conditions.join(' AND ')}' : '';

      final results = await db.rawQuery('''
        SELECT t.id, t.type, t.quantity_bottles, t.unit, t.note, t.created_at,
               COALESCE(p.name, '未知产品') as product_name,
               COALESCE(p.spec_per_box, 12) as spec_per_box,
               COALESCE(b.batch_code, '已删除') as batch_code
        FROM inventory_transactions t
        LEFT JOIN products p ON t.product_id = p.id
        LEFT JOIN batches b ON t.batch_id = b.id
        $whereClause
        ORDER BY t.created_at DESC
        LIMIT $_pageSize OFFSET ${_currentPage * _pageSize}
      ''', params);

      if (!mounted) return;
      setState(() {
        _items.addAll(results);
        _currentPage++;
        if (results.length < _pageSize) _hasMore = false;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('流水明细加载错误: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _resetAndReload() {
    setState(() {
      _items.clear();
      _currentPage = 0;
      _hasMore = true;
    });
    _loadPage();
  }

  void _onSearchChanged() {
    setState(() => _searchKeyword = _searchController.text.trim().toLowerCase());
    _resetAndReload();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: AppTheme.cardColor,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            children: [
              // ── 搜索框 ──
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: '搜索酒水名称...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  isDense: true,
                  suffixIcon: _searchKeyword.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged();
                          },
                        )
                      : null,
                ),
                onChanged: (_) => _onSearchChanged(),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildTypeChip('全部', 'all'),
                    const SizedBox(width: 8),
                    _buildTypeChip('入库', 'in'),
                    const SizedBox(width: 8),
                    _buildTypeChip('出库', 'out'),
                    const SizedBox(width: 8),
                    _buildTypeChip('报损', 'damage'),
                    const SizedBox(width: 8),
                    _buildTypeChip('调拨', 'transfer'),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildDateButton(
                      label: '开始日期',
                      value: _dateStart,
                      onPicked: (d) {
                        _dateStart = d;
                        _resetAndReload();
                      },
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text('~'),
                  ),
                  Expanded(
                    child: _buildDateButton(
                      label: '结束日期',
                      value: _dateEnd,
                      onPicked: (d) {
                        _dateEnd = d;
                        _resetAndReload();
                      },
                    ),
                  ),
                  if (_dateStart != null || _dateEnd != null)
                    IconButton(
                      icon: const Icon(Icons.clear, size: 20),
                      onPressed: () {
                        setState(() {
                          _dateStart = null;
                          _dateEnd = null;
                        });
                        _resetAndReload();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _items.isEmpty && _isLoading
              ? const Center(
                  child: CircularProgressIndicator(strokeWidth: 2))
              : _items.isEmpty
                  ? const Center(child: Text('暂无流水记录'))
                  : ListView.builder(
                      itemCount: _items.length + (_hasMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _items.length) {
                          return Padding(
                            padding: const EdgeInsets.all(16),
                            child: Center(
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : ElevatedButton(
                                      onPressed: _loadPage,
                                      child: const Text('加载更多'),
                                    ),
                            ),
                          );
                        }
                        return _buildTransactionItem(_items[index]);
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildTypeChip(String label, String value) {
    final selected = _typeFilter == value;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) {
        setState(() => _typeFilter = value);
        _resetAndReload();
      },
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildDateButton({
    required String label,
    required DateTime? value,
    required Function(DateTime) onPicked,
  }) {
    return InkWell(
      onTap: () async {
        final date = await showDatePicker(
          context: context,
          initialDate: value ?? DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime.now(),
        );
        if (date != null) onPicked(date);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFBDC3C7)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          value != null
              ? _formatDate(value)
              : label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: value != null
                ? AppTheme.textPrimary
                : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildTransactionItem(Map<String, dynamic> item) {
    final type = (item['type'] as String?) ?? '';
    final (Color tagColor, IconData icon) = switch (type) {
      'in' => (const Color(0xFF27AE60), Icons.add_circle_outline),
      'out' => (const Color(0xFF2980B9), Icons.remove_circle_outline),
      'damage' => (const Color(0xFFE74C3C), Icons.warning_amber_outlined),
      'transfer' => (const Color(0xFF8E44AD), Icons.swap_horiz),
      _ => (Colors.grey, Icons.circle),
    };

    final createdAt = (item['created_at'] as String?) ?? '';
    final timeStr =
        createdAt.length >= 16 ? createdAt.substring(5, 16) : createdAt;

    final quantity = (item['quantity_bottles'] as int?) ?? 0;
    final specPerBox = (item['spec_per_box'] as int?) ?? 12;
    final unit = (item['unit'] as String?) ?? 'box';
    final isPositive = type == 'in';
    final sign = isPositive ? '+' : '-';

    final productName = (item['product_name'] as String?) ?? '未知产品';
    final batchCode = (item['batch_code'] as String?) ?? '-';

    final typeLabel = switch (type) {
      'in' => '入库',
      'out' => '出库',
      'damage' => '报损',
      'transfer' => '调拨',
      _ => type,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: tagColor),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    timeStr,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: tagColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      typeLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: tagColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '$productName  批次#$batchCode',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ),
          const Spacer(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$sign${QuantityConverter.formatWithUnit(quantity, specPerBox, unit)}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isPositive
                      ? const Color(0xFF27AE60)
                      : const Color(0xFFE74C3C),
                ),
              ),
              if (item['note'] != null &&
                  (item['note'] as String).isNotEmpty)
                Text(
                  item['note'] as String,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
