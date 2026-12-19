import 'package:flutter_test/flutter_test.dart';
import 'package:rcsn_mobile_app/core/constants/academic_structure.dart';
import 'package:rcsn_mobile_app/core/utils/fee_totals.dart';
import 'package:rcsn_mobile_app/data/models/student_fee.dart';

StudentFee _fee(int semester, int tuition, int paid) => StudentFee(
      id: 'PN12345_Y1S$semester',
      paymentNumber: 'PN12345',
      studentNumber: '',
      name: 'Mary Achieng',
      programType: ProgramType.values.first,
      year: 1,
      semester: semester,
      tuition: tuition,
      paid: paid,
    );

void main() {
  test('adds tuition and payments over all semesters', () {
    final t = feeTotals([_fee(1, 1000, 1000), _fee(2, 1000, 400)]);
    expect((t.tuition, t.paid, t.balance), (2000, 1400, 600));
  });

  test('a credit shows as a negative balance', () {
    expect(feeTotals([_fee(1, 1000, 1200)]).balance, -200);
  });

  test('no records give zeros', () {
    expect(feeTotals([]).balance, 0);
  });
}
