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