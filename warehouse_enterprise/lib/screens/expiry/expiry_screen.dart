import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../providers/expiry_provider.dart';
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

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final billsAsync = ref.watch(expiryAllProvider);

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
                    suffixIcon: _searchKeyword.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchKeyword = '');
                            },
                          )
                        : null,
                  ),
                  onChanged: (value) {
                    _debounceTimer?.cancel();
                    _debounceTimer = Timer(
                      const Duration(milliseconds: 200),
                      () {
                        if (!mounted) return;
                        setState(() => _searchKeyword = value.trim());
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
            child: billsAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              error: (e, _) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, color: Colors.red, size: 48),
                    const SizedBox(height: 16),
                    const Text('加载失败', style: TextStyle(fontSize: 18, color: Colors.red)),
                    const SizedBox(height: 8),
                    Text('$e', style: const TextStyle(fontSize: 14, color: Colors.grey)),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => ref.invalidate(expiryAllProvider),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
              data: (allItems) {
                // 本地筛选：状态 + 关键词
                final items = allItems.where((bill) {
                  if (_statusFilter != 'all' && bill.status != _statusFilter) {
                    return false;
                  }
                  if (_searchKeyword.isNotEmpty &&
                      !bill.productName.toLowerCase().contains(
                          _searchKeyword.toLowerCase())) {
                    return false;
                  }
                  return true;
                }).toList();

                if (items.isEmpty) {
                  return const Center(child: Text('暂无数据'));
                }
                return ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) =>
                      _buildItemCard(context, items[index]),
                );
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
      onSelected: (_) => setState(() => _statusFilter = value),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildItemCard(BuildContext context, ExpiryBill bill) {
    Color bgColor;
    if (bill.status == 'expired') {
      bgColor = const Color(0xFFFFF0F0);
    } else if (bill.status == 'near_expiry') {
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
                  bill.productName,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    QuantityDisplay(
                      totalBottles: bill.quantityBottles,
                      specPerBox: bill.specPerBox,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '最早到期: ${bill.expiryDate}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontSize: 12,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '门店: ${bill.storeName}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: ExpiryBadge(
              status: bill.status,
              daysLeft: bill.daysLeft,
            ),
          ),
        ],
      ),
    );
  }
}
