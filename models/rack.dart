import 'package:pas/models/team.dart'; // Adjust path as needed
import 'package:pas/models/user.dart'; // Adjust path as needed

// A collection of safe parsing helpers to prevent crashes
// from unexpected data types in API responses.
class JsonParsers {
  static int parseInt(dynamic value, {int defaultValue = 0}) {
    if (value is int) {
      return value;
    }
    if (value is String) {
      return int.tryParse(value) ?? defaultValue;
    }
    if (value is double) {
      return value.toInt();
    }
    return defaultValue;
  }

  static double? parseDouble(dynamic value) {
    if (value is double) {
      return value;
    }
    if (value is int) {
      return value.toDouble();
    }
    if (value is String) {
      return double.tryParse(value);
    }
    return null; // Return null if parsing is not possible
  }
}

class Rack {
  final String id;
  final String rackNo;
  final String partNo;
  final double? mrp;
  final int nextQty;
  final String location;
  final String siteName;
  final String scannedById;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? materialDescription;
  final double? ndp;
  final Team? team;
  final User? scannedBy;

  Rack({
    required this.id,
    required this.rackNo,
    required this.partNo,
    this.mrp,
    required this.nextQty,
    required this.location,
    required this.siteName,
    required this.scannedById,
    required this.createdAt,
    required this.updatedAt,
    this.materialDescription,
    this.ndp,
    this.team,
    this.scannedBy,
  });

  factory Rack.fromJson(Map<String, dynamic> json) {
    // This logic correctly handles if scannedBy is a full object or just an ID string
    final dynamic scannedByRaw = json['scannedBy'];
    User? scannedByObject;
    String scannedByIdValue = '';
    if (scannedByRaw is Map<String, dynamic>) {
      scannedByObject = User.fromJson(scannedByRaw);
      scannedByIdValue = scannedByObject.id;
    } else if (scannedByRaw is String) {
      scannedByIdValue = scannedByRaw;
    }

    // This logic correctly handles a full team object
    final dynamic teamRaw = json['team'];
    Team? teamObject;
    if (teamRaw is Map<String, dynamic>) {
      teamObject = Team.fromJson(teamRaw);
    }

    return Rack(
      id: json['_id'] as String,
      rackNo: json['rackNo'] as String? ?? '', // Safer handling for strings
      partNo: json['partNo'] as String? ?? '',

      // USE THE ROBUST PARSERS
      mrp: JsonParsers.parseDouble(json['mrp']),
      nextQty: JsonParsers.parseInt(json['nextQty']),
      ndp: JsonParsers.parseDouble(json['ndp']),

      location: json['location'] as String? ?? '',
      siteName: json['siteName'] as String? ?? '',
      scannedById: scannedByIdValue,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
materialDescription: json['materialDescription'] as String?,
      team: teamObject,
      scannedBy: scannedByObject,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      '_id': id,
      'rackNo': rackNo,
      'partNo': partNo,
      'mrp': mrp != null ? mrp!.toDouble() : null,
      'nextQty': nextQty,
      'location': location,
      'siteName': siteName,
      'scannedById': scannedById,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
'materialDescription': materialDescription,
      'ndp': ndp != null ? ndp!.toDouble() : null,
    };
  }
}
