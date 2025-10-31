class LogEntry {
  final int? id;
  final String dateTime;
  final double ph;
  final double temperature;
  final String field1;
  final String field2;
  final String field3;
  final String customField1;
  final String customField2;

  LogEntry({
    this.id,
    required this.dateTime,
    required this.ph,
    required this.temperature,
    required this.field1,
    required this.field2,
    required this.field3,
    required this.customField1,
    required this.customField2,
  });

  factory LogEntry.fromJson(Map<String, dynamic> json) {
    return LogEntry(
      id: json['id'],
      dateTime: json['date_time'],
      ph: (json['ph'] as num).toDouble(),
      temperature: (json['temperature'] as num).toDouble(),
      field1: json['field1'] ?? '',
      field2: json['field2'] ?? '',
      field3: json['field3'] ?? '',
      customField1: json['custom_field_1'] ?? '',
      customField2: json['custom_field_2'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'date_time': dateTime,
      'ph': ph,
      'temperature': temperature,
      'field1': field1,
      'field2': field2,
      'field3': field3,
      'custom_field_1': customField1,
      'custom_field_2': customField2,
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