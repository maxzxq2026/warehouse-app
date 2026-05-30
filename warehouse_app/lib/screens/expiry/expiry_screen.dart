import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../database/database_helper.dart';
import '../../utils/date_formatter.dart';
import '../../widgets/expiry_badge.dart';
import '../../widgets/quantity_display.dart';

class ExpiryScreen extends ConsumerStatefulWidget {
  const ExpiryScreen({super.key});

  @override
  ConsumerState<ExpiryScreen> createState() => _ExpiryScreenState();
}

class _ExpiryScreenState extends ConsumerState<ExpiryScreen> {
  final _searchController = TextEditingController();
  Timer? _debounceTimer;
  String _searchKeyword = '';
  String _statusFilter = 'all';

  final List<Map<String, dynamic>> _items = [];
  int _currentPage = 0;
  bool _isLoading = false;
  bool _hasMore = true;
  static const int _pageSize = 10;

  @override
  void initState() {
    super.initState();
    _loadPage();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadPage() async {
    if (_isLoading || !_hasMore) return;
    setState(() => _isLoading = true);

    try {
      final db = await DatabaseHelper.instance.database;
      final todayStr = DateFormatter.today();

      final settingsResult =
          await db.query('settings', where: "key = 'near_expiry_days'");
      final nearDays = settingsResult.isNotEmpty
          ? int.tryParse(settingsResult.first['value'] as String) ?? 30
          : 30;
      final nearDate = DateTime.now().add(Duration(days: nearDays));
      final nearDateStr = DateFormatter.toDB(nearDate);

      // 构建 WHERE 条件
      String where = 'b.quantity_bottles > 0';
      final whereArgs = <dynamic>[];

      if (_searchKeyword.isNotEmpty) {
        where += ' AND p.name LIKE ?';
        whereArgs.add('%$_searchKeyword%');
      }

      if (_statusFilter == 'expired') {
        where += ' AND b.expiry_date < ?';
        whereArgs.add(todayStr);
      } else if (_statusFilter == 'near_expiry') {
        where += ' AND b.expiry_date >= ? AND b.expiry_date <= ?';
        whereArgs.addAll([todayStr, nearDateStr]);
      } else if (_statusFilter == 'normal') {
        where += ' AND b.expiry_date > ?';
        whereArgs.add(nearDateStr);
      }

      final results = await db.rawQuery('''
        SELECT
          b.batch_code,
          b.production_date,
          b.expiry_date,
          b.quantity_bottles,
          b.shelf_life_days,
          p.name as product_name,
          p.spec_per_box
        FROM batches b
        INNER JOIN products p ON b.product_id = p.id
        WHERE $where
        ORDER BY
          CASE
            WHEN b.expiry_date < '$todayStr' THEN 0
            WHEN b.expiry_date <= '$nearDateStr' THEN 1
            ELSE 2
          END,
          b.expiry_date ASC
        LIMIT $_pageSize OFFSET ${_currentPage * _pageSize}
      ''', whereArgs);

      // Dart 端计算剩余天数与状态（兼容所有日期格式）
      final processed = results.map((row) {
        final status = DateFormatter.getExpiryStatus(row['expiry_date'], nearDays);
        final daysLeft = DateFormatter.daysUntilExpiry(row['expiry_date']);
        return {
          ...row,
          'status': status,
          'days_left': daysLeft ?? 999,
        };
      }).toList();

      // 按状态排序：过期 → 临期 → 正常
      processed.sort((a, b) {
        const order = ['expired', 'near_expiry', 'normal'];
        final ai = order.indexOf(a['status'] as String);
        final bi = order.indexOf(b['status'] as String);
        return ai.compareTo(bi);
      });

      debugPrint('效期查询: 查到 ${results.length} 条');
      for (final r in processed) {
        debugPrint(
            '  ${r['product_name']} 批次:${r['batch_code']} 到期:${r['expiry_date']} 状态:${r['status']} 剩余:${r['days_left']}天');
      }

      if (!mounted) return;
      setState(() {
        _items.addAll(processed);
        _currentPage++;
        if (results.length < _pageSize) _hasMore = false;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('效期查询加载错误: $e');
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('效期查询')),
      body: Column(
        children: [
          Container(
            color: AppTheme.cardColor,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: '搜索酒水名称...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              _debounceTimer?.cancel();
                              setState(() => _searchKeyword = '');
                              _resetAndReload();
                            },
                          )
                        : null,
                  ),
                  onChanged: (value) {
                    _debounceTimer?.cancel();
                    _debounceTimer = Timer(
                      const Duration(milliseconds: 300),
                      () {
                        if (!mounted) return;
                        _searchKeyword = value.trim();
                        _resetAndReload();
                      },
                    );
                  },
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('全部', 'all'),
                      const SizedBox(width: 8),
                      _buildFilterChip('已过期', 'expired'),
                      const SizedBox(width: 8),
                      _buildFilterChip('临期', 'near_expiry'),
                      const SizedBox(width: 8),
                      _buildFilterChip('正常', 'normal'),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _items.isEmpty && _isLoading
                ? const Center(
                    child: CircularProgressIndicator(strokeWidth: 2))
                : _items.isEmpty
                    ? const Center(child: Text('暂无数据'))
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
                          return _buildItemCard(_items[index]);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final selected = _statusFilter == value;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) {
        setState(() => _statusFilter = value);
        _resetAndReload();
      },
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildItemCard(Map<String, dynamic> item) {
    final status = item['status'] as String;
    final daysLeft = item['days_left'] as int;

    Color bgColor;
    if (status == 'expired') {
      bgColor = const Color(0xFFFFF0F0);
    } else if (status == 'near_expiry') {
      bgColor = const Color(0xFFFFF8E1);
    } else {
      bgColor = Colors.transparent;
    }

    return Container(
      color: bgColor,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['product_name'] as String,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  '批次: ${item['batch_code']}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  '生产:${item['production_date']}  到期:${item['expiry_date']}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 4),
                QuantityDisplay(
                  totalBottles: item['quantity_bottles'] as int? ?? 0,
                  specPerBox: item['spec_per_box'] as int? ?? 1,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: ExpiryBadge(
              status: status,
              daysLeft: daysLeft,
            ),
          ),
        ],
      ),
    );
  }
}
