class User {
  final String id;
  final String name;
  final String email;
  final String role;
  final bool isActive;

  User({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.isActive = true,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? json['_id'] ?? '').toString();
    if (id.isEmpty) {
      throw FormatException('User ID missing');
    }

    // Defensive parsing to force all to String (avoid int or null)
    String parseAsString(dynamic val) {
      if (val == null) return '';
      if (val is String) return val;
      return val.toString();
    }

    // Defensive parsing of isActive
    bool parseIsActive(dynamic val) {
      if (val == null) return true;
      if (val is bool) return val;
      if (val is String) return val.toLowerCase() == 'true';
      if (val is int) return val != 0;
      return true;
    }

    return User(
      id: id,
      name: parseAsString(json['name']),
      email: parseAsString(json['email']),
      role: parseAsString(json['role']),
      isActive: parseIsActive(json['isActive']),
    );
  }

  Map<String, dynamic> toJson() => {
        '_id': id,
        'name': name,
        'email': email,
        'role': role,
        'isActive': isActive,
      };

  /// Safe method to get the first letter of name; returns '?' if name empty.
  String get initialLetter =>
      (name.isNotEmpty) ? name[0].toUpperCase() : '?';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is User && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
