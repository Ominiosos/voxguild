import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../core/config.dart';

typedef ChannelEventHandler = void Function(String topic, String event, Map<String, dynamic> payload);

/// Minimal Phoenix Channels v2 WebSocket client for Elixir backend.
/// Wire format: [join_ref, ref, topic, event, payload]
class RealtimeClient {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeatTimer;
  int _refCounter = 0;
  bool _connected = false;
  final Map<String, String> _joinedTopics = {};
  final ChannelEventHandler onEvent;

  RealtimeClient({required this.onEvent});

  bool get isConnected => _connected;

  void connect(String authToken) {
    disconnect();
    final wsUri = Uri.parse(VoxConfig.wsBaseUrl).replace(queryParameters: {
      'token': authToken,
      'vsn': '2.0.0',
    });

    try {
      _channel = WebSocketChannel.connect(wsUri);
      _connected = true;
      _sub = _channel!.stream.listen(
        _onRawMessage,
        onError: (_) => _connected = false,
        onDone: () => _connected = false,
      );

      _heartbeatTimer = Timer.periodic(const Duration(seconds: 28), (_) {
        _send(null, _nextRef(), 'phoenix', 'heartbeat', {});
      });

      for (final topic in _joinedTopics.keys.toList()) {
        joinTopic(topic);
      }
    } catch (_) {
      _connected = false;
    }
  }

  void joinTopic(String topic, [Map<String, dynamic> payload = const {}]) {
    final joinRef = _nextRef();
    _joinedTopics[topic] = joinRef;
    _send(joinRef, joinRef, topic, 'phx_join', payload);
  }

  void leaveTopic(String topic) {
    final joinRef = _joinedTopics.remove(topic);
    if (joinRef != null) {
      _send(joinRef, _nextRef(), topic, 'phx_leave', {});
    }
  }

  void push(String topic, String event, Map<String, dynamic> payload) {
    final joinRef = _joinedTopics[topic];
    if (joinRef == null) return;
    _send(joinRef, _nextRef(), topic, event, payload);
  }

  void _send(String? joinRef, String ref, String topic, String event, Map<String, dynamic> payload) {
    if (_channel == null || !_connected) return;
    final frame = jsonEncode([joinRef, ref, topic, event, payload]);
    try {
      _channel!.sink.add(frame);
    } catch (_) {}
  }

  void _onRawMessage(dynamic raw) {
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is List && decoded.length >= 5) {
        final topic = decoded[2].toString();
        final event = decoded[3].toString();
        final payload = decoded[4] is Map<String, dynamic>
            ? decoded[4] as Map<String, dynamic>
            : <String, dynamic>{};
        if (event == 'phx_reply' || topic == 'phoenix') return;
        onEvent(topic, event, payload);
      }
    } catch (_) {}
  }

  String _nextRef() => (++_refCounter).toString();

  void disconnect() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _sub?.cancel();
    _sub = null;
    _channel?.sink.close();
    _channel = null;
    _connected = false;
  }
}
