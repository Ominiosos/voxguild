import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../core/config.dart';

typedef ChannelEventHandler = void Function(
  String topic,
  String event,
  Map<String, dynamic> payload,
);

/// Resilient Phoenix Channels v2 WebSocket client with automatic
/// exponential-backoff reconnection and seamless topic re-subscription.
class RealtimeClient {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  String? _authToken;
  bool _manualDisconnect = false;
  int _reconnectAttempt = 0;
  int _refCounter = 0;
  bool _connected = false;

  final Map<String, String> _joinedTopics = {};
  final Map<String, Map<String, dynamic>> _topicPayloads = {};
  final ChannelEventHandler onEvent;

  RealtimeClient({required this.onEvent});

  bool get isConnected => _connected;

  void connect(String authToken) {
    _manualDisconnect = false;
    _authToken = authToken;
    _reconnectAttempt = 0;
    _openSocket();
  }

  void _openSocket() {
    final token = _authToken;
    if (_manualDisconnect || token == null || token.isEmpty) return;

    _teardownSocketOnly();

    final wsUri = Uri.parse(VoxConfig.wsBaseUrl).replace(queryParameters: {
      'token': token,
      'vsn': '2.0.0',
    });

    try {
      _channel = WebSocketChannel.connect(wsUri);
      _connected = true;
      _sub = _channel!.stream.listen(
        _onRawMessage,
        onError: (_) => _scheduleReconnect(),
        onDone: () => _scheduleReconnect(),
      );

      _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        _send(null, _nextRef(), 'phoenix', 'heartbeat', {});
      });

      for (final topic in _topicPayloads.keys.toList()) {
        final joinRef = _nextRef();
        _joinedTopics[topic] = joinRef;
        _send(joinRef, joinRef, topic, 'phx_join', _topicPayloads[topic] ?? const {});
      }
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _connected = false;
    _teardownSocketOnly();
    if (_manualDisconnect || _authToken == null) return;
    _reconnectTimer?.cancel();
    final delayMs = (1500 * (1 << _reconnectAttempt.clamp(0, 4))).clamp(1500, 15000);
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(milliseconds: delayMs), _openSocket);
  }

  void joinTopic(String topic, [Map<String, dynamic> payload = const {}]) {
    _topicPayloads[topic] = Map<String, dynamic>.from(payload);
    final joinRef = _nextRef();
    _joinedTopics[topic] = joinRef;
    _send(joinRef, joinRef, topic, 'phx_join', payload);
  }

  void leaveTopic(String topic) {
    _topicPayloads.remove(topic);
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

  void _send(
    String? joinRef,
    String ref,
    String topic,
    String event,
    Map<String, dynamic> payload,
  ) {
    if (_channel == null || !_connected) return;
    final frame = jsonEncode([joinRef, ref, topic, event, payload]);
    try {
      _channel!.sink.add(frame);
    } catch (_) {}
  }

  void _onRawMessage(dynamic raw) {
    _reconnectAttempt = 0;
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

  void _teardownSocketOnly() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    try {
      _sub?.cancel();
    } catch (_) {}
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _connected = false;
  }

  void disconnect() {
    _manualDisconnect = true;
    _authToken = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _joinedTopics.clear();
    _topicPayloads.clear();
    _teardownSocketOnly();
  }
}
