import '../../core/constants/academic_structure.dart';
import 'admission_copy.dart';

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

/// How the interview went, as the applicant is told.
class InterviewOutcome {
  /// `passed` or `not_admitted`.
  final String result;
  final String note;
  final String date;
  const InterviewOutcome(this.result, this.note, this.date);

  bool get passed => result == 'passed';
}

/// The admission letter: what the Registrar entered when admitting.
class AdmissionLetter {
  final String studentNumber;
  final String semester;
  final String className;
  final String startDate;
  final List<String> subjects;
  final String requirements;
  final String schoolInfo;

  const AdmissionLetter({
    required this.studentNumber,
    required this.semester,
    required this.className,
    required this.startDate,
    required this.subjects,
    required this.requirements,
    required this.schoolInfo,
  });

  factory AdmissionLetter.fromJson(Map<String, dynamic> data) =>
      AdmissionLetter(
        studentNumber: data['studentNumber'] as String? ?? '',
        semester: data['semester'] as String? ?? '',
        className: data['className'] as String? ?? '',
        startDate: data['startDate'] as String? ?? '',
        subjects: ((data['subjects'] as List?) ?? const []).cast<String>(),
        requirements: data['requirements'] as String? ?? '',
        schoolInfo: data['schoolInfo'] as String? ?? '',
      );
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
  final InterviewOutcome? interview;
  final AdmissionLetter? admission;

  /// What the applicant typed, for downloading their application again.
  final ApplicantCopy? copy;
  const ApplicationState({
    required this.paymentStatus,
    required this.paymentReason,
    required this.intake,
    required this.programmes,
    this.receipt,
    this.stage = 'new',
    this.reason = '',
    this.admittedNumber = '',
    this.interview,
    this.admission,
    this.copy,
  });

  factory ApplicationState.fromJson(Map<String, dynamic> data) {
    final r = data['receipt'];
    final i = data['interview'];
    final a = data['admission'];
    final c = data['application'];
    return ApplicationState(
      copy: c is Map ? ApplicantCopy(c.cast<String, dynamic>()) : null,
      paymentStatus: data['paymentStatus'] as String? ?? 'unpaid',
      paymentReason: data['paymentReason'] as String? ?? '',
      intake: data['intake'] as String? ?? '',
      programmes: ((data['programmes'] as List?) ?? const []).cast<String>(),
      stage: data['stage'] as String? ?? 'new',
      reason: data['reason'] as String? ?? '',
      admittedNumber: data['admittedNumber'] as String? ?? '',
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
      interview: i is Map
          ? InterviewOutcome(
              i['result'] as String? ?? '',
              i['note'] as String? ?? '',
              i['date'] as String? ?? '',
            )
          : null,
      admission:
          a is Map ? AdmissionLetter.fromJson(a.cast<String, dynamic>()) : null,
    );
  }

  String get paymentLabel => switch (paymentStatus) {
        'confirmed' => 'Payment confirmed',
        'awaiting' => 'Payment awaiting confirmation',
        'rejected' => 'Payment not accepted',
        _ => 'Not yet paid',
      };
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

  /// `passed`, `not_admitted`, or empty before the interview is recorded.
  String get interviewResult =>
      (data['interview'] as Map?)?['result'] as String? ?? '';
  String get interviewNote =>
      (data['interview'] as Map?)?['note'] as String? ?? '';
  String get interviewDate =>
      (data['interview'] as Map?)?['date'] as String? ?? '';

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
