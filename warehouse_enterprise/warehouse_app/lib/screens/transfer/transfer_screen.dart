import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../config/constants.dart';
import '../../models/product.dart';
import '../../models/batch.dart';
import '../../providers/product_provider.dart';
import '../../providers/transfer_provider.dart';
import '../../widgets/unit_input.dart';
import '../../widgets/collapsible_section.dart';
import '../../utils/date_calculator.dart';
import '../../utils/quantity_converter.dart';

class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fromController = TextEditingController();
  final _toController = TextEditingController();
  final _noteController = TextEditingController();

  Product? _selectedProduct;
  Batch? _selectedBatch;
  int _totalBottles = 0;
  String _unit = 'box';
  bool _submitting = false;

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedProduct == null) {
      _showSnack('请选择货品');
      return;
    }
    if (_selectedBatch == null) {
      _showSnack('请选择批次');
      return;
    }
    if (_totalBottles <= 0) {
      _showSnack('请输入调拨数量');
      return;
    }

    setState(() => _submitting = true);

    try {
      await ref.read(transferProvider).transfer(
            productId: _selectedProduct!.id!,
            batchId: _selectedBatch!.id!,
            quantityBottles: _totalBottles,
            unit: _unit,
            fromLocation: _fromController.text.trim(),
            toLocation: _toController.text.trim(),
            note: _noteController.text.trim().isEmpty
                ? null
                : _noteController.text.trim(),
          );

      ref.invalidate(productsWithStockProvider);
      ref.invalidate(recentTransfersProvider);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('调拨成功'),
          backgroundColor: AppTheme.successColor,
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      _showSnack('调拨失败: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsWithStockProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('调拨')),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    productsAsync.when(
                      loading: () => const Center(
                          child: CircularProgressIndicator(strokeWidth: 2)),
                      error: (e, _) => Text('加载失败: $e'),
                      data: (products) => DropdownButtonFormField<int>(
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: '货品名称'),
                        initialValue: _selectedProduct?.id,
                        items: products
                            .map((p) => DropdownMenuItem(
                                value: p.id, child: Text(p.name)))
                            .toList(),
                        onChanged: (v) {
                          setState(() {
                            _selectedProduct =
                                products.firstWhere((p) => p.id == v);
                            _selectedBatch = null;
                            _totalBottles = 0;
                          });
                        },
                        validator: (v) => v == null ? '请选择货品' : null,
                      ),
                    ),
                    if (_selectedProduct != null) ...[
                      const SizedBox(height: 16),
                      _BatchSelectorInline(
                        productId: _selectedProduct!.id!,
                        specPerBox: _selectedProduct!.specPerBox,
                        onSelected: (b) => setState(() {
                          _selectedBatch = b;
                          _totalBottles = 0;
                        }),
                      ),
                    ],
                    if (_selectedBatch != null) ...[
                      const SizedBox(height: 16),
                      UnitInput(
                        specPerBox: _selectedProduct!.specPerBox,
                        labelText: '调拨数量',
                        onChanged: (total, unit) {
                          _totalBottles = total;
                          _unit = unit;
                        },
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _fromController,
                      decoration:
                          const InputDecoration(labelText: '调出位置 *'),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? '请输入调出位置' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _toController,
                      decoration:
                          const InputDecoration(labelText: '调入位置 *'),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? '请输入调入位置' : null,
                    ),
                    const SizedBox(height: 16),
                    CollapsibleSection(
                      title: '备注',
                      children: [
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _noteController,
                          decoration: const InputDecoration(labelText: '备注'),
                          maxLines: 3,
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('确认调拨'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BatchSelectorInline extends ConsumerWidget {
  final int productId;
  final int specPerBox;
  final Function(Batch) onSelected;

  const _BatchSelectorInline({
    required this.productId,
    required this.specPerBox,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batchesAsync = ref.watch(batchesByProductProvider(productId));

    return batchesAsync.when(
      loading: () => const SizedBox(
        height: 48,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (_, _) => Text(
        '加载批次失败',
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
      data: (batches) {
        if (batches.isEmpty) return const Text('暂无可用批次');

        return DropdownButtonFormField<int>(
          isExpanded: true,
          decoration: const InputDecoration(labelText: '选择批次'),
          items: batches.map((b) {
            final status = DateCalculator.getExpiryStatus(
              DateCalculator.parseDate(b.expiryDate),
              AppConstants.defaultNearExpiryDays,
            );
            Color textColor;
            if (status == 'expired') {
              textColor = Colors.red;
            } else if (status == 'near_expiry') {
              textColor = Colors.orange;
            } else {
              textColor = Theme.of(context).colorScheme.onSurface;
            }

            return DropdownMenuItem(
              value: b.id,
              child: Text(
                '${b.batchCode} | 剩余${QuantityConverter.bottlesToDisplay(b.quantityBottles, specPerBox)} | 到期:${b.expiryDate}',
                style: TextStyle(color: textColor),
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (v) {
            if (v == null) return;
            final s = batches.firstWhere((b) => b.id == v);
            onSelected(Batch(
              id: s.id,
              productId: s.productId,
              batchCode: s.batchCode,
              productionDate: s.productionDate,
              shelfLifeDays: s.shelfLifeDays,
              expiryDate: s.expiryDate,
              quantityBottles: s.quantityBottles,
              createdAt: '',
              updatedAt: '',
            ));
          },
          validator: (v) => v == null ? '请选择批次' : null,
        );
      },
    );
  }
}
