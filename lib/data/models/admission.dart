import '../../core/constants/academic_structure.dart';

/// Applying for admission: what the form holds and what the Worker answers.
/// The checks match worker/src/admissions_form.js; the Worker has the last
/// word.

const List<String> kCoreSubjects = [
  'Biology', 'Chemistry', 'Physics', 'Mathematics', 'English',
];

/// UNEB letters and the older D1 to F9.
const List<String> kGrades = [
  'A', 'B', 'C', 'D', 'E', 'F', 'O',
  'D1', 'D2', 'C3', 'C4', 'C5', 'C6', 'P7', 'P8', 'F9',
];

const int kApplicantMinAge = 15;
const int kApplicantMaxAge = 70;

/// What an applicant needs to get in, as the school's website says it.
String entryRequirement(ProgramType track) {
  switch (track) {
    case ProgramType.certificateMidwifery:
    case ProgramType.certificateNursing:
      return 'UCE science passes';
    case ProgramType.diplomaDirectMidwifery:
    case ProgramType.diplomaDirectNursing:
      return 'UACE principal pass in Biology';
    case ProgramType.diplomaExtensionMidwifery:
    case ProgramType.diplomaExtensionNursing:
      return 'UNMC registration and 2 years of practice';
  }
}

String programmeLabel(String name) {
  for (final track in kAllTracks) {
    if (track.type.name == name) return track.label;
  }
  return name;
}

/// `JULY27` as "July 2027 intake"; any other label is shown as it is.
String intakeTitle(String label) {
  final match = RegExp(r'^([A-Z]{3,9})-?([0-9]{2})$').firstMatch(label);
  if (match == null) return label;
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];
  final word = match.group(1)!;
  for (final month in months) {
    if (month.toUpperCase().startsWith(word)) {
      return '$month 20${match.group(2)} intake';
    }
  }
  return label;
}

/// 07XXXXXXXX, +256XXXXXXXXX, or another country's number with its + code.
bool isValidPhone(String input) {
  final value = input.replaceAll(RegExp(r'[\s()-]'), '');
  return RegExp(r'^0[0-9]{9}$').hasMatch(value) ||
      RegExp(r'^\+256[0-9]{9}$').hasMatch(value) ||
      RegExp(r'^\+(?!256)[1-9][0-9]{7,14}$').hasMatch(value);
}

bool isValidTransactionId(String input) => RegExp(r'^[A-Z0-9][A-Z0-9.-]{5,39}$')
    .hasMatch(input.replaceAll(RegExp(r'\s'), '').toUpperCase());

String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

typedef AdmissionIntake = ({String id, String label});

typedef PayTo = ({String method, String number, String name});

class PaymentDetails {
  final int amount;
  final List<PayTo> methods;
  const PaymentDetails(this.amount, this.methods);

  factory PaymentDetails.fromJson(Map<String, dynamic> data) => PaymentDetails(
        (data['amount'] as num?)?.toInt() ?? 50000,
        [
          for (final m in (data['methods'] as List?) ?? const [])
            (
              method: m['method'] as String,
              number: m['number'] as String,
              name: m['name'] as String,
            ),
        ],
      );
}

/// How the applicant says they paid. [method] is `mtn`, `airtel` or `school`.
class PaymentClaim {
  final String method;
  final String payerPhone;
  final String transactionId;
  const PaymentClaim.atSchool()
      : method = 'school',
        payerPhone = '',
        transactionId = '';
  const PaymentClaim.mobile(this.method, this.payerPhone, this.transactionId);

  Map<String, dynamic> toJson() => method == 'school'
      ? {'method': method}
      : {
          'method': method,
          'payerPhone': payerPhone,
          'transactionId': transactionId,
        };
}

String methodLabel(String method) => switch (method) {
      'mtn' => 'MTN Mobile Money',
      'airtel' => 'Airtel Money',
      _ => 'Paid at the school',
    };

class AdmissionReceipt {
  final String reference;
  final String fullName;
  final int amount;
  final String method;
  final String transactionId;
  final DateTime? confirmedAt;
  const AdmissionReceipt({
    required this.reference,
    required this.fullName,
    required this.amount,
    required this.method,
    required this.transactionId,
    this.confirmedAt,
  });
}

class ApplicationState {
  /// `unpaid`, `awaiting`, `confirmed` or `rejected`.
  final String paymentStatus;
  final String paymentReason;
  final String intake;
  final List<String> programmes;
  final AdmissionReceipt? receipt;

  /// `new`, `contacted`, `rejected` or `admitted`.
  final String stage;

  /// Why the application was not accepted; empty otherwise.
  final String reason;

  /// The student number, once admitted.
  final String admittedNumber;

  /// What the applicant submitted, for their own printed copy.
  final Map<String, dynamic> application;
  const ApplicationState({
    required this.paymentStatus,
    required this.paymentReason,
    required this.intake,
    required this.programmes,
    this.receipt,
    this.stage = 'new',
    this.reason = '',
    this.admittedNumber = '',
    this.application = const {},
  });

  factory ApplicationState.fromJson(Map<String, dynamic> data) {
    final r = data['receipt'];
    return ApplicationState(
      paymentStatus: data['paymentStatus'] as String? ?? 'unpaid',
      paymentReason: data['paymentReason'] as String? ?? '',
      intake: data['intake'] as String? ?? '',
      programmes: ((data['programmes'] as List?) ?? const []).cast<String>(),
      stage: data['stage'] as String? ?? 'new',
      reason: data['reason'] as String? ?? '',
      admittedNumber: data['admittedNumber'] as String? ?? '',
      application:
          (data['application'] as Map?)?.cast<String, dynamic>() ?? const {},
      receipt: r is Map
          ? AdmissionReceipt(
              reference: r['reference'] as String,
              fullName: r['fullName'] as String,
              amount: (r['amount'] as num).toInt(),
              method: r['method'] as String,
              transactionId: r['transactionId'] as String? ?? '',
              confirmedAt: DateTime.tryParse('${r['confirmedAt']}'),
            )
          : null,
    );
  }

  String get paymentLabel => switch (paymentStatus) {
        'confirmed' => 'Payment confirmed',
        'awaiting' => 'Payment awaiting confirmation',
        'rejected' => 'Payment not accepted',
        _ => 'Not yet paid',
      };
}

/// Rows for an applicant's PDF copy of their application. [data] is the
/// application as the Worker keeps it: reference, intake, programmes, fullName,
/// gender, dateOfBirth, phone, email, sponsorName, sponsorPhone, previousSchool,
/// indexNumber, grades, documents (a count) and payment.
List<(String, String)> admissionPdfRows(
  Map<String, dynamic> data, {
  bool paymentConfirmed = false,
}) {
  String text(String key) => data[key] as String? ?? '';
  final programmes = ((data['programmes'] as List?) ?? const []).cast<String>();
  final payment = (data['payment'] as Map?)?.cast<String, dynamic>() ?? const {};
  final method = payment['method'] as String? ?? 'school';
  final transaction = (payment['transactionId'] as String? ?? '').toUpperCase();
  return [
    ('Reference number', text('reference')),
    ('Intake', intakeTitle(text('intake'))),
    for (var i = 0; i < programmes.length; i++)
      ('Choice ${i + 1}', programmeLabel(programmes[i])),
    ('Applicant', ''),
    ('Full name', text('fullName')),
    ('Gender', text('gender') == 'female' ? 'Female' : 'Male'),
    ('Date of birth', text('dateOfBirth')),
    ('Phone', text('phone')),
    if (text('email').isNotEmpty) ('Email', text('email')),
    ('Sponsor', '${text('sponsorName')}, ${text('sponsorPhone')}'),
    ('Education', ''),
    ('Previous school', text('previousSchool')),
    ('UNEB index number', text('indexNumber')),
    for (final g in (data['grades'] as List?) ?? const [])
      (g['subject'] as String, (g['grade'] as String?) ?? ''),
    ('Documents attached', '${(data['documents'] as num?)?.toInt() ?? 0}'),
    ('Application fee', ''),
    ('Method', methodLabel(method)),
    if (method != 'school') ('Transaction ID', transaction),
    (
      'Note',
      paymentConfirmed
          ? 'The payment is confirmed. Your receipt is a separate document.'
          : 'This is not a receipt. A receipt is available once the school '
              'has confirmed the payment.',
    ),
  ];
}

/// The stage names shown to staff and applicants.
String stageLabel(String stage) => switch (stage) {
      'contacted' => 'Contacted',
      'rejected' => 'Not accepted',
      'admitted' => 'Admitted',
      _ => 'New',
    };

typedef AdmissionFile = ({String file, String name});

/// A submitted application as staff see it. The Bursar's list holds only the
/// fields needed to match money to a person.
class AdmissionRecord {
  final Map<String, dynamic> data;
  const AdmissionRecord(this.data);

  String text(String key) => data[key] as String? ?? '';

  String get id => text('id');
  String get reference => text('reference');
  String get fullName => text('fullName');
  String get intake => text('intake');
  String get paymentStatus => text('paymentStatus');

  /// The student number given on admission; empty until then.
  String get admittedNumber => text('admittedNumber');

  /// `new`, `contacted`, `rejected` or `admitted`.
  String get stage => admittedNumber.isNotEmpty
      ? 'admitted'
      : const ['contacted', 'rejected'].contains(text('stage'))
          ? text('stage')
          : 'new';

  String get rejectionReason => text('rejectionReason');

  List<String> get programmes =>
      ((data['programmes'] as List?) ?? const []).cast<String>();

  List<({String subject, String grade})> get grades => [
        for (final g in (data['grades'] as List?) ?? const [])
          (subject: g['subject'] as String, grade: g['grade'] as String),
      ];

  Map<String, dynamic> get _payment =>
      (data['payment'] as Map?)?.cast<String, dynamic>() ?? const {};

  String get method => _payment['method'] as String? ?? 'school';
  String get payerPhone => _payment['payerPhone'] as String? ?? '';
  String get transactionId => _payment['transactionId'] as String? ?? '';

  /// Whether [query] is part of the name, reference or transaction ID.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return [fullName, reference, transactionId]
        .any((v) => v.toLowerCase().contains(q));
  }
}
