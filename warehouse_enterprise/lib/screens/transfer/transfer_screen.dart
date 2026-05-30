import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../models/product.dart';
import '../../providers/product_provider.dart';
import '../../providers/store_provider.dart';
import '../../providers/transfer_provider.dart';
import '../../widgets/unit_input.dart';
import '../../widgets/collapsible_section.dart';

class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final _formKey = GlobalKey<FormState>();
  final _noteController = TextEditingController();

  Product? _selectedProduct;
  int _totalBottles = 0;
  String _unit = 'box';
  bool _submitting = false;

  int? _fromStoreId;
  int? _toStoreId;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedProduct == null) {
      _showSnack('请选择货品');
      return;
    }
    if (_totalBottles <= 0) {
      _showSnack('请输入调拨数量');
      return;
    }
    if (_fromStoreId == null) {
      _showSnack('请选择调出门店');
      return;
    }
    if (_toStoreId == null) {
      _showSnack('请选择调入门店');
      return;
    }
    if (_fromStoreId == _toStoreId) {
      _showSnack('调出和调入门店不能相同');
      return;
    }

    setState(() => _submitting = true);

    try {
      // 查找门店名称
      final stores = await ref.read(storeListProvider.future);
      final fromName = stores.where((s) => s.id == _fromStoreId).firstOrNull?.name ?? '';
      final toName = stores.where((s) => s.id == _toStoreId).firstOrNull?.name ?? '';

      await ref.read(transferProvider).transfer(
            productId: _selectedProduct!.id!,
            fromStoreId: _fromStoreId!,
            toStoreId: _toStoreId!,
            fromStoreName: fromName,
            toStoreName: toName,
            quantityBottles: _totalBottles,
            unit: _unit,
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
    final storesAsync = ref.watch(storeListProvider);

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
                    // ── 货品选择 ──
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
                            _totalBottles = 0;
                          });
                        },
                        validator: (v) => v == null ? '请选择货品' : null,
                      ),
                    ),

                    // ── 调拨数量 ──
                    if (_selectedProduct != null) ...[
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

                    // ── 调出门店 ──
                    const SizedBox(height: 16),
                    storesAsync.when(
                      loading: () => const SizedBox(
                        height: 48,
                        child: Center(
                            child: CircularProgressIndicator(strokeWidth: 2)),
                      ),
                      error: (e, _) => Text('加载门店失败: $e'),
                      data: (stores) {
                        final fromItems = stores
                            .where((s) => s.id != _toStoreId)
                            .map((s) => DropdownMenuItem(
                                value: s.id, child: Text(s.name)))
                            .toList();
                        return DropdownButtonFormField<int>(
                          isExpanded: true,
                          decoration: const InputDecoration(
                              labelText: '调出门店'),
                          initialValue: _fromStoreId,
                          hint: const Text('请选择调出门店'),
                          items: fromItems,
                          onChanged: (v) =>
                              setState(() => _fromStoreId = v),
                          validator: (v) =>
                              v == null ? '请选择调出门店' : null,
                        );
                      },
                    ),

                    // ── 调入门店 ──
                    const SizedBox(height: 16),
                    storesAsync.when(
                      loading: () => const SizedBox.shrink(),
                      error: (_, _) => const SizedBox.shrink(),
                      data: (stores) {
                        final toItems = stores
                            .where((s) => s.id != _fromStoreId)
                            .map((s) => DropdownMenuItem(
                                value: s.id, child: Text(s.name)))
                            .toList();
                        return DropdownButtonFormField<int>(
                          isExpanded: true,
                          decoration: const InputDecoration(
                              labelText: '调入门店'),
                          initialValue: _toStoreId,
                          hint: const Text('请选择调入门店'),
                          items: toItems,
                          onChanged: (v) =>
                              setState(() => _toStoreId = v),
                          validator: (v) =>
                              v == null ? '请选择调入门店' : null,
                        );
                      },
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
