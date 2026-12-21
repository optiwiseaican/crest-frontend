import '../utils/json_parse.dart';

/// Electronic-signature meanings and workflow stages, as the backend names them.
class SignatureMeanings {
  const SignatureMeanings._();

  static const String preparedBy = 'PREPARED_BY';
  static const String reviewedBy = 'REVIEWED_BY';
  static const String approvedBy = 'APPROVED_BY';
  static const String rejectedBy = 'REJECTED_BY';

  static const int remarksMaxLength = 500;

  /// The statement shown to the signer.
  static const String statement =
      'By signing, I confirm this electronic signature is the legally binding '
      'equivalent of my handwritten signature.';

  /// Labels used until `GET /api/signatures/meanings` answered.
  static const Map<String, String> defaultLabels = {
    preparedBy: 'Prepared By',
    reviewedBy: 'Checked/Reviewed By',
    approvedBy: 'Approved By',
    rejectedBy: 'Rejected By',
  };

  /// The signature a record in [effectiveStage] is waiting for.
  static String? nextFor(String? effectiveStage) {
    switch (effectiveStage?.toUpperCase()) {
      case 'PENDING':
        return preparedBy;
      case 'PREPARED':
        return reviewedBy;
      case 'REVIEWED':
        return approvedBy;
      default:
        return null;
    }
  }

  /// "PREPARED_BY" -> "Prepared By", for a meaning without a known label.
  static String fallbackLabel(String key) => key
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1).toLowerCase())
      .join(' ');

  /// The label of [key]: from [meanings] when loaded, else the built-in one.
  static String label(String key, [List<SignatureMeaning> meanings = const []]) {
    for (final meaning in meanings) {
      if (meaning.key == key && meaning.label.isNotEmpty) return meaning.label;
    }
    return defaultLabels[key] ?? fallbackLabel(key);
  }

  /// Whether remarks are mandatory for [key] (always for a rejection).
  static bool remarksRequired(String? key, [List<SignatureMeaning> meanings = const []]) {
    if (key == null) return false;
    for (final meaning in meanings) {
      if (meaning.key == key) return meaning.remarksRequired;
    }
    return key == rejectedBy;
  }

  /// An error for the remarks field, or null when [text] is acceptable.
  static String? validateRemarks(String text, {required bool required}) {
    final length = text.trim().length;
    if (length == 0) return required ? 'Enter the reason for the rejection.' : null;
    if (length > remarksMaxLength) return 'Remarks cannot exceed $remarksMaxLength characters.';
    return null;
  }
}

/// One entry of `GET /api/signatures/meanings`.
class SignatureMeaning {
  final String key;
  final String label;
  final String? permission;
  final bool remarksRequired;

  const SignatureMeaning({
    required this.key,
    required this.label,
    this.permission,
    this.remarksRequired = false,
  });

  factory SignatureMeaning.fromJson(Map<String, dynamic> json) {
    final key = parseString(json['key']).trim().toUpperCase();
    return SignatureMeaning(
      key: key,
      label: parseString(json['label']).trim(),
      permission: parseStringOrNull(json['permission']),
      remarksRequired: json['remarks_required'] == null
          ? key == SignatureMeanings.rejectedBy
          : parseBool(json['remarks_required']),
    );
  }

  /// The `meanings` list of the backend answer; malformed entries are skipped.
  static List<SignatureMeaning> listFromJson(Map<String, dynamic> json) => [
        for (final meaning in parseList(json['meanings'], SignatureMeaning.fromJson,
            label: 'signature meaning'))
          if (meaning.key.isNotEmpty) meaning,
      ];
}

/// One applied electronic signature.
class ESignature {
  final String username;
  final String? fullName;
  final String? role;
  final String meaning;
  final String meaningLabel;

  /// `PREPARED`, `REVIEWED`, `APPROVED` or `REJECTED`.
  final String outcomeStatus;
  final String? remarks;

  /// Local time of the instrument, as stored.
  final String createdAt;
  final String? rejectedFromStage;

  const ESignature({
    required this.username,
    this.fullName,
    this.role,
    required this.meaning,
    required this.meaningLabel,
    required this.outcomeStatus,
    this.remarks,
    required this.createdAt,
    this.rejectedFromStage,
  });

  factory ESignature.fromJson(Map<String, dynamic> json) {
    final meaning = parseString(json['meaning']).trim().toUpperCase();
    final label = parseStringOrNull(json['meaning_label'])?.trim();
    final remarks = parseStringOrNull(json['remarks'])?.trim();
    final fullName = parseStringOrNull(json['full_name'])?.trim();
    return ESignature(
      username: parseString(json['username']),
      fullName: fullName == null || fullName.isEmpty ? null : fullName,
      role: parseStringOrNull(json['role']),
      meaning: meaning,
      meaningLabel:
          label == null || label.isEmpty ? SignatureMeanings.label(meaning) : label,
      outcomeStatus: parseString(json['outcome_status']).toUpperCase(),
      remarks: remarks == null || remarks.isEmpty ? null : remarks,
      createdAt: parseString(json['created_at']),
      rejectedFromStage: parseStringOrNull(json['rejected_from_stage']),
    );
  }

  DateTime? get signedAt => parseDateTime(createdAt);

  bool get isRejection => outcomeStatus == 'REJECTED';

  /// "Ada Lovelace (ada)" or just the user name.
  String get signer {
    final name = fullName;
    if (name == null || name == username) return username;
    return username.isEmpty ? name : '$name ($username)';
  }
}

/// `GET /api/signatures` / the answer of `POST /api/signatures`.
class SignatureStatus {
  /// `PENDING`, `PREPARED`, `REVIEWED`, `APPROVED` or `REJECTED`.
  final String stage;
  final String stageLabel;

  /// The stage the workflow continues from (differs from [stage] after a
  /// rejection).
  final String effectiveStage;

  /// True once approved: nothing more can be signed.
  final bool locked;
  final List<ESignature> signatures;

  /// Meanings the current user may apply now.
  final List<String> allowedMeanings;

  /// Meaning -> why the current user cannot apply it now.
  final Map<String, String> blockedMeanings;

  const SignatureStatus({
    this.stage = 'PENDING',
    this.stageLabel = 'Pending',
    this.effectiveStage = 'PENDING',
    this.locked = false,
    this.signatures = const [],
    this.allowedMeanings = const [],
    this.blockedMeanings = const {},
  });

  static const Map<String, String> _stageLabels = {
    'PENDING': 'Pending',
    'PREPARED': 'Prepared',
    'REVIEWED': 'Reviewed',
    'APPROVED': 'Approved',
    'REJECTED': 'Rejected',
  };

  /// "Pending" / "Prepared" / ... for a stage key; the key itself when unknown.
  static String labelOf(String? stage, [String? label]) {
    final given = label?.trim();
    if (given != null && given.isNotEmpty) return given;
    final key = (stage ?? '').trim().toUpperCase();
    if (key.isEmpty) return 'Pending';
    return _stageLabels[key] ?? SignatureMeanings.fallbackLabel(key);
  }

  factory SignatureStatus.fromJson(Map<String, dynamic> json) {
    final stage = parseString(json['stage'], fallback: 'PENDING').trim().toUpperCase();
    final effective = parseStringOrNull(json['effective_stage'])?.trim().toUpperCase();
    final blocked = <String, String>{};
    asJsonMap(json['blocked_meanings']).forEach((key, value) {
      final text = parseStringOrNull(value)?.trim();
      if (text != null && text.isNotEmpty) blocked[key.toUpperCase()] = text;
    });
    return SignatureStatus(
      stage: stage.isEmpty ? 'PENDING' : stage,
      stageLabel: labelOf(stage, parseStringOrNull(json['stage_label'])),
      effectiveStage: effective == null || effective.isEmpty ? stage : effective,
      locked: json['locked'] == null ? stage == 'APPROVED' : parseBool(json['locked']),
      signatures: parseList(json['signatures'], ESignature.fromJson, label: 'signature'),
      allowedMeanings: [
        for (final meaning in parseStringList(json['allowed_meanings']))
          if (meaning.trim().isNotEmpty) meaning.trim().toUpperCase(),
      ],
      blockedMeanings: blocked,
    );
  }

  bool get canSign => allowedMeanings.isNotEmpty;

  /// Why nothing can be signed, in one sentence: the reason for the signature
  /// the record is waiting for, else any reason. Null when something is
  /// allowed or the backend gave no reason.
  String? get blockedHint {
    if (canSign || blockedMeanings.isEmpty) return null;
    final next = SignatureMeanings.nextFor(effectiveStage);
    return blockedMeanings[next] ?? blockedMeanings.values.first;
  }
}
