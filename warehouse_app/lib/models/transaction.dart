class InventoryTransaction {
  final int? id;
  final String type;
  final int productId;
  final int batchId;
  final int quantityBottles;
  final String unit;
  final String? operator;
  final String? note;
  final String createdAt;

  const InventoryTransaction({
    this.id,
    required this.type,
    required this.productId,
    required this.batchId,
    required this.quantityBottles,
    this.unit = 'box',
    this.operator,
    this.note,
    required this.createdAt,
  });

  factory InventoryTransaction.fromMap(Map<String, dynamic> map) {
    return InventoryTransaction(
      id: map['id'] as int?,
      type: map['type'] as String,
      productId: map['product_id'] as int,
      batchId: map['batch_id'] as int,
      quantityBottles: map['quantity_bottles'] as int,
      unit: (map['unit'] as String?) ?? 'box',
      operator: map['operator'] as String?,
      note: map['note'] as String?,
      createdAt: map['created_at'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'type': type,
      'product_id': productId,
      'batch_id': batchId,
      'quantity_bottles': quantityBottles,
      'unit': unit,
      'operator': operator,
      'note': note,
      'created_at': createdAt,
    };
  }

  InventoryTransaction copyWith({
    int? id,
    String? type,
    int? productId,
    int? batchId,
    int? quantityBottles,
    String? unit,
    String? operator,
    String? note,
    String? createdAt,
  }) {
    return InventoryTransaction(
      id: id ?? this.id,
      type: type ?? this.type,
      productId: productId ?? this.productId,
      batchId: batchId ?? this.batchId,
      quantityBottles: quantityBottles ?? this.quantityBottles,
      unit: unit ?? this.unit,
      operator: operator ?? this.operator,
      note: note ?? this.note,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
