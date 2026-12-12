import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/staff_roles.dart';
import '../../core/constants/user_role.dart';
import 'termination.dart';

enum StaffStatus { active, suspended, terminated }

/// Staff account (ID = Auth uid); writes governed by rules.
class StaffAccount {
  final String id;
  final String name;
  final String email;

  /// Every staff member has one, so the Principal can reach them. Empty only
  /// until they add it (the one-time prompt).
  final String phone;
  final UserRole role;
  final StaffStatus status;
  final DateTime? createdAt;
  final String? createdBy;

  /// Custom title; staffMember only.
  final String? position;

  /// Granted roles; empty for built-ins.
  final List<StaffRole> roles;

  /// Set only for a terminated record.
  final Termination? termination;

  /// Directors only: the one Leading Director.
  final bool leading;

  const StaffAccount({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.status,
    this.phone = '',
    this.createdAt,
    this.createdBy,
    this.position,
    this.roles = const [],
    this.termination,
    this.leading = false,
  });

  bool get isActive => status == StaffStatus.active;

  /// False until a phone number is on the record.
  bool get hasPhone => phone.trim().isNotEmpty;

  /// Custom-position member holding [role]; never built-ins.
  bool hasRole(StaffRole role) =>
      this.role == UserRole.staffMember && roles.contains(role);

  bool get isLeadingDirector => role == UserRole.director && leading;

  /// What to call this person's position in the UI.
  String get positionLabel {
    if (isLeadingDirector) return 'Leading Director';
    final custom = position?.trim();
    if (role == UserRole.staffMember && custom != null && custom.isNotEmpty) {
      return custom;
    }
    return role.label;
  }

  factory StaffAccount.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;

    final roleName = data['role'] as String;
    final role = UserRole.values.firstWhere(
      (r) => r.name == roleName && r.isStaff,
      orElse: () => throw FormatException('Unknown staff role "$roleName"'),
    );

    // Fail closed: unknown status = suspended.
    final status = switch (data['status']) {
      'active' => StaffStatus.active,
      'terminated' => StaffStatus.terminated,
      _ => StaffStatus.suspended,
    };

    return StaffAccount(
      id: doc.id,
      name: data['name'] as String,
      email: data['email'] as String,
      phone: data['phone'] as String? ?? '',
      role: role,
      status: status,
      termination: Termination.fromRecord(data),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      createdBy: data['createdBy'] as String?,
      leading: data['leading'] == true,
      position: data['position'] as String?,
      roles: [
        for (final id in (data['roles'] as List?) ?? const [])
          if (id is String && StaffRole.fromId(id) != null) StaffRole.fromId(id)!,
      ],
    );
  }
}

/// Directors first (the Leading Director on top), then the Principal and the
/// other roles by rank. Within a rank the given order is kept.
List<StaffAccount> sortedByRank(List<StaffAccount> staff) {
  int rank(StaffAccount s) => s.isLeadingDirector ? -1 : s.role.index;
  // List.sort is not stable, so the original position breaks ties.
  final indexed = staff.indexed.toList()
    ..sort((a, b) {
      final byRank = rank(a.$2).compareTo(rank(b.$2));
      return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
    });
  return [for (final (_, s) in indexed) s];
}
