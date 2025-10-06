import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/io.dart';

enum SignalingState { disconnected, connecting, connected, error }

class SignalingService {
  WebSocketChannel? _channel;
  HttpServer? _server;
  WebSocket? _hostSocket;
  final Map<String, WebSocket> _participants = {};

  final StreamController<Map<String, dynamic>> _messageController =
  StreamController.broadcast();
  final StreamController<SignalingState> _stateController =
  StreamController.broadcast();

  Stream<Map<String, dynamic>> get messageStream => _messageController.stream;
  Stream<SignalingState> get stateStream => _stateController.stream;

  SignalingState _currentState = SignalingState.disconnected;
  SignalingState get currentState => _currentState;

  // Start WebSocket server (for host)
  Future<int> startServer() async {
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      final port = _server!.port;

      _server!.listen((HttpRequest request) {
        if (WebSocketTransformer.isUpgradeRequest(request)) {
          WebSocketTransformer.upgrade(request).then((WebSocket websocket) {
            final participantId = DateTime.now().millisecondsSinceEpoch.toString();
            _participants[participantId] = websocket;

            print('Participant connected: $participantId');

            websocket.listen(
                  (data) {
                final message = jsonDecode(data);
                message['fromId'] = participantId;
                _handleMessage(message, websocket);
              },
              onDone: () {
                _participants.remove(participantId);
                print('Participant disconnected: $participantId');
              },
              onError: (error) {
                _participants.remove(participantId);
                print('Participant error: $error');
              },
            );
          });
        }
      });

      _updateState(SignalingState.connected);
      print('Signaling server started on port $port');
      return port;
    } catch (e) {
      _updateState(SignalingState.error);
      print('Failed to start signaling server: $e');
      rethrow;
    }
  }

  // Connect to WebSocket server (for participant)
  Future<void> connectToServer(String serverUrl) async {
    try {
      _updateState(SignalingState.connecting);
      _channel = IOWebSocketChannel.connect(serverUrl);

      _channel!.stream.listen(
            (data) {
          final message = jsonDecode(data);
          _messageController.add(message);
        },
        onDone: () {
          _updateState(SignalingState.disconnected);
        },
        onError: (error) {
          _updateState(SignalingState.error);
        },
      );

      _updateState(SignalingState.connected);
      print('Connected to signaling server');
    } catch (e) {
      _updateState(SignalingState.error);
      print('Failed to connect to signaling server: $e');
      rethrow;
    }
  }

  void _handleMessage(Map<String, dynamic> message, WebSocket sender) {
    final type = message['type'];

    switch (type) {
      case 'offer':
      case 'answer':
      case 'ice-candidate':
      // Forward WebRTC signaling messages
        _broadcastToOthers(message, sender);
        _messageController.add(message);
        break;

      case 'join-request':
        _handleJoinRequest(message, sender);
        break;

      default:
        _messageController.add(message);
    }
  }

  void _handleJoinRequest(Map<String, dynamic> message, WebSocket sender) {
    // Send response to joining participant
    sender.add(jsonEncode({
      'type': 'join-response',
      'success': true,
      'message': 'Welcome to the party!'
    }));
  }

  void _broadcastToOthers(Map<String, dynamic> message, WebSocket sender) {
    for (final socket in _participants.values) {
      if (socket != sender) {
        socket.add(jsonEncode(message));
      }
    }
  }

  void sendMessage(Map<String, dynamic> message) {
    if (_channel != null && _currentState == SignalingState.connected) {
      _channel!.sink.add(jsonEncode(message));
    } else if (_participants.isNotEmpty) {
      // Broadcast to all participants (host mode)
      for (final socket in _participants.values) {
        socket.add(jsonEncode(message));
      }
    }
  }

  void _updateState(SignalingState newState) {
    _currentState = newState;
    _stateController.add(newState);
  }

  void dispose() {
    _channel?.sink.close();
    _server?.close();
    _participants.clear();
    _messageController.close();
    _stateController.close();
  }
}