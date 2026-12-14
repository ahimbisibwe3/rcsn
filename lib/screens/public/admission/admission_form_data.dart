import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../data/models/admission.dart';

typedef PickedDocument = ({String name, Uint8List bytes});

/// Everything typed into the four steps.
class AdmissionFormData {
  String? intake;
  final List<String> programmes = []; // in order of preference
  Uint8List? photo;
  String? gender;
  DateTime? dateOfBirth;
  final List<String> subjects = [...kCoreSubjects];
  final Map<String, String> grades = {};
  final List<PickedDocument> documents = [];
  bool consent = false;
  String payMethod = 'school';

  /// The screenshot of the payment message; needed for mobile money.
  PickedDocument? paymentProof;

  final fullName = TextEditingController();
  final phone = TextEditingController();
  final email = TextEditingController();
  final nationalId = TextEditingController();
  final sponsorName = TextEditingController();
  final sponsorPhone = TextEditingController();
  final previousSchool = TextEditingController();
  final indexNumber = TextEditingController();
  final newSubject = TextEditingController();
  final payerPhone = TextEditingController();
  final transactionId = TextEditingController();

  List<TextEditingController> get _controllers => [
        fullName, phone, email, nationalId, sponsorName, sponsorPhone,
        previousSchool, indexNumber, newSubject, payerPhone, transactionId,
      ];

  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
  }

  PaymentClaim get payment => payMethod == 'school'
      ? const PaymentClaim.atSchool()
      : PaymentClaim.mobile(
          payMethod, payerPhone.text.trim(), transactionId.text.trim());

  /// What is wrong with [step] (0 to 3), or null.
  String? problem(int step) {
    switch (step) {
      case 0:
        if (intake == null) return 'Choose an intake.';
        if (programmes.isEmpty) return 'Choose at least one programme.';
      case 1:
        if (photo == null) return 'Add your passport photo.';
        if (fullName.text.trim().split(RegExp(r'\s+')).length < 2) {
          return 'Enter your full names.';
        }
        if (gender == null) return 'Choose your gender.';
        if (dateOfBirth == null) return 'Choose your date of birth.';
        if (!isValidPhone(phone.text)) return 'Check your phone number.';
        if (sponsorName.text.trim().length < 2) {
          return "Enter your sponsor's name.";
        }
        if (!isValidPhone(sponsorPhone.text)) {
          return "Check your sponsor's phone number.";
        }
      case 2:
        if (previousSchool.text.trim().length < 2) {
          return 'Enter your previous school.';
        }
        if (indexNumber.text.trim().length < 4) {
          return 'Enter your UNEB index number.';
        }
        for (final subject in subjects) {
          if (grades[subject] == null) return 'Choose a grade for $subject.';
        }
        if (documents.isEmpty) return 'Attach your academic documents.';
      case 3:
        if (payMethod != 'school') {
          if (!isValidPhone(payerPhone.text)) {
            return 'Check the number you paid from.';
          }
          if (!isValidTransactionId(transactionId.text)) {
            return 'Enter the transaction ID from your payment message.';
          }
          if (paymentProof == null) {
            return 'Attach a screenshot of your payment message.';
          }
        }
        if (!consent) return 'Agree to the school keeping these details.';
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'intake': intake,
        'programmes': programmes,
        'fullName': fullName.text.trim(),
        'gender': gender,
        'dateOfBirth': isoDate(dateOfBirth!),
        'phone': phone.text.trim(),
        'email': email.text.trim(),
        'nationalId': nationalId.text.trim(),
        'sponsorName': sponsorName.text.trim(),
        'sponsorPhone': sponsorPhone.text.trim(),
        'previousSchool': previousSchool.text.trim(),
        'indexNumber': indexNumber.text.trim(),
        'grades': [
          for (final s in subjects) {'subject': s, 'grade': grades[s]},
        ],
        'consent': consent,
      };

  /// Rows for the applicant's PDF copy.
  List<(String, String)> pdfRows(String reference) => [
        ('Reference number', reference),
        ('Intake', intakeTitle(intake!)),
        for (var i = 0; i < programmes.length; i++)
          ('Choice ${i + 1}', programmeLabel(programmes[i])),
        ('Applicant', ''),
        ('Full name', fullName.text.trim()),
        ('Gender', gender == 'female' ? 'Female' : 'Male'),
        ('Date of birth', isoDate(dateOfBirth!)),
        ('Phone', phone.text.trim()),
        if (email.text.trim().isNotEmpty) ('Email', email.text.trim()),
        ('Sponsor', '${sponsorName.text.trim()}, ${sponsorPhone.text.trim()}'),
        ('Education', ''),
        ('Previous school', previousSchool.text.trim()),
        ('UNEB index number', indexNumber.text.trim()),
        for (final s in subjects) (s, grades[s] ?? ''),
        ('Documents attached', '${documents.length}'),
        ('Application fee', ''),
        ('Method', methodLabel(payMethod)),
        if (payMethod != 'school')
          ('Transaction ID', transactionId.text.trim().toUpperCase()),
        ('Note', 'This is not a receipt. A receipt is available once the '
            'school has confirmed the payment.'),
      ];
}
