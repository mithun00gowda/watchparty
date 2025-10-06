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