class SettingsModel {
  final String key;
  final String value;

  const SettingsModel({
    required this.key,
    required this.value,
  });

  factory SettingsModel.fromMap(Map<String, dynamic> map) {
    return SettingsModel(
      key: map['key'] as String,
      value: map['value'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'key': key,
      'value': value,
    };
  }

  SettingsModel copyWith({
    String? key,
    String? value,
  }) {
    return SettingsModel(
      key: key ?? this.key,
      value: value ?? this.value,
    );
  }
}
