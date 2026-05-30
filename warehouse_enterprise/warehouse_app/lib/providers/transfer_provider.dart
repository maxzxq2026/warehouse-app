import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_helper.dart';
import '../models/transfer.dart';
import 'ledger_provider.dart';
import 'risk_dashboard_provider.dart';

class TransferService {
  final Ref _ref;

  TransferService(this._ref);

  Future<void> transfer({
    required int productId,
    required int batchId,
    required int quantityBottles,
    required String fromLocation,
    required String toLocation,
    String unit = 'box',
    String? note,
  }) async {
    final db = DatabaseHelper.instance;
    final now = DateTime.now().toIso8601String();

    await db.insert('transfers', {
      'product_id': productId,
      'batch_id': batchId,
      'quantity_bottles': quantityBottles,
      'from_location': fromLocation,
      'to_location': toLocation,
      'note': note,
      'created_at': now,
    });

    await db.insert('inventory_transactions', {
      'type': 'transfer',
      'product_id': productId,
      'batch_id': batchId,
      'quantity_bottles': quantityBottles,
      'unit': unit,
      'note': note,
      'created_at': now,
    });

    _ref.invalidate(inventorySummaryProvider);
    _ref.invalidate(transactionHistoryProvider);
    _ref.invalidate(recentTransactionsProvider);
    _ref.invalidate(riskDashboardProvider);
  }
}

final transferProvider = Provider<TransferService>((ref) {
  return TransferService(ref);
});

final recentTransfersProvider = FutureProvider<List<Transfer>>((ref) async {
  final data = await DatabaseHelper.instance.query(
    'transfers',
    orderBy: 'created_at DESC',
    limit: 20,
  );
  return data.map((m) => Transfer.fromMap(m)).toList();
});
