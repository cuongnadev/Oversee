import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/constants/api_constants.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Injectable realtime WebSocket client interface for chat events.
abstract class ChatSocketClient {
  Stream<Map<String, dynamic>> get events;
  Future<void> connect(Future<String?> Function() tokenProvider);
  void disconnect();
  void dispose();
}

final AutoDisposeProvider<ChatSocketClient> chatSocketClientProvider =
    Provider.autoDispose<ChatSocketClient>((ref) {
  final client = WebSocketChatClient();
  ref.onDispose(client.dispose);
  return client;
});

class WebSocketChatClient implements ChatSocketClient {
  final StreamController<Map<String, dynamic>> _controller =
      StreamController<Map<String, dynamic>>.broadcast();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  Future<String?> Function()? _tokenProvider;
  int _retryAttempt = 0;
  bool _disposed = false;
  bool _manualDisconnect = false;

  @override
  Stream<Map<String, dynamic>> get events => _controller.stream;

  Uri _buildWsUri(String token) {
    final base = Uri.parse(ApiConstants.baseUrl);
    final wsScheme = base.scheme == 'https' ? 'wss' : 'ws';
    final normalizedPath = base.path.endsWith('/')
        ? '${base.path}chat/ws'
        : '${base.path}/chat/ws';
    return base.replace(
      scheme: wsScheme,
      path: normalizedPath,
      queryParameters: {'token': token},
    );
  }

  @override
  Future<void> connect(Future<String?> Function() tokenProvider) async {
    if (_disposed) return;
    _manualDisconnect = false;
    _tokenProvider = tokenProvider;
    final token = await tokenProvider();
    if (_disposed || _manualDisconnect || token == null || token.trim().isEmpty) {
      return;
    }
    _cleanupChannel();

    try {
      final uri = _buildWsUri(token);
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      _subscription = channel.stream.listen(
        (raw) {
          _retryAttempt = 0;
          if (raw is String) {
            try {
              final decoded = jsonDecode(raw);
              if (decoded is Map<String, dynamic> && !_controller.isClosed) {
                _controller.add(decoded);
              }
            } catch (_) {
              // Ignore malformed frames
            }
          }
        },
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );

      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          _channel?.sink.add(jsonEncode({'event': 'ping'}));
        } catch (_) {
          // Handled by onDone/onError reconnect
        }
      });
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed || _manualDisconnect || _tokenProvider == null) return;
    _cleanupChannel();
    _retryAttempt = (_retryAttempt + 1).clamp(1, 5);
    final delaySeconds = 1 << (_retryAttempt - 1);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      if (!_disposed && !_manualDisconnect && _tokenProvider != null) {
        connect(_tokenProvider!);
      }
    });
  }

  void _cleanupChannel() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _subscription?.cancel();
    _subscription = null;
    try {
      _channel?.sink.close();
    } catch (_) {
      // Ignore already-closed sink
    }
    _channel = null;
  }

  @override
  void disconnect() {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _cleanupChannel();
  }

  @override
  void dispose() {
    _disposed = true;
    disconnect();
    if (!_controller.isClosed) {
      _controller.close();
    }
  }
}
