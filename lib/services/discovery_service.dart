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