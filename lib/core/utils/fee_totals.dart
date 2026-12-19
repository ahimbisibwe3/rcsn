import '../../data/models/student_fee.dart';

/// Tuition and money paid over several semesters of one student.
({int tuition, int paid, int balance}) feeTotals(List<StudentFee> records) {
  final tuition = records.fold<int>(0, (sum, f) => sum + f.tuition);
  final paid = records.fold<int>(0, (sum, f) => sum + f.paid);
  return (tuition: tuition, paid: paid, balance: tuition - paid);
}
