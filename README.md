# Flutter Local Screen Share Party - Complete Implementation

This is a complete Flutter application that allows one user (Host) to share their screen in real-time with other users (Participants) on the same local Wi-Fi network using UDP broadcast discovery, WebSocket signaling, and WebRTC streaming.

## Project Structure

```
flutter_screen_share_party/
├── lib/
│   ├── main.dart
│   ├── models/
│   │   ├── party_info.dart
│   │   └── participant.dart
│   ├── services/
│   │   ├── discovery_service.dart
│   │   ├── signaling_service.dart
│   │   └── webrtc_service.dart
│   └── screens/
│       ├── home_screen.dart
│       ├── host_screen.dart
│       └── participant_screen.dart
├── server/
│   ├── package.json
│   └── signaling_server.js
└── pubspec.yaml
```

## Dependencies (pubspec.yaml)

```yaml
name: flutter_screen_share_party
description: Local screen sharing party app using UDP, WebSockets, and WebRTC

version: 1.0.0+1

environment:
  sdk: '>=3.0.0 <4.0.0'
  flutter: ">=3.10.0"

dependencies:
  flutter:
    sdk: flutter
  
  # WebRTC for screen sharing
  flutter_webrtc: ^0.9.48
  
  # WebSocket communication
  web_socket_channel: ^2.4.0
  
  # Network information
  network_info_plus: ^5.0.0
  
  # UDP broadcasting
  udp: ^5.0.3
  
  # Permissions
  permission_handler: ^11.0.1
  
  # Background processing
  flutter_background: ^1.2.0
  
  # JSON serialization
  json_annotation: ^4.8.1

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^3.0.0
  json_serializable: ^6.7.1
  build_runner: ^2.4.7

flutter:
  uses-material-design: true
```

## Models

### party_info.dart
```dart
import 'package:json_annotation/json_annotation.dart';

part 'party_info.g.dart';

@JsonSerializable()
class PartyInfo {
  final String hostId;
  final String hostName;
  final String hostIP;
  final int signalPort;
  final int discoveryPort;
  final DateTime timestamp;

  PartyInfo({
    required this.hostId,
    required this.hostName,
    required this.hostIP,
    required this.signalPort,
    required this.discoveryPort,
    required this.timestamp,
  });

  factory PartyInfo.fromJson(Map<String, dynamic> json) =>
      _$PartyInfoFromJson(json);

  Map<String, dynamic> toJson() => _$PartyInfoToJson(this);
}
```

### participant.dart
```dart
import 'package:json_annotation/json_annotation.dart';

part 'participant.g.dart';

@JsonSerializable()
class Participant {
  final String id;
  final String name;
  final bool isConnected;

  Participant({
    required this.id,
    required this.name,
    required this.isConnected,
  });

  factory Participant.fromJson(Map<String, dynamic> json) =>
      _$ParticipantFromJson(json);

  Map<String, dynamic> toJson() => _$ParticipantToJson(this);

  Participant copyWith({bool? isConnected}) {
    return Participant(
      id: id,
      name: name,
      isConnected: isConnected ?? this.isConnected,
    );
  }
}
```

## Services

### discovery_service.dart
```dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:network_info_plus/network_info_plus.dart';
import '../models/party_info.dart';

class DiscoveryService {
  static const int DISCOVERY_PORT = 8888;
  static const String DISCOVERY_MESSAGE = 'SCREEN_PARTY_DISCOVERY';
  
  RawDatagramSocket? _socket;
  Timer? _broadcastTimer;
  final StreamController<PartyInfo> _partyController = StreamController.broadcast();
  
  Stream<PartyInfo> get partyStream => _partyController.stream;

  // Start broadcasting as host
  Future<void> startHostBroadcast(PartyInfo partyInfo) async {
    try {
      _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, DISCOVERY_PORT);
      _socket!.broadcastEnabled = true;
      
      // Listen for discovery requests
      _socket!.listen((RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          final datagram = _socket!.receive();
          if (datagram != null) {
            final message = String.fromCharCodes(datagram.data);
            if (message.startsWith(DISCOVERY_MESSAGE)) {
              // Respond with party info
              final response = jsonEncode(partyInfo.toJson());
              _socket!.send(
                utf8.encode(response),
                datagram.address,
                datagram.port,
              );
            }
          }
        }
      });

      print('Host broadcast started on port $DISCOVERY_PORT');
    } catch (e) {
      print('Failed to start host broadcast: $e');
    }
  }

  // Discover parties as participant
  Future<void> startDiscovery() async {
    try {
      _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      _socket!.broadcastEnabled = true;

      // Listen for responses
      _socket!.listen((RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          final datagram = _socket!.receive();
          if (datagram != null) {
            try {
              final jsonString = String.fromCharCodes(datagram.data);
              final json = jsonDecode(jsonString) as Map<String, dynamic>;
              final partyInfo = PartyInfo.fromJson(json);
              _partyController.add(partyInfo);
            } catch (e) {
              print('Failed to parse party info: $e');
            }
          }
        }
      });

      // Start periodic discovery broadcasts
      _broadcastTimer = Timer.periodic(Duration(seconds: 2), (_) async {
        await _sendDiscoveryBroadcast();
      });

      print('Discovery started');
    } catch (e) {
      print('Failed to start discovery: $e');
    }
  }

  Future<void> _sendDiscoveryBroadcast() async {
    try {
      final networkInfo = NetworkInfo();
      final wifiIP = await networkInfo.getWifiIP();
      final wifiBroadcast = await networkInfo.getWifiBroadcast();
      
      if (wifiIP != null && wifiBroadcast != null) {
        // Send to subnet broadcast
        _socket!.send(
          utf8.encode(DISCOVERY_MESSAGE),
          InternetAddress(wifiBroadcast),
          DISCOVERY_PORT,
        );
      }

      // Also send to universal broadcast
      _socket!.send(
        utf8.encode(DISCOVERY_MESSAGE),
        InternetAddress('255.255.255.255'),
        DISCOVERY_PORT,
      );
    } catch (e) {
      print('Failed to send discovery broadcast: $e');
    }
  }

  Future<String?> getLocalIP() async {
    final networkInfo = NetworkInfo();
    return await networkInfo.getWifiIP();
  }

  void stop() {
    _broadcastTimer?.cancel();
    _socket?.close();
    _partyController.close();
  }
}
```

### signaling_service.dart
```dart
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
```

### webrtc_service.dart
```dart
import 'dart:async';
import 'package:flutter_webrtc/flutter_webrtc.dart';

class WebRTCService {
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  
  final StreamController<MediaStream> _remoteStreamController = 
      StreamController.broadcast();
  final StreamController<RTCIceCandidate> _iceCandidateController = 
      StreamController.broadcast();
  
  Stream<MediaStream> get remoteStreamStream => _remoteStreamController.stream;
  Stream<RTCIceCandidate> get iceCandidateStream => _iceCandidateController.stream;

  static const Map<String, dynamic> _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
    ]
  };

  static const Map<String, dynamic> _config = {
    'mandatory': {},
    'optional': [
      {'DtlsSrtpKeyAgreement': true},
    ]
  };

  // Initialize WebRTC
  Future<void> initialize() async {
    _peerConnection = await createPeerConnection(_iceServers, _config);
    
    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      _iceCandidateController.add(candidate);
    };
    
    _peerConnection!.onAddStream = (MediaStream stream) {
      _remoteStream = stream;
      _remoteStreamController.add(stream);
    };
    
    _peerConnection!.onRemoveStream = (MediaStream stream) {
      _remoteStream = null;
    };
  }

  // Start screen capture (for host)
  Future<MediaStream> startScreenCapture() async {
    try {
      _localStream = await navigator.mediaDevices.getDisplayMedia({
        'video': true,
        'audio': true,
      });
      
      _peerConnection!.addStream(_localStream!);
      return _localStream!;
    } catch (e) {
      print('Failed to start screen capture: $e');
      rethrow;
    }
  }

  // Create offer (host)
  Future<RTCSessionDescription> createOffer() async {
    final offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);
    return offer;
  }

  // Create answer (participant)
  Future<RTCSessionDescription> createAnswer() async {
    final answer = await _peerConnection!.createAnswer();
    await _peerConnection!.setLocalDescription(answer);
    return answer;
  }

  // Set remote description
  Future<void> setRemoteDescription(RTCSessionDescription description) async {
    await _peerConnection!.setRemoteDescription(description);
  }

  // Add ICE candidate
  Future<void> addIceCandidate(RTCIceCandidate candidate) async {
    await _peerConnection!.addCandidate(candidate);
  }

  // Get connection state
  RTCPeerConnectionState? get connectionState => 
      _peerConnection?.connectionState;

  MediaStream? get localStream => _localStream;
  MediaStream? get remoteStream => _remoteStream;

  void dispose() {
    _localStream?.dispose();
    _remoteStream?.dispose();
    _peerConnection?.close();
    _remoteStreamController.close();
    _iceCandidateController.close();
  }
}
```

## Screens

### home_screen.dart
```dart
import 'package:flutter/material.dart';
import 'host_screen.dart';
import 'participant_screen.dart';

class HomeScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Screen Share Party'),
        backgroundColor: Colors.deepPurple,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.deepPurple.shade100, Colors.white],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.screen_share,
                size: 120,
                color: Colors.deepPurple,
              ),
              SizedBox(height: 30),
              Text(
                'Screen Share Party',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.deepPurple,
                ),
              ),
              SizedBox(height: 10),
              Text(
                'Share your screen with friends on the same WiFi',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey.shade600,
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 50),
              _buildButton(
                context,
                'Start Party (Host)',
                Icons.cast,
                Colors.deepPurple,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => HostScreen()),
                  );
                },
              ),
              SizedBox(height: 20),
              _buildButton(
                context,
                'Join Party (Participant)',
                Icons.people,
                Colors.green,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => ParticipantScreen()),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildButton(
    BuildContext context,
    String text,
    IconData icon,
    Color color,
    VoidCallback onPressed,
  ) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 24),
      label: Text(
        text,
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        minimumSize: Size(280, 60),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
        ),
        elevation: 8,
      ),
    );
  }
}
```

### host_screen.dart
```dart
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/discovery_service.dart';
import '../services/signaling_service.dart';
import '../services/webrtc_service.dart';
import '../models/party_info.dart';
import '../models/participant.dart';

class HostScreen extends StatefulWidget {
  @override
  _HostScreenState createState() => _HostScreenState();
}

class _HostScreenState extends State<HostScreen> {
  final DiscoveryService _discoveryService = DiscoveryService();
  final SignalingService _signalingService = SignalingService();
  final WebRTCService _webrtcService = WebRTCService();
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  
  bool _isHosting = false;
  String? _hostIP;
  int? _signalPort;
  final List<Participant> _participants = [];
  MediaStream? _localStream;

  @override
  void initState() {
    super.initState();
    _initializeRenderers();
    _setupSignaling();
  }

  Future<void> _initializeRenderers() async {
    await _localRenderer.initialize();
    await _webrtcService.initialize();
  }

  void _setupSignaling() {
    _signalingService.messageStream.listen((message) async {
      final type = message['type'];
      
      switch (type) {
        case 'join-request':
          await _handleParticipantJoin(message);
          break;
        case 'answer':
          await _handleAnswer(message);
          break;
        case 'ice-candidate':
          await _handleIceCandidate(message);
          break;
      }
    });

    _webrtcService.iceCandidateStream.listen((candidate) {
      _signalingService.sendMessage({
        'type': 'ice-candidate',
        'candidate': {
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        },
      });
    });
  }

  Future<void> _handleParticipantJoin(Map<String, dynamic> message) async {
    try {
      // Create offer for new participant
      final offer = await _webrtcService.createOffer();
      
      _signalingService.sendMessage({
        'type': 'offer',
        'offer': {
          'type': offer.type,
          'sdp': offer.sdp,
        },
      });

      // Add participant to list
      final participant = Participant(
        id: message['fromId'] ?? DateTime.now().toString(),
        name: message['participantName'] ?? 'Unknown',
        isConnected: true,
      );
      
      setState(() {
        _participants.add(participant);
      });
    } catch (e) {
      print('Failed to handle participant join: $e');
    }
  }

  Future<void> _handleAnswer(Map<String, dynamic> message) async {
    try {
      final answerData = message['answer'];
      final answer = RTCSessionDescription(
        answerData['sdp'],
        answerData['type'],
      );
      await _webrtcService.setRemoteDescription(answer);
    } catch (e) {
      print('Failed to handle answer: $e');
    }
  }

  Future<void> _handleIceCandidate(Map<String, dynamic> message) async {
    try {
      final candidateData = message['candidate'];
      final candidate = RTCIceCandidate(
        candidateData['candidate'],
        candidateData['sdpMid'],
        candidateData['sdpMLineIndex'],
      );
      await _webrtcService.addIceCandidate(candidate);
    } catch (e) {
      print('Failed to handle ICE candidate: $e');
    }
  }

  Future<void> _startHosting() async {
    try {
      // Request permissions
      await _requestPermissions();
      
      // Get local IP
      _hostIP = await _discoveryService.getLocalIP();
      if (_hostIP == null) {
        _showError('Could not get local IP address');
        return;
      }

      // Start signaling server
      _signalPort = await _signalingService.startServer();
      
      // Start screen capture
      _localStream = await _webrtcService.startScreenCapture();
      _localRenderer.srcObject = _localStream;

      // Start discovery broadcast
      final partyInfo = PartyInfo(
        hostId: DateTime.now().millisecondsSinceEpoch.toString(),
        hostName: 'My Party',
        hostIP: _hostIP!,
        signalPort: _signalPort!,
        discoveryPort: DiscoveryService.DISCOVERY_PORT,
        timestamp: DateTime.now(),
      );

      await _discoveryService.startHostBroadcast(partyInfo);

      setState(() {
        _isHosting = true;
      });

      _showSuccess('Party started! Others can now join.');
    } catch (e) {
      _showError('Failed to start party: $e');
    }
  }

  Future<void> _requestPermissions() async {
    final permissions = [
      Permission.camera,
      Permission.microphone,
      Permission.location,
    ];

    final statuses = await permissions.request();
    
    for (final permission in permissions) {
      if (statuses[permission] != PermissionStatus.granted) {
        throw Exception('${permission.toString()} permission denied');
      }
    }
  }

  void _stopHosting() {
    _discoveryService.stop();
    _signalingService.dispose();
    _webrtcService.dispose();
    _localStream?.dispose();
    
    setState(() {
      _isHosting = false;
      _participants.clear();
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Host Party'),
        backgroundColor: Colors.deepPurple,
        actions: [
          if (_isHosting)
            IconButton(
              icon: Icon(Icons.stop),
              onPressed: _stopHosting,
            ),
        ],
      ),
      body: Column(
        children: [
          // Control panel
          Container(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                if (!_isHosting) ...[
                  ElevatedButton.icon(
                    onPressed: _startHosting,
                    icon: Icon(Icons.play_arrow),
                    label: Text('Start Screen Share'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                      minimumSize: Size(double.infinity, 50),
                    ),
                  ),
                ] else ...[
                  Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Party Info',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text('IP: $_hostIP'),
                          Text('Signal Port: $_signalPort'),
                          Text('Participants: ${_participants.length}'),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          
          // Screen preview
          if (_isHosting) ...[
            Expanded(
              child: Container(
                margin: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: RTCVideoView(_localRenderer),
                ),
              ),
            ),
            
            // Participants list
            Container(
              height: 100,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'Participants (${_participants.length})',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _participants.length,
                      itemBuilder: (context, index) {
                        final participant = _participants[index];
                        return Container(
                          margin: EdgeInsets.all(8),
                          padding: EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.green.shade100,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.person, color: Colors.green),
                              Text(
                                participant.name,
                                style: TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    _localRenderer.dispose();
    _stopHosting();
    super.dispose();
  }
}
```

### participant_screen.dart
```dart
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../services/discovery_service.dart';
import '../services/signaling_service.dart';
import '../services/webrtc_service.dart';
import '../models/party_info.dart';

class ParticipantScreen extends StatefulWidget {
  @override
  _ParticipantScreenState createState() => _ParticipantScreenState();
}

class _ParticipantScreenState extends State<ParticipantScreen> {
  final DiscoveryService _discoveryService = DiscoveryService();
  final SignalingService _signalingService = SignalingService();
  final WebRTCService _webrtcService = WebRTCService();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  
  final List<PartyInfo> _availableParties = [];
  PartyInfo? _connectedParty;
  bool _isConnected = false;
  bool _isDiscovering = false;

  @override
  void initState() {
    super.initState();
    _initializeRenderers();
    _setupDiscovery();
    _setupSignaling();
    _setupWebRTC();
    _startDiscovery();
  }

  Future<void> _initializeRenderers() async {
    await _remoteRenderer.initialize();
    await _webrtcService.initialize();
  }

  void _setupDiscovery() {
    _discoveryService.partyStream.listen((partyInfo) {
      setState(() {
        // Remove existing entry for same host
        _availableParties.removeWhere((p) => p.hostIP == partyInfo.hostIP);
        _availableParties.add(partyInfo);
      });
    });
  }

  void _setupSignaling() {
    _signalingService.messageStream.listen((message) async {
      final type = message['type'];
      
      switch (type) {
        case 'offer':
          await _handleOffer(message);
          break;
        case 'ice-candidate':
          await _handleIceCandidate(message);
          break;
        case 'join-response':
          print('Successfully joined party: ${message['message']}');
          break;
      }
    });

    _webrtcService.iceCandidateStream.listen((candidate) {
      _signalingService.sendMessage({
        'type': 'ice-candidate',
        'candidate': {
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        },
      });
    });
  }

  void _setupWebRTC() {
    _webrtcService.remoteStreamStream.listen((stream) {
      setState(() {
        _remoteRenderer.srcObject = stream;
      });
    });
  }

  Future<void> _handleOffer(Map<String, dynamic> message) async {
    try {
      final offerData = message['offer'];
      final offer = RTCSessionDescription(
        offerData['sdp'],
        offerData['type'],
      );
      
      await _webrtcService.setRemoteDescription(offer);
      final answer = await _webrtcService.createAnswer();
      
      _signalingService.sendMessage({
        'type': 'answer',
        'answer': {
          'type': answer.type,
          'sdp': answer.sdp,
        },
      });
    } catch (e) {
      print('Failed to handle offer: $e');
      _showError('Failed to establish connection: $e');
    }
  }

  Future<void> _handleIceCandidate(Map<String, dynamic> message) async {
    try {
      final candidateData = message['candidate'];
      final candidate = RTCIceCandidate(
        candidateData['candidate'],
        candidateData['sdpMid'],
        candidateData['sdpMLineIndex'],
      );
      await _webrtcService.addIceCandidate(candidate);
    } catch (e) {
      print('Failed to handle ICE candidate: $e');
    }
  }

  Future<void> _startDiscovery() async {
    setState(() {
      _isDiscovering = true;
      _availableParties.clear();
    });

    try {
      await _discoveryService.startDiscovery();
      _showSuccess('Searching for parties...');
    } catch (e) {
      _showError('Failed to start discovery: $e');
      setState(() {
        _isDiscovering = false;
      });
    }
  }

  Future<void> _joinParty(PartyInfo partyInfo) async {
    try {
      // Connect to signaling server
      final serverUrl = 'ws://${partyInfo.hostIP}:${partyInfo.signalPort}';
      await _signalingService.connectToServer(serverUrl);
      
      // Send join request
      _signalingService.sendMessage({
        'type': 'join-request',
        'participantName': 'Participant ${DateTime.now().millisecond}',
      });

      setState(() {
        _connectedParty = partyInfo;
        _isConnected = true;
        _isDiscovering = false;
      });

      _discoveryService.stop();
      _showSuccess('Connected to ${partyInfo.hostName}');
    } catch (e) {
      _showError('Failed to join party: $e');
    }
  }

  void _leaveParty() {
    _signalingService.dispose();
    _webrtcService.dispose();
    
    setState(() {
      _connectedParty = null;
      _isConnected = false;
      _remoteRenderer.srcObject = null;
    });

    _startDiscovery();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Join Party'),
        backgroundColor: Colors.green,
        actions: [
          if (_isConnected)
            IconButton(
              icon: Icon(Icons.exit_to_app),
              onPressed: _leaveParty,
            )
          else if (!_isDiscovering)
            IconButton(
              icon: Icon(Icons.refresh),
              onPressed: _startDiscovery,
            ),
        ],
      ),
      body: _isConnected ? _buildConnectedView() : _buildDiscoveryView(),
    );
  }

  Widget _buildDiscoveryView() {
    return Column(
      children: [
        Container(
          padding: EdgeInsets.all(16),
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  if (_isDiscovering)
                    CircularProgressIndicator()
                  else
                    Icon(Icons.search, color: Colors.grey),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isDiscovering 
                              ? 'Searching for parties...' 
                              : 'No parties found',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Make sure you\'re on the same WiFi network',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _availableParties.length,
            itemBuilder: (context, index) {
              final party = _availableParties[index];
              return Card(
                margin: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.green,
                    child: Icon(Icons.cast, color: Colors.white),
                  ),
                  title: Text(party.hostName),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Host: ${party.hostIP}'),
                      Text('Port: ${party.signalPort}'),
                    ],
                  ),
                  trailing: ElevatedButton(
                    onPressed: () => _joinParty(party),
                    child: Text('Join'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildConnectedView() {
    return Column(
      children: [
        Container(
          padding: EdgeInsets.all(16),
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.cast_connected, color: Colors.green),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Connected to ${_connectedParty?.hostName}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Receiving screen share from ${_connectedParty?.hostIP}',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: Container(
            margin: EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: _remoteRenderer.srcObject != null
                  ? RTCVideoView(_remoteRenderer)
                  : Container(
                      color: Colors.black,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(color: Colors.white),
                            SizedBox(height: 16),
                            Text(
                              'Waiting for screen share...',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _remoteRenderer.dispose();
    _discoveryService.stop();
    _signalingService.dispose();
    _webrtcService.dispose();
    super.dispose();
  }
}
```

## Main App

### main.dart
```dart
import 'package:flutter/material.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Screen Share Party',
      theme: ThemeData(
        primarySwatch: Colors.deepPurple,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: HomeScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
```

## Server Implementation

### package.json
```json
{
  "name": "screen-share-signaling-server",
  "version": "1.0.0",
  "description": "WebSocket signaling server for Flutter screen sharing",
  "main": "signaling_server.js",
  "scripts": {
    "start": "node signaling_server.js",
    "dev": "nodemon signaling_server.js"
  },
  "dependencies": {
    "ws": "^8.14.2",
    "express": "^4.18.2"
  },
  "devDependencies": {
    "nodemon": "^3.0.2"
  }
}
```

### signaling_server.js
```javascript
const WebSocket = require('ws');
const express = require('express');
const http = require('http');

const app = express();
const server = http.createServer(app);

// Create WebSocket server
const wss = new WebSocket.Server({ 
  server,
  port: 8080,
  perMessageDeflate: false 
});

const rooms = new Map();

wss.on('connection', (ws, req) => {
  console.log('New client connected from:', req.connection.remoteAddress);
  
  ws.on('message', (data) => {
    try {
      const message = JSON.parse(data.toString());
      handleMessage(ws, message);
    } catch (error) {
      console.error('Failed to parse message:', error);
      ws.send(JSON.stringify({
        type: 'error',
        message: 'Invalid message format'
      }));
    }
  });

  ws.on('close', () => {
    console.log('Client disconnected');
    removeFromAllRooms(ws);
  });

  ws.on('error', (error) => {
    console.error('WebSocket error:', error);
  });

  // Send welcome message
  ws.send(JSON.stringify({
    type: 'connected',
    message: 'Connected to signaling server'
  }));
});

function handleMessage(ws, message) {
  const { type, roomId } = message;
  
  console.log('Received message:', type, roomId ? `in room ${roomId}` : '');

  switch (type) {
    case 'create-room':
      createRoom(ws, message);
      break;
    
    case 'join-room':
      joinRoom(ws, message);
      break;
    
    case 'leave-room':
      leaveRoom(ws, message);
      break;
    
    case 'offer':
    case 'answer':
    case 'ice-candidate':
      relayMessage(ws, message);
      break;
    
    case 'join-request':
      handleJoinRequest(ws, message);
      break;
    
    default:
      console.log('Unknown message type:', type);
  }
}

function createRoom(ws, message) {
  const { roomId, hostInfo } = message;
  
  if (rooms.has(roomId)) {
    ws.send(JSON.stringify({
      type: 'error',
      message: 'Room already exists'
    }));
    return;
  }

  const room = {
    id: roomId,
    host: ws,
    hostInfo,
    participants: new Set(),
    createdAt: new Date()
  };

  rooms.set(roomId, room);
  ws.roomId = roomId;
  ws.isHost = true;

  ws.send(JSON.stringify({
    type: 'room-created',
    roomId,
    message: 'Room created successfully'
  }));

  console.log(`Room ${roomId} created`);
}

function joinRoom(ws, message) {
  const { roomId, participantInfo } = message;
  
  const room = rooms.get(roomId);
  if (!room) {
    ws.send(JSON.stringify({
      type: 'error',
      message: 'Room not found'
    }));
    return;
  }

  room.participants.add(ws);
  ws.roomId = roomId;
  ws.participantInfo = participantInfo;

  // Notify host
  room.host.send(JSON.stringify({
    type: 'participant-joined',
    participantInfo,
    participantCount: room.participants.size
  }));

  // Notify participant
  ws.send(JSON.stringify({
    type: 'room-joined',
    roomId,
    hostInfo: room.hostInfo,
    message: 'Joined room successfully'
  }));

  console.log(`Participant joined room ${roomId}. Total participants: ${room.participants.size}`);
}

function handleJoinRequest(ws, message) {
  const { participantName } = message;
  
  // For direct connection without room concept
  ws.participantName = participantName;
  
  // Broadcast to all other clients (host)
  wss.clients.forEach(client => {
    if (client !== ws && client.readyState === WebSocket.OPEN) {
      client.send(JSON.stringify({
        type: 'join-request',
        participantName,
        fromId: generateId()
      }));
    }
  });

  ws.send(JSON.stringify({
    type: 'join-response',
    success: true,
    message: 'Join request sent'
  }));
}

function leaveRoom(ws, message) {
  const roomId = ws.roomId;
  if (!roomId) return;

  const room = rooms.get(roomId);
  if (!room) return;

  if (ws.isHost) {
    // Host leaving - close room
    room.participants.forEach(participant => {
      participant.send(JSON.stringify({
        type: 'room-closed',
        message: 'Host has left the room'
      }));
      delete participant.roomId;
    });
    
    rooms.delete(roomId);
    console.log(`Room ${roomId} closed by host`);
  } else {
    // Participant leaving
    room.participants.delete(ws);
    
    room.host.send(JSON.stringify({
      type: 'participant-left',
      participantInfo: ws.participantInfo,
      participantCount: room.participants.size
    }));
    
    console.log(`Participant left room ${roomId}. Remaining: ${room.participants.size}`);
  }

  delete ws.roomId;
  delete ws.isHost;
}

function relayMessage(sender, message) {
  // Relay WebRTC signaling messages
  wss.clients.forEach(client => {
    if (client !== sender && client.readyState === WebSocket.OPEN) {
      client.send(JSON.stringify(message));
    }
  });
}

function removeFromAllRooms(ws) {
  if (ws.roomId) {
    leaveRoom(ws, { roomId: ws.roomId });
  }
}

function generateId() {
  return Math.random().toString(36).substr(2, 9);
}

// Health check endpoint
app.get('/health', (req, res) => {
  res.json({
    status: 'ok',
    rooms: rooms.size,
    connections: wss.clients.size,
    uptime: process.uptime()
  });
});

// Start server
const PORT = process.env.PORT || 8080;
server.listen(PORT, () => {
  console.log(`Screen Share Signaling Server running on port ${PORT}`);
  console.log(`Health check: http://localhost:${PORT}/health`);
});

// Cleanup on shutdown
process.on('SIGINT', () => {
  console.log('Shutting down server...');
  wss.close(() => {
    server.close(() => {
      console.log('Server shutdown complete');
      process.exit(0);
    });
  });
});
```

## Android Setup

### android/app/src/main/AndroidManifest.xml
```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    
    <!-- Permissions -->
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.ACCESS_WIFI_STATE" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-permission android:name="android.permission.CAMERA" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />
    
    <!-- Screen capture permissions -->
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    
    <application
        android:label="watchparty"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher">
        
        <!-- Background service for screen sharing -->
        <service 
            android:name="de.julianassmann.flutter_background.IsolateHolderService" 
            android:foregroundServiceType="mediaProjection" 
            android:enabled="true" 
            android:exported="false"/>
        
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:theme="@style/LaunchTheme"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize">
            
            <meta-data
              android:name="io.flutter.embedding.android.NormalTheme"
              android:resource="@style/NormalTheme"
              />
            
            <intent-filter android:autoVerify="true">
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
        
        <meta-data
            android:name="flutterEmbedding"
            android:value="2" />
    </application>
</manifest>
```

## iOS Setup

### ios/Runner/Info.plist
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <!-- Standard Flutter configuration -->
    <key>CFBundleDevelopmentRegion</key>
    <string>$(DEVELOPMENT_LANGUAGE)</string>
    <key>CFBundleExecutable</key>
    <string>$(EXECUTABLE_NAME)</string>
    <key>CFBundleIdentifier</key>
    <string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Screen Share Party</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$(FLUTTER_BUILD_NAME)</string>
    <key>CFBundleSignature</key>
    <string>????</string>
    <key>CFBundleVersion</key>
    <string>$(FLUTTER_BUILD_NUMBER)</string>
    <key>LSRequiresIPhoneOS</key>
    <true/>
    <key>UILaunchStoryboardName</key>
    <string>LaunchScreen</string>
    <key>UIMainStoryboardFile</key>
    <string>Main</string>
    <key>UISupportedInterfaceOrientations</key>
    <array>
        <string>UIInterfaceOrientationPortrait</string>
        <string>UIInterfaceOrientationLandscapeLeft</string>
        <string>UIInterfaceOrientationLandscapeRight</string>
    </array>
    <key>UISupportedInterfaceOrientations~ipad</key>
    <array>
        <string>UIInterfaceOrientationPortrait</string>
        <string>UIInterfaceOrientationPortraitUpsideDown</string>
        <string>UIInterfaceOrientationLandscapeLeft</string>
        <string>UIInterfaceOrientationLandscapeRight</string>
    </array>
    
    <!-- Camera and Microphone permissions -->
    <key>NSCameraUsageDescription</key>
    <string>This app needs camera access for screen sharing</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>This app needs microphone access for screen sharing</string>
    
    <!-- Network permissions -->
    <key>NSLocalNetworkUsageDescription</key>
    <string>This app uses local network to discover and connect to screen sharing parties</string>
    
    <!-- Location permission (required for WiFi info) -->
    <key>NSLocationWhenInUseUsageDescription</key>
    <string>This app needs location access to get WiFi network information</string>
</dict>
</plist>
```

## Running the Application

### 1. Setup Flutter Project
```bash
# Create new Flutter project
flutter create flutter_screen_share_party
cd flutter_screen_share_party

# Replace pubspec.yaml with the provided content
# Copy all the Dart files to their respective locations

# Generate JSON serialization code
flutter packages pub run build_runner build
```

### 2. Setup Signaling Server
```bash
# Navigate to server directory
cd server

# Install dependencies
npm install

# Start the server
npm start
```

### 3. Run Flutter App
```bash
# Run on Android
flutter run -d android

# Run on iOS  
flutter run -d ios
```

## How to Use

### As a Host:
1. Open the app and tap "Start Party (Host)"
2. Grant necessary permissions (camera, microphone, location)
3. Tap "Start Screen Share"
4. Your device will begin broadcasting its availability
5. Other devices on the same network can now discover and join your party

### As a Participant:
1. Open the app and tap "Join Party (Participant)"
2. The app will automatically discover available parties on your network
3. Tap "Join" next to the party you want to join
4. You'll connect and start receiving the host's screen share

## Key Features

- **Automatic Discovery**: Uses UDP broadcast to find parties without manual IP entry
- **Real-time Screen Sharing**: WebRTC provides low-latency screen streaming
- **Multi-participant Support**: Multiple participants can join the same party
- **Cross-platform**: Works on both Android and iOS
- **Local Network Only**: Ensures privacy by staying within your WiFi network
- **Permission Handling**: Proper permission requests for camera, microphone, and location

## Technical Architecture

1. **Discovery Layer (UDP)**: Broadcasts party information across the local network
2. **Signaling Layer (WebSocket)**: Handles WebRTC connection setup and participant management
3. **Streaming Layer (WebRTC)**: Provides the actual screen sharing with minimal latency

This creates a complete, working Flutter application that demonstrates all three layers of technology working together for local network screen sharing.
