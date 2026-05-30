class Transfer {
  final int? id;
  final int productId;
  final int batchId;
  final int quantityBottles;
  final String? fromLocation;
  final String? toLocation;
  final String? note;
  final String createdAt;

  const Transfer({
    this.id,
    required this.productId,
    required this.batchId,
    required this.quantityBottles,
    this.fromLocation,
    this.toLocation,
    this.note,
    required this.createdAt,
  });

  factory Transfer.fromMap(Map<String, dynamic> map) {
    return Transfer(
      id: map['id'] as int?,
      productId: map['product_id'] as int,
      batchId: map['batch_id'] as int,
      quantityBottles: map['quantity_bottles'] as int,
      fromLocation: map['from_location'] as String?,
      toLocation: map['to_location'] as String?,
      note: map['note'] as String?,
      createdAt: map['created_at'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'product_id': productId,
      'batch_id': batchId,
      'quantity_bottles': quantityBottles,
      'from_location': fromLocation,
      'to_location': toLocation,
      'note': note,
      'created_at': createdAt,
    };
  }

  Transfer copyWith({
    int? id,
    int? productId,
    int? batchId,
    int? quantityBottles,
    String? fromLocation,
    String? toLocation,
    String? note,
    String? createdAt,
  }) {
    return Transfer(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      batchId: batchId ?? this.batchId,
      quantityBottles: quantityBottles ?? this.quantityBottles,
      fromLocation: fromLocation ?? this.fromLocation,
      toLocation: toLocation ?? this.toLocation,
      note: note ?? this.note,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
