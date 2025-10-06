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