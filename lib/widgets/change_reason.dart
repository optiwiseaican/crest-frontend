import 'package:flutter/material.dart';

import '../services/api_client.dart';
import 'reason_dialog.dart';

/// Raised by [ChangeReason.run] when the user closed the reason dialog
/// instead of giving a reason. Callers usually stay silent for it:
///
/// ```dart
/// } on ApiException catch (e) {
///   if (e is! ChangeReasonCancelled) AppSnack.error(context, e.userMessage);
/// }
/// ```
class ChangeReasonCancelled extends ApiException {
  const ChangeReasonCancelled() : super(400, 'No reason was given, so nothing was changed.');
}

/// The reason for a controlled change.
///
/// The backend refuses such a change with 400 and
/// `X-Reason: CHANGE_REASON_REQUIRED` until a reason of 10-500 characters is
/// sent with it (header `X-Change-Reason`, see `ApiClient.put(reason: ...)`).
class ChangeReason {
  const ChangeReason._();

  /// Runs [call] with the reason for the change.
  ///
  /// With [reason] null the user is asked first ([title] / [message] describe
  /// the change). If the backend still answers that a reason is required -
  /// the one given was not accepted - the user is asked again and [call] runs
  /// once more.
  ///
  /// Throws what [call] throws, or [ChangeReasonCancelled] when a dialog was
  /// cancelled.
  static Future<T> run<T>(
    BuildContext context,
    Future<T> Function(String reason) call, {
    String? reason,
    String title = ReasonDialog.defaultTitle,
    String message = ReasonDialog.defaultMessage,
  }) async {
    var given = reason?.trim() ?? '';
    if (given.isEmpty) {
      given = await _ask(context, title, message);
    }
    final ApiException refusal;
    try {
      return await call(given);
    } on ApiException catch (e) {
      if (!e.needsChangeReason || !context.mounted) rethrow;
      refusal = e;
    }
    if (!context.mounted) throw refusal;
    // The backend explains what was wrong with the reason; show that.
    final again = await _ask(context, title, refusal.userMessage);
    return call(again);
  }

  static Future<String> _ask(BuildContext context, String title, String message) async {
    final reason = await ReasonDialog.show(context, title: title, message: message);
    if (reason == null || reason.trim().isEmpty) throw const ChangeReasonCancelled();
    return reason.trim();
  }
}
