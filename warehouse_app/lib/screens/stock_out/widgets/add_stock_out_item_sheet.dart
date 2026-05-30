import 'dart:async';
import 'package:flutter/material.dart';
import '../../../database/database_helper.dart';
import '../../../models/stock_out_item.dart';
import '../../../utils/quantity_converter.dart';

class AddStockOutItemSheet extends StatefulWidget {
  const AddStockOutItemSheet({super.key});
  @override
  State<AddStockOutItemSheet> createState() => _AddStockOutItemSheetState();
}

class _AddStockOutItemSheetState extends State<AddStockOutItemSheet> {
  final _searchController = TextEditingController();
  Timer? _debounceTimer;
  String _searchKeyword = '';

  int? _selectedProductId;
  String? _selectedProductName;
  int _specPerBox = 12;
  int _totalStock = 0;
  int _outBottles = 0;
  String _unit = '箱';

  List<Map<String, dynamic>> _products = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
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
      _products = results;
      _loading = false;
    });
  }

  List<Map<String, dynamic>> get _filteredProducts {
    if (_searchKeyword.isEmpty) return _products;
    return _products.where((p) {
      final name = (p['name'] as String).toLowerCase();
      return name.contains(_searchKeyword.toLowerCase());
    }).toList();
  }

  Future<void> _onProductSelected(Map<String, dynamic> product) async {
    final productId = product['id'] as int;
    final db = await DatabaseHelper.instance.database;
    final result = await db.rawQuery(
      'SELECT COALESCE(SUM(quantity_bottles), 0) as total FROM batches WHERE product_id = ? AND quantity_bottles > 0',
      [productId],
    );
    setState(() {
      _selectedProductId = productId;
      _selectedProductName = product['name'] as String;
      _specPerBox = product['spec_per_box'] as int;
      _totalStock = result.first['total'] as int;
      _outBottles = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final filteredProducts = _filteredProducts;

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollController,
            children: [
              // 拖拽指示条
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text('添加出库酒水',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),

              // 搜索框
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: '搜索酒水名称...',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8)),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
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
                  _debounceTimer =
                      Timer(const Duration(milliseconds: 300), () {
                    setState(() => _searchKeyword = value.trim());
                  });
                },
              ),
              const SizedBox(height: 12),

              // 选择产品
              const Text('选择酒水',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else if (_products.isEmpty)
                const Text('暂无库存', style: TextStyle(color: Colors.grey))
              else if (filteredProducts.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(
                    child: Text('没有找到匹配的酒水',
                        style: TextStyle(color: Colors.grey)),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 250),
                  child: SingleChildScrollView(
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        children: filteredProducts.map((p) {
                          final isSelected = _selectedProductId == p['id'];
                          return ListTile(
                            title: Text(p['name'] as String),
                            subtitle: Text('每箱${p['spec_per_box']}瓶'),
                            trailing: isSelected
                                ? const Icon(Icons.check_circle,
                                    color: Colors.green)
                                : const Icon(Icons.radio_button_unchecked,
                                    color: Colors.grey),
                            selected: isSelected,
                            onTap: () => _onProductSelected(p),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),

              if (_selectedProductId != null) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.inventory_2, color: Colors.blue),
                      const SizedBox(width: 8),
                      Text('当前总库存: ',
                          style: TextStyle(color: Colors.grey[700])),
                      Text(
                        QuantityConverter.bottlesToDisplay(_totalStock, _specPerBox),
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                // 出库数量
                const Text('出库数量',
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
                          errorText:
                              _outBottles > _totalStock ? '超过库存' : null,
                        ),
                        onChanged: (val) {
                          final num = int.tryParse(val) ?? 0;
                          setState(() {
                            _outBottles =
                                _unit == '箱' ? num * _specPerBox : num;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: '箱', label: Text('箱')),
                        ButtonSegment(value: '瓶', label: Text('瓶')),
                      ],
                      selected: {_unit},
                      onSelectionChanged: (Set<String> selected) {
                        setState(() => _unit = selected.first);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 30),
                // 添加按钮
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: (_outBottles > 0 && _outBottles <= _totalStock)
                      ? () {
                          Navigator.pop(
                            context,
                            StockOutItem(
                              productId: _selectedProductId!,
                              productName: _selectedProductName!,
                              specPerBox: _specPerBox,
                              totalStockBottles: _totalStock,
                              outBottles: _outBottles,
                              unit: _unit == '箱' ? 'box' : 'bottle',
                            ),
                          );
                        }
                      : null,
                  child: const Text('添加到出库清单'),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
