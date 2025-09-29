import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/* -------------------- Devices -------------------- */

class ConnectedDevice {
  final String name;
  final bool online;
  ConnectedDevice(this.name, this.online);
}

/* -------------------- App -------------------- */

void main() => runApp(const CrestApp());

class CrestApp extends StatelessWidget {
  const CrestApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CREST Focus Stack',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blueGrey),
      home: const FocusStackHome(),
    );
  }
}

/* ---------------- models / labels ---------------- */

enum SensorType { ph, ec, dox }
String label(SensorType t) => switch (t) {
  SensorType.ph => 'pH',
  SensorType.ec => 'EC',
  SensorType.dox => 'DO'
};

/* ---------------- WebSocket service ---------------- */

class WSService {
  WSService(String url) : _uri = Uri.parse(url);
  final Uri _uri;
  WebSocketChannel? _ch;
  final _bus = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get stream => _bus.stream;
  final ValueNotifier<bool> connected = ValueNotifier(false);

  void connect() {
    dispose();
    try {
      _ch = WebSocketChannel.connect(_uri);
      _ch!.stream.listen((e) {
        connected.value = true;
        final data = e is String ? jsonDecode(e) : e;
        if (data is Map) _bus.add(Map<String, dynamic>.from(data));
      }, onError: (_) {
        connected.value = false;
        _retry();
      }, onDone: () {
        connected.value = false;
        _retry();
      });
    } catch (_) {
      connected.value = false;
      _retry();
    }
  }

  void _retry() =>
      Future.delayed(const Duration(seconds: 2), () {
        if (!_bus.isClosed) connect();
      });

  void dispose() {
    try {
      _ch?.sink.close();
    } catch (_) {}
    _ch = null;
  }
}

/* ---------------- Home Screen ---------------- */

class FocusStackHome extends StatefulWidget {
  const FocusStackHome({super.key});
  @override
  State<FocusStackHome> createState() => _FocusStackHomeState();
}

class _FocusStackHomeState extends State<FocusStackHome> {
  final items = [SensorType.ec, SensorType.ph, SensorType.dox]; // left, center, right
  int focused = 1; // start with pH focused

  late final WSService _ws;
  StreamSubscription<Map<String, dynamic>>? _sub;

  final Map<SensorType, double?> cache = {
    SensorType.ph: null,
    SensorType.ec: null,
    SensorType.dox: null,
  };

  // demo device list (replace with live data later)
  final devices = <ConnectedDevice>[
    ConnectedDevice('pH Probe', true),
    ConnectedDevice('EC Sensor', false),
    ConnectedDevice('DO Probe', true),
  ];

  @override
  void initState() {
    super.initState();
    _ws = WSService('ws://127.0.0.1:8080/ws/live')..connect();
    _attachToFocused();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ws.dispose();
    super.dispose();
  }

  void _attachToFocused() {
    _sub?.cancel();
    final active = items[focused];
    _sub = _ws.stream.listen((data) {
      // backend demo sends {"ph": ...}; mirror to other cards for now
      final v = (data['ph'] as num?)?.toDouble();
      if (mounted) setState(() => cache[active] = v);
    });
  }

  void _bringToFront(int idx) {
    if (idx == focused) {
      // TODO: navigate to device-specific page
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${label(items[idx])} tapped')));
      return;
    }
    setState(() => focused = idx);
    _attachToFocused();
  }

  @override
  Widget build(BuildContext context) {
    final sz = MediaQuery.of(context).size;

    // Card sizing (safe for different screens)
    final cardW = (sz.width * 0.62).clamp(420.0, 900.0);
    final cardH = (sz.height * 0.42).clamp(220.0, 520.0);

    const peekShift = 180.0; // horizontal offset for side cards
    const smallScale = 0.90;

    final params = List.generate(3, (i) {
      final isFront = i == focused;
      final dx = (i - focused) * peekShift;
      final scale = isFront ? 1.0 : smallScale;
      final top = isFront ? 0.0 : 18.0;
      final opacity = isFront ? 1.0 : 0.8;
      final z = isFront ? 3 : (i == 1 ? 2 : 1);
      return _CardParams(dx, top, scale, opacity, z, isFront);
    });

    final order = [0, 1, 2]..sort((a, b) => params[a].z.compareTo(params[b].z));

    return Scaffold(
      appBar: AppBar(
        title: const Text('CREST — Home'),
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: _ws.connected,
            builder: (_, ok, __) => Padding(
              padding: const EdgeInsets.only(right: 12,),
              child: Icon(ok ? Icons.cloud_done : Icons.cloud_off,
                  color: ok ? Colors.teal : Colors.redAccent),
            ),
          ),
        ],
      ),

      // Device bar is now part of the BODY (no AppBar overflow)
      body: SafeArea(
        child: Column(
          children: [
            _DeviceBar(devices: devices),
            const Divider(height: 1),

            // Cards
            Expanded(
              child: Center(
                child: SizedBox(
                  width: cardW + 320,      // room to show peeks
                  height: cardH + 120,     // vertical breathing space
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final i in order)
                        AnimatedPositioned(
                          key: ValueKey(i),
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOutCubic,
                          left: (cardW + 320) / 2 - cardW / 2 + params[i].dx,
                          top: 40 + params[i].top,
                          child: AnimatedScale(
                            scale: params[i].scale,
                            duration: const Duration(milliseconds: 250),
                            child: AnimatedOpacity(
                              opacity: params[i].opacity,
                              duration: const Duration(milliseconds: 250),
                              child: GestureDetector(
                                onTap: () => _bringToFront(i),
                                child: SensorCard(
                                  width: cardW,
                                  height: cardH,
                                  type: items[i],
                                  value: cache[items[i]],
                                  active: params[i].isFront,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ---------------- Device bar (chips) ---------------- */

class _DeviceBar extends StatelessWidget {
  const _DeviceBar({required this.devices});
  final List<ConnectedDevice> devices;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      color: cs.surface,
      height: 52,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: devices.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final d = devices[i];
          final bool online = d.online;
          final Color accent = online ? Colors.green : Colors.red; // << green/red
          final String statusText = online ? 'Connected' : 'Not connected';

          return InkWell(
            onTap: () {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text('${d.name} • $statusText')));
            },
            borderRadius: BorderRadius.circular(22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.10),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: accent, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.memory_rounded, size: 18, color: accent),
                  const SizedBox(width: 8),
                  Text(
                    d.name,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: cs.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 10),
                  // status dot + text
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                  ),
                  Text(
                    statusText,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/* ---------------- Visual helpers ---------------- */

Color accentOf(SensorType t) => switch (t) {
  SensorType.ph => const Color(0xFF1E88E5), // blue
  SensorType.ec => const Color(0xFF7E57C2), // purple
  SensorType.dox => const Color(0xFF2E7D32), // green
};

IconData iconOf(SensorType t) => switch (t) {
  SensorType.ph => Icons.science_outlined,
  SensorType.ec => Icons.water_drop_outlined,
  SensorType.dox => Icons.bubble_chart_outlined,
};

String unitOf(SensorType t) => switch (t) {
  SensorType.ph => '',
  SensorType.ec => 'mS/cm',
  SensorType.dox => 'mg/L',
};

/* ---------------- Sensor Card ---------------- */

class SensorCard extends StatelessWidget {
  const SensorCard({
    super.key,
    required this.width,
    required this.height,
    required this.type,
    required this.value,
    required this.active,
  });

  final double width, height;
  final SensorType type;
  final double? value;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(type);
    final cs = Theme.of(context).colorScheme;

    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: [accent.withOpacity(0.12), cs.surfaceVariant.withOpacity(0.08)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(1.2),
          child: Material(
            color: cs.background,
            elevation: active ? 10 : 3,
            shadowColor: accent.withOpacity(0.35),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: active ? accent.withOpacity(0.35) : cs.outlineVariant,
                  width: active ? 1.2 : 1.0,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.all(8),
                        child: Icon(iconOf(type), color: accent, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        label(type),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(
                            color: cs.onBackground.withOpacity(0.72),
                            letterSpacing: 0.2),
                      ),
                      const Spacer(),
                      _LivePill(active: active, color: accent),
                    ],
                  ),

                  const Spacer(),

                  // Value
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        value == null ? '--' : value!.toStringAsFixed(3),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.displayLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onBackground.withOpacity(0.92),
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          unitOf(type),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: cs.onBackground.withOpacity(0.6),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const Spacer(),

                  // Footer
                  Row(
                    children: [
                      Icon(Icons.touch_app_outlined,
                          size: 16, color: cs.onBackground.withOpacity(0.45)),
                      const SizedBox(width: 6),
                      Text(
                        active ? 'Tap to open details' : 'Tap to focus',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(color: cs.onBackground.withOpacity(0.6)),
                      ),
                      const Spacer(),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LivePill extends StatelessWidget {
  const _LivePill({required this.active, required this.color});
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: active ? color.withOpacity(0.12) : cs.surfaceVariant,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
            color: active ? color.withOpacity(0.45) : cs.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 6),
            decoration:
            BoxDecoration(color: active ? color : cs.outline, shape: BoxShape.circle),
          ),
          Text(
            active ? 'LIVE' : 'IDLE',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: active ? _darken(color, .1) : cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

/* tiny color util */
Color _darken(Color c, [double amount = .1]) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
}

/* layout params */
class _CardParams {
  const _CardParams(this.dx, this.top, this.scale, this.opacity, this.z, this.isFront);
  final double dx, top, scale, opacity;
  final int z;
  final bool isFront;
}
