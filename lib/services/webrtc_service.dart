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