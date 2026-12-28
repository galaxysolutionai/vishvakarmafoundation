class UserPermissions {
  const UserPermissions({
    this.create = true,
    this.edit = false,
    this.delete = false,
    this.sign = false,
  });

  final bool create;
  final bool edit;
  final bool delete;
  final bool sign;

  UserPermissions copyWith({
    bool? create,
    bool? edit,
    bool? delete,
    bool? sign,
  }) {
    return UserPermissions(
      create: create ?? this.create,
      edit: edit ?? this.edit,
      delete: delete ?? this.delete,
      sign: sign ?? this.sign,
    );
  }

  Map<String, dynamic> toJson() => {
        'create': create,
        'edit': edit,
        'delete': delete,
        'sign': sign,
      };

  factory UserPermissions.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const UserPermissions();
    return UserPermissions(
      create: json['create'] as bool? ?? true,
      edit: json['edit'] as bool? ?? false,
      delete: json['delete'] as bool? ?? false,
      sign: json['sign'] as bool? ?? false,
    );
  }

  static const UserPermissions full = UserPermissions(
    create: true,
    edit: true,
    delete: true,
    sign: true,
  );

  static const UserPermissions staffDefault = UserPermissions(
    create: true,
    edit: false,
    delete: false,
    sign: false,
  );
}

class AppUser {
  AppUser({
    required this.id,
    required this.email,
    required this.passwordHash,
    required this.role,
    required this.permissions,
    this.displayName = '',
    this.disabled = false,
    this.status = 'approved',
  });

  final String id;
  final String email;
  final String passwordHash;
  final String role; // admin | staff
  final UserPermissions permissions;
  final String displayName;
  final bool disabled;

  /// pending | approved | rejected
  final String status;

  bool get isAdmin => role == 'admin';
  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';

  String get labelName =>
      displayName.trim().isNotEmpty ? displayName.trim() : email;

  AppUser copyWith({
    String? passwordHash,
    String? role,
    UserPermissions? permissions,
    String? displayName,
    bool? disabled,
    String? status,
  }) {
    return AppUser(
      id: id,
      email: email,
      passwordHash: passwordHash ?? this.passwordHash,
      role: role ?? this.role,
      permissions: permissions ?? this.permissions,
      displayName: displayName ?? this.displayName,
      disabled: disabled ?? this.disabled,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'passwordHash': passwordHash,
        'role': role,
        'permissions': permissions.toJson(),
        'displayName': displayName,
        'disabled': disabled,
        'status': status,
      };

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      email: json['email'] as String,
      passwordHash: json['passwordHash'] as String? ?? '',
      role: json['role'] as String? ?? 'staff',
      permissions: UserPermissions.fromJson(
        (json['permissions'] as Map?)?.cast<String, dynamic>(),
      ),
      displayName: json['displayName'] as String? ?? '',
      disabled: json['disabled'] as bool? ?? false,
      status: json['status'] as String? ?? 'approved',
    );
  }
}
