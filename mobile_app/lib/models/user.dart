enum UserRole {
  admin,
  faculty,
  student;

  /// Roles always come from the server. An unknown value is an error, never a
  /// silent fallback to some default role.
  static UserRole fromApi(String value) => UserRole.values.firstWhere(
        (r) => r.name == value,
        orElse: () => throw FormatException('Unknown role: $value'),
      );

  String get label => switch (this) {
        UserRole.admin => 'Administrator',
        UserRole.faculty => 'Faculty',
        UserRole.student => 'Student',
      };

  /// Every route for this role starts with this prefix, e.g. `/student`.
  String get routePrefix => '/$name';

  String get homePath => '$routePrefix/dashboard';
}

class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.mustChangePassword = false,
  });

  final String id;
  final String email;
  final String fullName;
  final UserRole role;
  final bool mustChangePassword;

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String,
        email: json['email'] as String,
        fullName: json['full_name'] as String,
        role: UserRole.fromApi(json['role'] as String),
        mustChangePassword: json['must_change_password'] as bool? ?? false,
      );

  String get firstName {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.isEmpty ? '' : parts.first;
  }

  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2);
    final letters = parts.map((p) => p[0].toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
  }

  AppUser copyWith({bool? mustChangePassword}) => AppUser(
        id: id,
        email: email,
        fullName: fullName,
        role: role,
        mustChangePassword: mustChangePassword ?? this.mustChangePassword,
      );
}
