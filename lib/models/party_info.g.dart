// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'party_info.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PartyInfo _$PartyInfoFromJson(Map<String, dynamic> json) => PartyInfo(
  hostId: json['hostId'] as String,
  hostName: json['hostName'] as String,
  hostIP: json['hostIP'] as String,
  signalPort: (json['signalPort'] as num).toInt(),
  discoveryPort: (json['discoveryPort'] as num).toInt(),
  timestamp: DateTime.parse(json['timestamp'] as String),
);

Map<String, dynamic> _$PartyInfoToJson(PartyInfo instance) => <String, dynamic>{
  'hostId': instance.hostId,
  'hostName': instance.hostName,
  'hostIP': instance.hostIP,
  'signalPort': instance.signalPort,
  'discoveryPort': instance.discoveryPort,
  'timestamp': instance.timestamp.toIso8601String(),
};
