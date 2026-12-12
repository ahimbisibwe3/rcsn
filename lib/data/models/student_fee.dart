import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/academic_structure.dart';

enum FeeStatus {
  notPaid('Not paid'),
  partlyPaid('Balance due'),
  cleared('Cleared');

  final String label;
  const FeeStatus(this.label);
}

/// One student's tuition per semester, never on `students`. Whole UGX; balance
/// is derived.
class StudentFee {
  final String id;
  final String paymentNumber;
  /// Empty until the student has been given one.
  final String studentNumber;
  final String name;
  final ProgramType programType;
  final int year;
  final int semester;
  final int tuition;
  final int paid;

  const StudentFee({
    required this.id,
    required this.paymentNumber,
    required this.studentNumber,
    required this.name,
    required this.programType,
    required this.year,
    required this.semester,
    required this.tuition,
    required this.paid,
  });

  /// One record per student per semester. The rules check this same shape.
  static String idFor(String paymentNumber, int year, int semester) =>
      '${paymentNumber}_Y${year}S$semester';

  /// Upper case, no spaces.
  static String normalizeNumber(String input) =>
      input.replaceAll(RegExp(r'\s'), '').toUpperCase();

  /// Null if valid: 4-10 letters/digits.
  static String? numberError(String input) =>
      RegExp(r'^[A-Z0-9]{4,10}$').hasMatch(normalizeNumber(input))
          ? null
          : 'Enter the payment code (4 to 10 letters or digits)';

  /// Negative when the student has paid more than the tuition.
  int get balance => tuition - paid;

  FeeStatus get status {
    if (balance <= 0) return FeeStatus.cleared;
    return paid > 0 ? FeeStatus.partlyPaid : FeeStatus.notPaid;
  }

  factory StudentFee.fromMap(String id, Map<String, dynamic> data) {
    return StudentFee(
      id: id,
      paymentNumber: data['paymentNumber'] as String,
      studentNumber: data['studentNumber'] as String,
      name: data['name'] as String,
      programType: ProgramType.values.byName(data['programType'] as String),
      year: data['year'] as int,
      semester: data['semester'] as int,
      tuition: data['tuition'] as int,
      paid: data['paid'] as int,
    );
  }

  factory StudentFee.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) =>
      StudentFee.fromMap(doc.id, doc.data()!);
}

enum PaymentMethod {
  bank('Bank'),
  mobileMoney('Mobile money'),
  cash('Cash'),
  correction('Correction');

  final String label;
  const PaymentMethod(this.label);
}

/// Payments are immutable; fix with a correction (may be negative).
class FeePayment {
  final int amount;
  final PaymentMethod method;
  final String reference;
  final DateTime? recordedAt;

  const FeePayment({
    required this.amount,
    required this.method,
    required this.reference,
    this.recordedAt,
  });

  factory FeePayment.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return FeePayment(
      amount: data['amount'] as int,
      method: PaymentMethod.values.byName(data['method'] as String),
      reference: data['reference'] as String,
      // Null for a moment while the server timestamp is pending.
      recordedAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
