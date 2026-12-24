import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/constants.dart';
import '../utils/app_log.dart';
import 'api_client.dart';
import 'auth_service.dart';

/// The app's single live-data connection.
///
/// `AuthService` starts it after login and stops it on logout, so screens only
/// listen to [stream] / [alerts] / [connected] and never create or dispose it.
///
/// * authenticates with `?token=<access token>`
/// * reconnects with exponential backoff (1 s doubling up to 30 s)
/// * marks the link as down and reconnects when no frame arrives for
///   [staleAfter]
/// * close code 4401 means the session is over: no reconnect, the user is
///   sent to the login screen
class WSService {
  WSService._();

  /// The singleton.
  static final WSService I = WSService._();

  /// Kept so `WSService(url)` call sites keep compiling; always returns [I].
  factory WSService([String? ignoredUrl]) => I;

  static const int unauthorizedCloseCode = 4401;
  static const Duration staleAfter = Duration(seconds: 10);
  static const Duration _maxBackoff = Duration(seconds: 30);

  final _bus = StreamController<Map<String, dynamic>>.broadcast();
  final _alertBus = StreamController<Map<String, dynamic>>.broadcast();

  /// Sensor/status frames (the periodic payload with a `sensors` map).
  Stream<Map<String, dynamic>> get stream => _bus.stream;

  /// Event frames: `{type: 'alert_created' | 'alert_resolved' | ..., data, timestamp}`.
  Stream<Map<String, dynamic>> get alerts => _alertBus.stream;

  /// True while frames are arriving.
  final ValueNotifier<bool> connected = ValueNotifier(false);

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  Timer? _watchdog;
  DateTime? _lastFrameAt;
  int _attempt = 0;
  int _generation = 0;
  bool _running = false;

  bool get isRunning => _running;

  /// Opens the connection if it is not already running. Safe to call repeatedly.
  void start() {
    if (_running) return;
    if (!AuthService.isAuthenticated) return;
    _running = true;
    _attempt = 0;
    _open();
    _watchdog = Timer.periodic(const Duration(seconds: 5), (_) => _checkStale());
  }

  /// Alias of [start] for existing call sites.
  void connect() => start();

  /// Closes the connection and stops reconnecting. The streams stay usable so
  /// the service can be started again after the next login.
  void stop() {
    _running = false;
    _generation++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _watchdog?.cancel();
    _watchdog = null;
    _closeChannel();
    connected.value = false;
  }

  /// Alias of [stop].
  void dispose() => stop();

  void _open() {
    if (!_running) return;
    final token = ApiClient.authToken;
    if (token == null || token.isEmpty) {
      stop();
      return;
    }

    _closeChannel();
    final generation = ++_generation;

    try {
      final channel = WebSocketChannel.connect(AppConstants.wsUri(token: token));
      _channel = channel;
      _lastFrameAt = DateTime.now();

      // Connection failures surface here as well as on the stream; handling
      // them in one place (the stream callbacks) keeps a single retry path.
      channel.ready.catchError((Object _) {});

      _subscription = channel.stream.listen(
        (frame) {
          if (generation != _generation) return;
          _onFrame(frame);
        },
        onError: (Object error) {
          if (generation != _generation) return;
          AppLog.w('Live data connection error', error.runtimeType);
          _onClosed(channel);
        },
        onDone: () {
          if (generation != _generation) return;
          _onClosed(channel);
        },
        cancelOnError: true,
      );
    } catch (e) {
      AppLog.w('Live data connection could not be opened', e.runtimeType);
      _scheduleReconnect();
    }
  }

  void _onFrame(dynamic frame) {
    _lastFrameAt = DateTime.now();
    _attempt = 0;
    if (!connected.value) connected.value = true;

    if (frame is! String) return;
    dynamic decoded;
    try {
      decoded = jsonDecode(frame);
    } catch (_) {
      AppLog.w('Ignored a malformed live data frame');
      return;
    }
    if (decoded is! Map) return;

    final data = Map<String, dynamic>.from(decoded);
    final type = data['type'];
    if (type is String && !data.containsKey('sensors')) {
      if (!_alertBus.isClosed) _alertBus.add(data);
    } else {
      if (!_bus.isClosed) _bus.add(data);
    }
  }

  void _onClosed(WebSocketChannel channel) {
    final closeCode = channel.closeCode;
    connected.value = false;
    _subscription = null;
    _channel = null;

    if (closeCode == unauthorizedCloseCode) {
      _running = false;
      AuthService.handleSessionEnded();
      return;
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_running || _reconnectTimer != null) return;
    final seconds = 1 << (_attempt < 5 ? _attempt : 5); // 1, 2, 4, 8, 16, 32
    final delay = Duration(seconds: seconds) > _maxBackoff ? _maxBackoff : Duration(seconds: seconds);
    _attempt++;
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      _open();
    });
  }

  void _checkStale() {
    if (!_running || _reconnectTimer != null) return;
    final last = _lastFrameAt;
    if (last == null) return;
    if (DateTime.now().difference(last) > staleAfter) {
      AppLog.w('Live data went quiet; reconnecting');
      connected.value = false;
      _generation++; // ignore callbacks from the stale channel
      _closeChannel();
      _scheduleReconnect();
    }
  }

  void _closeChannel() {
    _subscription?.cancel();
    _subscription = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }
}
