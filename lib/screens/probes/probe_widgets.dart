import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../models/probe.dart';
import '../../services/api_client.dart';
import '../../services/records_service.dart';
import '../../widgets/reason_dialog.dart';

/// Chooses a picture stored on this device or a USB stick.
class ProbePhotoSource {
  const ProbePhotoSource._();

  static const int maxBytes = 15 * 1024 * 1024;

  /// Returns the picture's bytes, or null when the user cancelled.
  static Future<Uint8List?> Function() choose = _choose;

  static Future<Uint8List?> _choose() async {
    final file = await openFile(acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Pictures',
        extensions: ['jpg', 'jpeg', 'png', 'webp', 'bmp'],
        mimeTypes: ['image/jpeg', 'image/png', 'image/webp', 'image/bmp'],
        uniformTypeIdentifiers: ['public.image'],
      ),
    ]);
    if (file == null) return null;
    if (await file.length() > maxBytes) {
      throw const ApiException(400, 'The picture must be smaller than 15 MB.');
    }
    return file.readAsBytes();
  }
}

/// The probe's photo, or an icon while it has none.
class ProbePhoto extends StatefulWidget {
  const ProbePhoto({super.key, required this.probe, this.size = 44});

  final Probe probe;
  final double size;

  /// The photos already read, by probe and photo version.
  static final Map<String, Future<Uint8List>> _cache = {};

  static Future<Uint8List> _load(Probe probe) {
    final key = '${probe.probeId}|${probe.photoUpdatedAt}';
    final known = _cache[key];
    if (known != null) return known;
    if (_cache.length >= 40) _cache.remove(_cache.keys.first);
    final photo = ProbeService.photo(probe.probeId);
    _cache[key] = photo;
    // A failed read is tried again the next time the photo is shown.
    photo.then<void>((_) {}, onError: (_) {
      _cache.remove(key);
    });
    return photo;
  }

  @override
  State<ProbePhoto> createState() => _ProbePhotoState();
}

class _ProbePhotoState extends State<ProbePhoto> {
  Future<Uint8List>? _photo;

  @override
  void initState() {
    super.initState();
    if (widget.probe.hasPhoto) _photo = ProbePhoto._load(widget.probe);
  }

  @override
  void didUpdateWidget(ProbePhoto old) {
    super.didUpdateWidget(old);
    if (old.probe.probeId != widget.probe.probeId ||
        old.probe.photoUpdatedAt != widget.probe.photoUpdatedAt) {
      _photo = widget.probe.hasPhoto ? ProbePhoto._load(widget.probe) : null;
    }
  }

  Widget get _placeholder => Icon(
        Icons.science_outlined,
        size: widget.size * 0.5,
        color: ProbeStatus.colorOf(widget.probe.condition),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.size,
      height: widget.size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: _photo == null
          ? _placeholder
          : FutureBuilder<Uint8List>(
              future: _photo,
              builder: (_, snapshot) => snapshot.data == null
                  ? _placeholder
                  : Image.memory(
                      snapshot.data!,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => _placeholder,
                    ),
            ),
    );
  }
}

/// Asks for the reason and records the override of an expired probe. Returns
/// the backend's message, or null when the user cancelled. Throws the
/// [ApiException] of a refusal.
Future<String?> overrideProbeUse(BuildContext context, String sensorId, String blockReason) async {
  final reason = await ReasonDialog.show(
    context,
    title: 'Override Probe Restriction',
    message: '$blockReason The override is recorded and lasts until you close this page.',
    confirmLabel: 'Override',
  );
  return reason == null ? null : ProbeService.overrideUse(sensorId, reason);
}
