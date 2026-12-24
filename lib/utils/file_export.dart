import 'dart:convert';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'app_log.dart';

/// Raised when a file could not be written.
class FileExportException implements Exception {
  final String message;
  const FileExportException(this.message);

  @override
  String toString() => message;
}

/// Saving exported files and building CSV on the client.
class FileExport {
  const FileExport._();

  /// Saves [bytes] as `<name>.<ext>` and returns where it was written.
  /// Throws [FileExportException] when nothing was saved, so callers only
  /// report success when the file really exists.
  static Future<String> save({
    required String name,
    required List<int> bytes,
    required String ext,
    MimeType mimeType = MimeType.other,
  }) async {
    if (bytes.isEmpty) throw const FileExportException('There is nothing to export.');
    final String result;
    try {
      result = await FileSaver.instance.saveFile(
        name: name,
        bytes: bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
        ext: ext,
        mimeType: mimeType,
      );
    } catch (e) {
      AppLog.e('Saving export failed', e);
      throw const FileExportException('The file could not be saved on this device.');
    }
    // A browser downloads the file itself and never reveals the path.
    if (kIsWeb) return 'your browser downloads';
    // file_saver answers with an apology sentence instead of a path on failure.
    final looksLikePath = result.contains('/') || result.contains(r'\');
    if (result.trim().isEmpty || !looksLikePath || result.startsWith('Something went wrong')) {
      throw const FileExportException('The file could not be saved on this device.');
    }
    return result;
  }

  static Future<String> saveText({
    required String name,
    required String content,
    required String ext,
    MimeType mimeType = MimeType.other,
  }) =>
      save(name: name, bytes: utf8.encode(content), ext: ext, mimeType: mimeType);

  /// One CSV cell: quoted when needed, and neutralised so a spreadsheet does
  /// not run it as a formula.
  static String csvCell(Object? value) {
    var text = value?.toString() ?? '';
    if (text.isNotEmpty && '=+-@\t\r'.contains(text[0]) && double.tryParse(text) == null) {
      text = "'$text";
    }
    if (text.contains(',') || text.contains('"') || text.contains('\n') || text.contains('\r')) {
      text = '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }

  static String csv(List<String> header, Iterable<List<Object?>> rows) {
    final buffer = StringBuffer()..writeln(header.map(csvCell).join(','));
    for (final row in rows) {
      buffer.writeln(row.map(csvCell).join(','));
    }
    return buffer.toString();
  }

  /// `logs_PH-001_20260131_101500`.
  static String stampedName(String prefix, {DateTime? now}) {
    final t = now ?? DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${prefix}_${t.year}${two(t.month)}${two(t.day)}_${two(t.hour)}${two(t.minute)}${two(t.second)}';
  }
}
