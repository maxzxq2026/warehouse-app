import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/store_provider.dart';

class StoreManagementScreen extends ConsumerWidget {
  const StoreManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storesAsync = ref.watch(storeListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('门店管理'),
      ),
      body: storesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        error: (e, _) => Center(child: Text('加载失败: $e')),
        data: (stores) {
          if (stores.isEmpty) {
            return const Center(child: Text('暂无门店'));
          }
          return ListView.builder(
            itemCount: stores.length,
            itemBuilder: (context, index) {
              final store = stores[index];
              return ListTile(
                leading: const Icon(Icons.store_outlined),
                title: Text(store.name),
                subtitle: Text('创建于 ${store.createdAt}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => _confirmDelete(context, ref, store),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('添加门店'),
        onPressed: () => _addStoreDialog(context, ref),
      ),
    );
  }

  Future<void> _addStoreDialog(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加门店'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: '门店名称',
            hintText: '例如：天河路店',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, nameController.text.trim()),
            child: const Text('添加'),
          ),
        ],
      ),
    );

    if (name != null && name.isNotEmpty) {
      try {
        await addStore(name);
        if (context.mounted) {
          ref.invalidate(storeListProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('门店「$name」已添加')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('添加失败: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, Store store) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除'),
        content: Text('确定要删除门店「${store.name}」吗？\n此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await deleteStore(store.id);
        if (context.mounted) {
          ref.invalidate(storeListProvider);
          // If the deleted store was selected, switch to global
          final currentId = ref.read(currentStoreIdProvider);
          if (currentId == store.id) {
            ref.read(currentStoreIdProvider.notifier).state = 0;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('门店「${store.name}」已删除')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('删除失败: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }
}
