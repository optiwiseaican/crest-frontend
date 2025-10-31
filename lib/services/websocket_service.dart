import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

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
      _ch!.stream.listen(
            (e) {
          connected.value = true;
          final data = e is String ? jsonDecode(e) : e;
          if (data is Map) _bus.add(Map<String, dynamic>.from(data));
        },
        onError: (_) {
          connected.value = false;
          _retry();
        },
        onDone: () {
          connected.value = false;
          _retry();
        },
      );
    } catch (_) {
      connected.value = false;
      _retry();
    }
  }

  void _retry() => Future.delayed(const Duration(seconds: 2), () {
    if (!_bus.isClosed) connect();
  });

  void dispose() {
    try {
      _ch?.sink.close();
    } catch (_) {}
    _ch = null;
  }
}
