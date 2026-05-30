import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../config/constants.dart';
import '../../database/database_helper.dart';
import '../../models/batch.dart';
import '../../models/product.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/product_provider.dart';
import '../../utils/quantity_converter.dart';
import '../../utils/date_calculator.dart';

const _damageReasons = ['破损', '过期', '变质', '其他'];

class DamageScreen extends ConsumerStatefulWidget {
  const DamageScreen({super.key});

  @override
  ConsumerState<DamageScreen> createState() => _DamageScreenState();
}

class _DamageScreenState extends ConsumerState<DamageScreen> {
  // 搜索
  final _searchController = TextEditingController();
  String _searchKeyword = '';
  Timer? _debounce;
  List<Map<String, dynamic>> _allProducts = [];
  List<Map<String, dynamic>> _filteredProducts = [];

  // 选中产品
  int? _selectedProductId;
  String? _selectedProductName;
  int _specPerBox = 12;
  int _totalStock = 0;
  Product? _selectedProduct;
  Batch? _selectedBatch;

  // 报损数量
  String _unit = 'box';
  int _totalBottles = 0;

  // 报损原因
  String _selectedReason = _damageReasons.first;
  final _customReasonController = TextEditingController();
  bool _showCustomReason = false;

  final _noteController = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    _customReasonController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    final db = await DatabaseHelper.instance.database;
    final results = await db.rawQuery('''
      SELECT DISTINCT p.id, p.name, p.spec_per_box
      FROM products p
      INNER JOIN batches b ON p.id = b.product_id
      WHERE b.quantity_bottles > 0
      ORDER BY p.name ASC
    ''');
    setState(() {
      _allProducts = results;
      _filteredProducts = results;
    });
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final keyword = value.trim().toLowerCase();
      setState(() {
        _searchKeyword = keyword;
        _filteredProducts = keyword.isEmpty
            ? _allProducts
            : _allProducts.where((p) =>
                (p['name'] as String).toLowerCase().contains(keyword)).toList();
      });
    });
  }

  Future<void> _onProductSelected(Map<String, dynamic> product) async {
    final productId = product['id'] as int;
    final db = await DatabaseHelper.instance.database;
    final result = await db.rawQuery(
      'SELECT COALESCE(SUM(quantity_bottles), 0) as total FROM batches WHERE product_id = ? AND quantity_bottles > 0',
      [productId],
    );

    final specPerBox = (product['spec_per_box'] as int?) ?? 12;
    final totalStock = (result.first['total'] as int?) ?? 0;

    setState(() {
      _selectedProductId = productId;
      _selectedProductName = product['name'] as String;
      _specPerBox = specPerBox;
      _totalStock = totalStock;
      _selectedProduct = Product(
        id: productId,
        name: _selectedProductName!,
        specPerBox: specPerBox,
        createdAt: '',
        updatedAt: '',
      );
      _selectedBatch = null;
      _totalBottles = 0;
      _searchController.text = _selectedProductName!;
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedProductId = null;
      _selectedProductName = null;
      _specPerBox = 12;
      _totalStock = 0;
      _selectedProduct = null;
      _selectedBatch = null;
      _totalBottles = 0;
      _searchController.clear();
      _searchKeyword = '';
      _filteredProducts = _allProducts;
    });
  }

  Future<void> _submit() async {
    if (_selectedProduct == null) {
      _showSnack('请选择货品');
      return;
    }
    if (_selectedBatch == null) {
      _showSnack('请选择批次');
      return;
    }
    if (_totalBottles <= 0) {
      _showSnack('请输入报损数量');
      return;
    }
    if (_totalBottles > _selectedBatch!.quantityBottles) {
      _showSnack('报损数量不能超过库存剩余 ${QuantityConverter.bottlesToDisplay(_selectedBatch!.quantityBottles, _specPerBox)}');
      return;
    }

    final reason = _showCustomReason
        ? _customReasonController.text.trim()
        : _selectedReason;
    if (reason.isEmpty) {
      _showSnack('请输入报损原因');
      return;
    }

    setState(() => _submitting = true);

    try {
      await ref.read(inventoryProvider).damage(
            productId: _selectedProduct!.id!,
            batchId: _selectedBatch!.id!,
            quantityBottles: _totalBottles,
            unit: _unit,
            reason: reason,
            note: _noteController.text.trim().isEmpty
                ? null
                : _noteController.text.trim(),
          );

      if (!mounted) return;
      HapticFeedback.lightImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('报损成功'),
          backgroundColor: AppTheme.successColor,
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      _showSnack('报损失败: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('库存报损')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── 搜索框 ──
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: '搜索酒水名称...',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: _selectedProductId != null
                    ? IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: _clearSelection,
                      )
                    : null,
              ),
              onChanged: _onSearchChanged,
            ),
            const SizedBox(height: 8),

            // ── 搜索结果 ──
            if (_selectedProductId == null && _filteredProducts.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 200),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _filteredProducts.length,
                  itemBuilder: (ctx, index) {
                    final p = _filteredProducts[index];
                    return ListTile(
                      dense: true,
                      title: Text(p['name'] as String),
                      subtitle: Text('每箱${p['spec_per_box']}瓶'),
                      onTap: () => _onProductSelected(p),
                    );
                  },
                ),
              ),

            if (_selectedProductId == null && _searchKeyword.isNotEmpty && _filteredProducts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: Text('没有匹配的酒水', style: TextStyle(color: Colors.grey))),
              ),

            // ── 选中产品后 ──
            if (_selectedProductId != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.inventory_2, color: Colors.red),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '报损货品: $_selectedProductName',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Text(
                      '库存: ${QuantityConverter.bottlesToDisplay(_totalStock, _specPerBox)}',
                      style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _BatchSelectorInline(
                productId: _selectedProductId!,
                specPerBox: _specPerBox,
                onSelected: (batch) {
                  setState(() {
                    _selectedBatch = batch;
                    _totalBottles = 0;
                  });
                },
              ),
              if (_selectedBatch != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppTheme.backgroundColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Text('该批次剩余: ',
                          style: Theme.of(context).textTheme.bodyMedium),
                      Text(
                        QuantityConverter.bottlesToDisplay(
                            _selectedBatch!.quantityBottles, _specPerBox),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 报损数量
                const Text('报损数量',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          border: const OutlineInputBorder(),
                          hintText: '输入数量',
                          errorText: _totalBottles > _totalStock ? '超过库存' : null,
                        ),
                        onChanged: (val) {
                          final num = int.tryParse(val) ?? 0;
                          setState(() {
                            _totalBottles = _unit == 'box' ? num * _specPerBox : num;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'box', label: Text('箱')),
                        ButtonSegment(value: 'bottle', label: Text('瓶')),
                      ],
                      selected: {_unit},
                      onSelectionChanged: (Set<String> selected) {
                        setState(() => _unit = selected.first);
                      },
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),

              // 报损原因
              DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: const InputDecoration(labelText: '报损原因'),
                initialValue: _selectedReason,
                items: _damageReasons.map((r) {
                  return DropdownMenuItem(value: r, child: Text(r));
                }).toList(),
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _selectedReason = value;
                    _showCustomReason = value == '其他';
                  });
                },
              ),
              if (_showCustomReason) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _customReasonController,
                  decoration: const InputDecoration(
                    hintText: '请输入报损原因',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // 备注
              TextField(
                controller: _noteController,
                decoration: const InputDecoration(
                  labelText: '备注（选填）',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 24),

              // 提交按钮
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  backgroundColor: Colors.red.shade600,
                  foregroundColor: Colors.white,
                ),
                onPressed: (_totalBottles > 0 && _totalBottles <= _totalStock && _selectedBatch != null && !_submitting)
                    ? _submit
                    : null,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('确认报损'),
              ),
            ],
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

            final label =
                '${b.batchCode} | 剩余${QuantityConverter.bottlesToDisplay(b.quantityBottles, specPerBox)} | 到期:${b.expiryDate}';
            return DropdownMenuItem(
              value: b.id,
              child: Text(label,
                  style: TextStyle(color: textColor),
                  overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (value) {
            if (value == null) return;
            final s = batches.firstWhere((b) => b.id == value);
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
        );
      },
    );
  }
}
