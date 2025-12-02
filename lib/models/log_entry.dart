class LogEntry {
  final int? id;
  final String displayId; // ✅ NEW
  final int? userId;
  final String? userName;  // ✅ Added userName field
  final String dateTime;
  final double ph;
  final double temperature;
  final String field1;
  final String field2;
  final String field3;
  final String customField1;
  final String customField2;
  final String mode;

  LogEntry({
    this.id,
    required this.displayId,
    this.userId,
    this.userName,  // ✅ Added to constructor
    required this.dateTime,
    required this.ph,
    required this.temperature,
    required this.field1,
    required this.field2,
    required this.field3,
    required this.customField1,
    required this.customField2,
    required this.mode,
  });

  factory LogEntry.fromJson(Map<String, dynamic> json) {
    return LogEntry(
      id: json['id'],
      displayId: 'ID-${(json['id'] ?? 0).toString().padLeft(3, '0')}', // ✅ NEW

      userId: json['user_id'],
      userName: json['user_name'],  // ✅ Parse userName from API
      dateTime: json['date_time'],
      ph: (json['ph'] as num).toDouble(),
      temperature: (json['temperature'] as num).toDouble(),
      field1: json['field1'] ?? '',
      field2: json['field2'] ?? '',
      field3: json['field3'] ?? '',
      customField1: json['custom_field_1'] ?? '',
      customField2: json['custom_field_2'] ?? '',
      mode: json['mode'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (userName != null) 'user_name': userName,  // ✅ Include in JSON
      'date_time': dateTime,
      'ph': ph,
      'temperature': temperature,
      'field1': field1,
      'field2': field2,
      'field3': field3,
      'custom_field_1': customField1,
      'custom_field_2': customField2,
      'mode': mode,
    };
  }

  String get formattedDate {
    try {
      final dt = DateTime.parse(dateTime);
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
    } catch (e) {
      return dateTime.split('T')[0];
    }
  }

  String get formattedTime {
    try {
      final dt = DateTime.parse(dateTime);
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
    } catch (e) {
      return dateTime.split('T').length > 1 ? dateTime.split('T')[1].substring(0, 8) : '00:00:00';
    }
  }

  String get formattedPh => ph.toStringAsFixed(2);
  String get formattedTemp => temperature.toStringAsFixed(1);
}

class LogFieldConfig {
  final String label;
  final String value;

  LogFieldConfig({required this.label, required this.value});

  factory LogFieldConfig.fromJson(Map<String, dynamic> json) {
    return LogFieldConfig(
      label: json['label'] ?? '',
      value: json['value'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'label': label,
      'value': value,
    };
  }
}