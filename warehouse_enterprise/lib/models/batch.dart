class Batch {
  final int? id;
  final int productId;
  final String batchCode;
  final String productionDate;
  final int shelfLifeDays;
  final String expiryDate;
  final int quantityBottles;
  final String createdAt;
  final String updatedAt;

  const Batch({
    this.id,
    required this.productId,
    required this.batchCode,
    required this.productionDate,
    required this.shelfLifeDays,
    required this.expiryDate,
    this.quantityBottles = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Batch.fromMap(Map<String, dynamic> map) {
    return Batch(
      id: map['id'] as int?,
      productId: map['product_id'] as int,
      batchCode: map['batch_code'] as String,
      productionDate: map['production_date'] as String,
      shelfLifeDays: map['shelf_life_days'] as int,
      expiryDate: map['expiry_date'] as String,
      quantityBottles: map['quantity_bottles'] as int? ?? 0,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'product_id': productId,
      'batch_code': batchCode,
      'production_date': productionDate,
      'shelf_life_days': shelfLifeDays,
      'expiry_date': expiryDate,
      'quantity_bottles': quantityBottles,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  Batch copyWith({
    int? id,
    int? productId,
    String? batchCode,
    String? productionDate,
    int? shelfLifeDays,
    String? expiryDate,
    int? quantityBottles,
    String? createdAt,
    String? updatedAt,
  }) {
    return Batch(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      batchCode: batchCode ?? this.batchCode,
      productionDate: productionDate ?? this.productionDate,
      shelfLifeDays: shelfLifeDays ?? this.shelfLifeDays,
      expiryDate: expiryDate ?? this.expiryDate,
      quantityBottles: quantityBottles ?? this.quantityBottles,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
