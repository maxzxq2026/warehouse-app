import 'package:flutter/material.dart';
import '../database/database_helper.dart';
import '../models/product.dart';

class ProductEditScreen extends StatefulWidget {
  final String? productId;

  const ProductEditScreen({super.key, this.productId});

  @override
  State<ProductEditScreen> createState() => _ProductEditScreenState();
}

class _ProductEditScreenState extends State<ProductEditScreen> {
  final _nameController = TextEditingController();
  final _specController = TextEditingController();
  final _thresholdController = TextEditingController();
  final _locationController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _isNew = true;

  @override
  void initState() {
    super.initState();
    if (widget.productId != null) {
      _isNew = false;
      _loadProduct();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _specController.dispose();
    _thresholdController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _loadProduct() async {
    final db = await DatabaseHelper.instance.database;
    final result = await db.query(
      'products',
      where: 'id = ?',
      whereArgs: [widget.productId],
    );
    if (result.isNotEmpty) {
      final product = Product.fromMap(result.first);
      _nameController.text = product.name;
      _specController.text = product.specPerBox.toString();
      _thresholdController.text = product.lowStockThreshold > 0
          ? product.lowStockThreshold.toString()
          : '';
      _locationController.text = product.location ?? '';
    }
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入货品名称')),
      );
      return;
    }
    final spec = int.tryParse(_specController.text) ?? 1;
    if (spec <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入有效规格')),
      );
      return;
    }
    final threshold = int.tryParse(_thresholdController.text) ?? 0;
    if (threshold < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('预警线不能为负数')),
      );
      return;
    }
    final location = _locationController.text.trim();
    final now = DateTime.now().toIso8601String();

    setState(() => _saving = true);
    try {
      final db = await DatabaseHelper.instance.database;
      if (_isNew) {
        await db.insert('products', {
          'name': name,
          'spec_per_box': spec,
          'low_stock_threshold': threshold,
          'location': location.isEmpty ? null : location,
          'created_at': now,
          'updated_at': now,
        });
      } else {
        await db.update(
          'products',
          {
            'name': name,
            'spec_per_box': spec,
            'low_stock_threshold': threshold,
            'location': location.isEmpty ? null : location,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [widget.productId],
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isNew ? '新增成功' : '保存成功'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? '新增商品' : '编辑商品'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('保存'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(labelText: '货品名称'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _specController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '装箱规格（瓶/箱）'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _thresholdController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '库存预警线',
                      hintText: '0 表示不预警',
                      suffixText: '瓶',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _locationController,
                    decoration: const InputDecoration(labelText: '存放位置'),
                  ),
                ],
              ),
            ),
    );
  }
}
