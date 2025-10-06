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