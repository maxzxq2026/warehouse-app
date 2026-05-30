import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/stock_out_item.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/ledger_provider.dart';
import '../../providers/risk_dashboard_provider.dart';
import 'widgets/add_stock_out_item_sheet.dart';

class StockOutScreen extends ConsumerStatefulWidget {
  const StockOutScreen({super.key});

  @override
  ConsumerState<StockOutScreen> createState() => _StockOutScreenState();
}

class _StockOutScreenState extends ConsumerState<StockOutScreen> {
  final List<StockOutItem> _cart = [];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('货品出库'),
        actions: [
          if (_cart.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep),
              tooltip: '清空清单',
              onPressed: () => setState(() => _cart.clear()),
            ),
        ],
      ),
      body: Column(
        children: [
          // ── 出库清单列表 ──
          Expanded(
            child: _cart.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.shopping_cart_outlined,
                            size: 64, color: Colors.grey),
                        SizedBox(height: 16),
                        Text('出库清单为空',
                            style:
                                TextStyle(color: Colors.grey, fontSize: 16)),
                        SizedBox(height: 8),
                        Text('点击下方「添加酒水」',
                            style:
                                TextStyle(color: Colors.grey, fontSize: 14)),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: _cart.length,
                    itemBuilder: (context, index) {
                      final item = _cart[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Colors.blue.shade50,
                            child: Text('${index + 1}',
                                style:
                                    const TextStyle(color: Colors.blue)),
                          ),
                          title: Text(item.productName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            '库存: ${item.stockDisplay}  |  出库: ${item.outDisplay}',
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.remove_circle_outline,
                                color: Colors.red),
                            onPressed: () {
                              setState(() => _cart.removeAt(index));
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),

          // ── 底部操作区 ──
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                    color: Colors.black12,
                    blurRadius: 4,
                    offset: const Offset(0, -2))
              ],
            ),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_cart.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Text('共 ${_cart.length} 种酒水',
                              style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold)),
                          const Spacer(),
                          Text(
                            '合计 ${_cart.fold<int>(0, (sum, item) => sum + item.outBottles)} 瓶',
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.red),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text('添加酒水'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: _showAddItemDialog,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.check),
                          label: const Text('确认出库'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            backgroundColor: Colors.red.shade600,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: _cart.isEmpty ? null : _submitAll,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAddItemDialog() async {
    final result = await showModalBottomSheet<StockOutItem>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const AddStockOutItemSheet(),
    );

    if (result != null) {
      final existingIndex =
          _cart.indexWhere((item) => item.productId == result.productId);
      setState(() {
        if (existingIndex >= 0) {
          final old = _cart[existingIndex];
          final newTotal = old.outBottles + result.outBottles;
          if (newTotal > old.totalStockBottles) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content:
                    Text('${old.productName} 出库数量超过库存'),
                backgroundColor: Colors.red,
              ),
            );
            return;
          }
          _cart[existingIndex] = StockOutItem(
            productId: old.productId,
            productName: old.productName,
            specPerBox: old.specPerBox,
            totalStockBottles: old.totalStockBottles,
            outBottles: newTotal,
          );
        } else {
          _cart.add(result);
        }
      });
    }
  }

  Future<void> _submitAll() async {
    final totalBottles =
        _cart.fold<int>(0, (sum, item) => sum + item.outBottles);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认出库'),
        content: Text(
            '确定要出库 ${_cart.length} 种酒水吗？\n合计 $totalBottles 瓶'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style:
                ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('确认出库',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final service = ref.read(inventoryProvider);

      for (final item in _cart) {
        await service.stockOutFIFO(
          productId: item.productId,
          totalBottles: item.outBottles,
          unit: item.unit,
          note: '批量出库',
        );
      }

      ref.invalidate(riskDashboardProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(inventorySummaryProvider);

      if (mounted) {
        HapticFeedback.heavyImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('出库成功！共 ${_cart.length} 种酒水'),
            backgroundColor: Colors.green,
          ),
        );
        if (mounted) Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('出库失败: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
