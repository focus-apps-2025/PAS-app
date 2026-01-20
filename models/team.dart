// lib/models/team.dart
import 'package:pas/models/user.dart'; // Ensure User model is imported

class Team {
  final String id;
  final String siteName;
  final String location;
  final String? description;
  final bool isNewSite; // Added from your latest input
  final String? teamLeaderId; // Added from your latest input
  final List<String>? memberIds; // Added from your latest input
  final String status; // Added from your latest input
  final DateTime createdAt;
  final DateTime updatedAt; // Added from your latest input

  // Optional: Populated objects (if backend populates them)
  final User? teamLeader;
  final List<User>? members;

  Team({
    required this.id,
    required this.siteName,
    required this.location,
    this.description,
    required this.isNewSite,
    this.teamLeaderId,
    this.memberIds,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.teamLeader,
    this.members,
  });

  factory Team.fromJson(Map<String, dynamic> json) {
  User? teamLeaderObject;
  String? leaderId;

  final dynamic teamLeaderField = json['teamLeader'];

  if (teamLeaderField is Map<String, dynamic>) {
    teamLeaderObject = User.fromJson(teamLeaderField);
    leaderId = teamLeaderObject.id;
  } else if (teamLeaderField is String) {
    leaderId = teamLeaderField;
  } else {
    // Handle null or missing teamLeader gracefully
    leaderId = null;
  }

  List<User>? membersList;
  List<String>? memberIdList;

  if (json['members'] is List) {
    List<dynamic> rawMembers = json['members'] as List<dynamic>;
    if (rawMembers.isNotEmpty) {
      if (rawMembers.first is Map<String, dynamic>) {
        membersList = rawMembers.map((e) => User.fromJson(e as Map<String, dynamic>)).toList();
        memberIdList = membersList.map((u) => u.id).toList();
      } else if (rawMembers.first is String) {
        memberIdList = rawMembers.map((e) => e.toString()).toList();
      }
    } else {
      // Empty list case
      memberIdList = [];
    }
  }

  return Team(
    id: json['_id'] as String,
    siteName: json['siteName'] as String,
    location: json['location'] as String,
    description: json['description'] as String?,
    isNewSite: json['isNewSite'] as bool? ?? false,
    teamLeaderId: leaderId,
    memberIds: memberIdList,
    status: json['status'] as String? ?? 'active',
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    teamLeader: teamLeaderObject,
    members: membersList,
  );
}


  Map<String, dynamic> toJson() {
  return {
    '_id': id,
    'siteName': siteName,
    'location': location,
    'description': description,
    'isNewSite': isNewSite,
    'teamLeader': teamLeader?.toJson() ?? teamLeaderId,
    'members': members?.map((u) => u.toJson()).toList() ?? memberIds ?? [],
    'status': status,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };
}

}
