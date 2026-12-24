/// Result of checking a set of calibration buffer values.
class BufferValidationResult {
  /// The parsed buffers when valid, otherwise null.
  final List<double>? values;

  /// What is wrong, when invalid.
  final String? error;

  const BufferValidationResult.valid(List<double> this.values) : error = null;
  const BufferValidationResult.invalid(String this.error) : values = null;

  bool get isValid => values != null;
}

/// Client-side copy of the backend's buffer rules, so the operator gets the
/// reason before anything is sent: every value strictly between 0 and 14, the
/// right count for the mode, strictly ascending and clearly distinct.
class BufferValidation {
  const BufferValidation._();

  /// Buffers closer than this cannot be told apart reliably.
  static const double minSeparation = 0.05;

  static int countForMode(String mode) => mode == '3_point' ? 3 : 5;

  static BufferValidationResult validateText(String mode, List<String> inputs) {
    final values = <double>[];
    for (var i = 0; i < inputs.length; i++) {
      final text = inputs[i].trim().replaceAll(',', '.');
      final parsed = double.tryParse(text);
      if (parsed == null || !parsed.isFinite) {
        return BufferValidationResult.invalid('Buffer ${i + 1} is not a number.');
      }
      values.add(parsed);
    }
    return validate(mode, values);
  }

  static BufferValidationResult validate(String mode, List<double> values) {
    final expected = countForMode(mode);
    if (values.length != expected) {
      return BufferValidationResult.invalid('This mode needs exactly $expected buffer values.');
    }
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (!v.isFinite || v <= 0 || v >= 14) {
        return BufferValidationResult.invalid('Buffer ${i + 1} must be between 0 and 14 pH.');
      }
      if (i > 0) {
        if (v <= values[i - 1]) {
          return BufferValidationResult.invalid(
              'Buffers must be in ascending order (buffer ${i + 1} is not above buffer $i).');
        }
        if (v - values[i - 1] < minSeparation) {
          return BufferValidationResult.invalid(
              'Buffers $i and ${i + 1} are too close together to calibrate against.');
        }
      }
    }
    return BufferValidationResult.valid(List<double>.unmodifiable(values));
  }
}
