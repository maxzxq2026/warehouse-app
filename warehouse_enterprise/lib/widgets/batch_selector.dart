import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';
import '../models/batch.dart';
import '../utils/date_calculator.dart';
import '../config/constants.dart';

final _batchesProvider = FutureProvider.family<List<Batch>, int>((ref, productId) async {
  final data = await DatabaseHelper.instance.query(
    'batches',
    where: 'product_id = ? AND quantity_bottles > 0',
    whereArgs: [productId],
    orderBy: 'expiry_date ASC',
  );
  return data.map((m) => Batch.fromMap(m)).toList();
});

class BatchSelector extends ConsumerWidget {
  final int productId;
  final Function(Batch) onSelected;
  final bool showQuantity;

  const BatchSelector({
    super.key,
    required this.productId,
    required this.onSelected,
    this.showQuantity = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batchesAsync = ref.watch(_batchesProvider(productId));

    return batchesAsync.when(
      loading: () => const SizedBox(
        height: 48,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (_, _) => Text('加载批次失败', style: TextStyle(color: Theme.of(context).colorScheme.error)),
      data: (batches) {
        if (batches.isEmpty) {
          return const Text('暂无可用批次');
        }

        return DropdownButtonFormField<int>(
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: '选择批次',
            isDense: true,
          ),
          items: batches.map((batch) {
            final expiryDate = DateCalculator.parseDate(batch.expiryDate);
            final status = DateCalculator.getExpiryStatus(expiryDate, AppConstants.defaultNearExpiryDays);

            Color textColor;
            if (status == 'expired') {
              textColor = Colors.red;
            } else if (status == 'near_expiry') {
              textColor = Colors.orange;
            } else {
              textColor = Theme.of(context).colorScheme.onSurface;
            }

            String label = batch.batchCode;
            if (showQuantity) {
              label += ' | 剩余${batch.quantityBottles}瓶';
            }
            label += ' | 到期:${batch.expiryDate}';

            return DropdownMenuItem(
              value: batch.id,
              child: Text(
                label,
                style: TextStyle(color: textColor),
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (value) {
            if (value == null) return;
            final selected = batches.firstWhere((b) => b.id == value);
            onSelected(selected);
          },
        );
      },
    );
  }
}
