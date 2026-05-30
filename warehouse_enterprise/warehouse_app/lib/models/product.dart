class Product {
  final int? id;
  final String name;
  final int specPerBox;
  final int lowStockThreshold;
  final String? location;
  final String createdAt;
  final String updatedAt;

  const Product({
    this.id,
    required this.name,
    this.specPerBox = 1,
    this.lowStockThreshold = 0,
    this.location,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] as int?,
      name: map['name'] as String,
      specPerBox: map['spec_per_box'] as int? ?? 1,
      lowStockThreshold: (map['low_stock_threshold'] as int?) ?? 0,
      location: map['location'] as String?,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'spec_per_box': specPerBox,
      'low_stock_threshold': lowStockThreshold,
      'location': location,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  Product copyWith({
    int? id,
    String? name,
    int? specPerBox,
    int? lowStockThreshold,
    String? location,
    String? createdAt,
    String? updatedAt,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      specPerBox: specPerBox ?? this.specPerBox,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      location: location ?? this.location,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
