import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../database/database_helper.dart';
import '../../providers/inventory_provider.dart';
import '../../widgets/unit_input.dart';
import '../../widgets/collapsible_section.dart';
import '../../utils/date_calculator.dart';

class StockInScreen extends ConsumerStatefulWidget {
  const StockInScreen({super.key});

  @override
  ConsumerState<StockInScreen> createState() => _StockInScreenState();
}

class _StockInScreenState extends ConsumerState<StockInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _specController = TextEditingController(text: '12');
  final _thresholdController = TextEditingController();
  final _shelfLifeController = TextEditingController();
  final _batchCodeController = TextEditingController();
  final _locationController = TextEditingController();
  final _noteController = TextEditingController();
  final _productionDateController = TextEditingController();
  final _expiryDateController = TextEditingController();

  String _productName = '';
  int? _existingProductId;

  DateTime? _productionDate;
  int _totalBottles = 0;
  String _unit = 'box';
  bool _submitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _specController.dispose();
    _thresholdController.dispose();
    _shelfLifeController.dispose();
    _batchCodeController.dispose();
    _locationController.dispose();
    _noteController.dispose();
    _productionDateController.dispose();
    _expiryDateController.dispose();
    super.dispose();
  }

  void _calculateExpiry() {
    final shelfLife = int.tryParse(_shelfLifeController.text);
    if (_productionDate != null && shelfLife != null && shelfLife > 0) {
      final expiry = DateCalculator.calculateExpiry(_productionDate!, shelfLife);
      _expiryDateController.text = DateCalculator.formatDate(expiry);
    }
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      helpText: '选择生产日期',
    );
    if (date != null) {
      setState(() {
        _productionDate = date;
        _productionDateController.text = DateCalculator.formatDate(date);
        _calculateExpiry();
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_totalBottles <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入入库数量')),
      );
      return;
    }

    final spec = int.tryParse(_specController.text) ?? 1;
    final shelfLife = int.tryParse(_shelfLifeController.text) ?? 0;
    final expiryStr = _expiryDateController.text;
    final thresholdBoxes = int.tryParse(_thresholdController.text) ?? 0;
    final thresholdBottles = thresholdBoxes * spec;

    setState(() => _submitting = true);

    try {
      await ref.read(inventoryProvider).stockIn(
            productName: _nameController.text.trim(),
            specPerBox: spec,
            lowStockThreshold: thresholdBottles,
            existingProductId: _existingProductId,
            batchCode: _batchCodeController.text.trim(),
            productionDate: _productionDateController.text,
            shelfLifeDays: shelfLife,
            expiryDate: expiryStr,
            quantityBottles: _totalBottles,
            unit: _unit,
            location: _locationController.text.trim().isEmpty
                ? null
                : _locationController.text.trim(),
            note: _noteController.text.trim().isEmpty
                ? null
                : _noteController.text.trim(),
          );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('入库成功'),
          backgroundColor: AppTheme.successColor,
        ),
      );

      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('入库失败: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('入库')),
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
                    // ── 产品名称选择 ──
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _nameController,
                            decoration: const InputDecoration(
                              labelText: '酒水名称 *',
                              hintText: '输入新名称或选择已有',
                              border: OutlineInputBorder(),
                            ),
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) {
                                return '请输入酒水名称';
                              }
                              return null;
                            },
                            onChanged: (val) {
                              if (_existingProductId != null &&
                                  val.trim() != _productName) {
                                _existingProductId = null;
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 56,
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.list),
                            label: const Text('选择'),
                            onPressed: _showProductPicker,
                          ),
                        ),
                      ],
                    ),
                    if (_existingProductId != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '✓ 已选择已有产品，装箱规格自动填充',
                          style: TextStyle(
                              color: Colors.green.shade700, fontSize: 12),
                        ),
                      ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _specController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: '装箱规格（瓶/箱）'),
                      validator: (v) {
                        final val = int.tryParse(v ?? '');
                        if (val == null || val <= 0) return '请输入有效规格';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _thresholdController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '库存预警线',
                        hintText: '不想预警填0',
                        helperText: '低于此箱数时首页显示预警',
                        border: OutlineInputBorder(),
                        suffixText: '箱',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return '请输入预警线，不预警填0';
                        if (int.tryParse(value.trim()) == null) return '请输入整数';
                        if (int.parse(value.trim()) < 0) return '不能为负数';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _productionDateController,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: '生产日期',
                        suffixIcon: Icon(Icons.calendar_today),
                      ),
                      onTap: _pickDate,
                      validator: (v) =>
                          v == null || v.isEmpty ? '请选择生产日期' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _shelfLifeController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: '保质期（天）'),
                      onChanged: (_) => setState(_calculateExpiry),
                      validator: (v) {
                        final val = int.tryParse(v ?? '');
                        if (val == null || val <= 0) return '请输入有效天数';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _expiryDateController,
                      readOnly: true,
                      decoration: const InputDecoration(labelText: '到期日期'),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _batchCodeController,
                      decoration: const InputDecoration(
                        labelText: '入库批次',
                        hintText: '请输入批次号',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return '请输入入库批次号';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    UnitInput(
                      specPerBox:
                          int.tryParse(_specController.text) ?? 1,
                      labelText: '入库数量',
                      onChanged: (total, unit) {
                        _totalBottles = total;
                        _unit = unit;
                      },
                    ),
                    const SizedBox(height: 16),
                    CollapsibleSection(
                      title: '选填信息',
                      children: [
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _locationController,
                          decoration: const InputDecoration(labelText: '存放位置'),
                        ),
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
                    : const Text('确认入库'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showProductPicker() async {
    final db = await DatabaseHelper.instance.database;
    final products = await db.query('products', orderBy: 'name ASC');

    if (!mounted) return;

    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ProductPickerSheet(products: products),
    );

    if (selected != null && mounted) {
      final name = selected['name'] as String;
      final spec = (selected['spec_per_box'] as int?) ?? 12;
      final thresholdBottles = (selected['low_stock_threshold'] as int?) ?? 0;

      setState(() {
        _productName = name;
        _existingProductId = selected['id'] as int;
        _nameController.text = name;
        _specController.text = spec.toString();
        if (thresholdBottles > 0) {
          _thresholdController.text = (thresholdBottles ~/ spec).toString();
        } else {
          _thresholdController.clear();
        }
      });
    }
  }
}

class _ProductPickerSheet extends StatefulWidget {
  final List<Map<String, dynamic>> products;
  const _ProductPickerSheet({required this.products});

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  String _keyword = '';
  final _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _keyword.isEmpty
        ? widget.products
        : widget.products
            .where((p) =>
                (p['name'] as String).toLowerCase().contains(_keyword.toLowerCase()))
            .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (ctx, scrollCtrl) {
        return Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2)),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('选择酒水',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: '搜索酒水名称...',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8)),
                  suffixIcon: _keyword.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _keyword = '');
                          },
                        )
                      : null,
                ),
                onChanged: (val) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 200), () {
                    setState(() => _keyword = val.trim());
                  });
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text('没有匹配的酒水',
                          style: TextStyle(color: Colors.grey)))
                  : ListView.builder(
                      controller: scrollCtrl,
                      itemCount: filtered.length,
                      itemBuilder: (ctx, index) {
                        final p = filtered[index];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Colors.blue.shade50,
                            child: Text(
                              (p['name'] as String).isNotEmpty
                                  ? (p['name'] as String)[0]
                                  : '?',
                            ),
                          ),
                          title: Text(
                            p['name'] as String,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle:
                              Text('每箱${p['spec_per_box']}瓶'),
                          trailing:
                              const Icon(Icons.arrow_forward_ios, size: 16),
                          onTap: () => Navigator.pop(context, p),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
