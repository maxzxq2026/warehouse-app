import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class RiskDetailSheet extends StatelessWidget {
  final String title;
  final Color color;
  final List<Map<String, dynamic>> items;
  final String type; // 'expiry' 或 'stock'

  const RiskDetailSheet({
    super.key,
    required this.title,
    required this.color,
    required this.items,
    required this.type,
  });

  static void show(BuildContext context, {
    required String title,
    required Color color,
    required List<Map<String, dynamic>> items,
    required String type,
  }) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => RiskDetailSheet(
        title: title,
        color: color,
        items: items,
        type: type,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 24,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                  const Spacer(),
                  Text('${items.length} 项',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey[600],
                      )),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        '暂无数据',
                        style: TextStyle(color: Colors.grey, fontSize: 16),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        if (type == 'expiry') {
                          return _buildExpiryItem(item);
                        } else {
                          return _buildStockItem(item);
                        }
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildExpiryItem(Map<String, dynamic> item) {
    final productName = item['product_name'] ?? '未知';
    final batchCode = item['batch_code'] ?? '';
    final expiryDate = item['expiry_date'] ?? '';
    final qty = item['quantity_bottles'] ?? 0;
    final specPerBox = item['spec_per_box'] ?? 1;

    String daysText = '';
    Color daysColor = Colors.grey;
    try {
      final expiry =
          DateTime.parse(expiryDate.toString().substring(0, 10));
      final diff = expiry.difference(DateTime.now()).inDays;
      if (diff < 0) {
        daysText = '已过期${-diff}天';
        daysColor = Colors.red;
      } else if (diff == 0) {
        daysText = '今天到期';
        daysColor = Colors.red;
      } else {
        daysText = '还剩$diff天';
        daysColor = Colors.orange;
      }
    } catch (_) {
      daysText = expiryDate.toString();
    }

    final boxes = qty ~/ specPerBox;
    final bottles = qty % specPerBox;
    final qtyText = bottles > 0 ? '$boxes箱$bottles瓶' : '$boxes箱';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: daysColor.withValues(alpha: 0.1),
          child: Icon(Icons.warning_amber_rounded, color: daysColor),
        ),
        title: Text(productName,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('批次: $batchCode  |  库存: $qtyText'),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              daysText,
              style: TextStyle(
                color: daysColor,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              expiryDate.toString().substring(0, 10),
              style: TextStyle(color: Colors.grey[500], fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStockItem(Map<String, dynamic> item) {
    final productName = item['product_name'] ?? '未知';
    final totalBottles = item['total_bottles'] ?? 0;
    final specPerBox = item['spec_per_box'] ?? 1;
    final threshold = item['low_stock_threshold'] as int? ?? 0;

    final boxes = totalBottles ~/ specPerBox;
    final bottles = totalBottles % specPerBox;
    final qtyText = bottles > 0 ? '$boxes箱$bottles瓶' : '$boxes箱';

    final thresholdBoxes = threshold ~/ specPerBox;
    final thresholdBottles = threshold % specPerBox;
    final thresholdText = thresholdBottles > 0 ? '$thresholdBoxes箱$thresholdBottles瓶' : '$thresholdBoxes箱';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.blue.withValues(alpha: 0.1),
          child: const Icon(Icons.inventory_2_outlined, color: Colors.blue),
        ),
        title: Text(productName,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('预警线: $thresholdText  |  当前: $qtyText'),
        trailing: Text(
          qtyText,
          style: const TextStyle(
            color: Colors.red,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
    );
  }
}
