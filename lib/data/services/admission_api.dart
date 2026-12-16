import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/storage_config.dart';
import '../../core/errors/app_failure.dart';
import '../models/admission.dart';

/// The Worker refused or could not do an admission request. [status] is the
/// HTTP status, or 0 when the server could not be reached.
class AdmissionFailure extends AppFailure {
  final int status;
  const AdmissionFailure(super.message, this.status);
}

/// An application started but not yet submitted; only [token] can change it.
typedef AdmissionDraft = ({String id, String token});

/// The admission endpoints. Applicants need no sign-in; the staff calls send
/// the signed-in account's token.
class AdmissionApi {
  final http.Client _client;
  final String _baseUrl;

  final Future<String?> Function() _idToken;

  AdmissionApi({
    http.Client? client,
    Future<String?> Function()? idToken,
    String baseUrl = StorageConfig.baseUrl,
  })  : _client = client ?? http.Client(),
        _idToken = idToken ?? _currentIdToken,
        _baseUrl = baseUrl;

  static Future<String?> _currentIdToken() async =>
      FirebaseAuth.instance.currentUser?.getIdToken();

  void close() => _client.close();

  Future<List<AdmissionIntake>> openIntakes() async {
    final data = await _send('GET', '/admissions/intakes');
    return [
      for (final i in data['intakes'] as List)
        (id: i['id'] as String, label: i['label'] as String),
    ];
  }

  Future<PaymentDetails> paymentDetails() async => PaymentDetails.fromJson(
      await _send('GET', '/admissions/payment-details'));

  Future<AdmissionDraft> start(Map<String, dynamic> form) async {
    final data = await _send('POST', '/admissions/applications', json: form);
    return (id: data['id'] as String, token: data['token'] as String);
  }

  Future<void> uploadPhoto(AdmissionDraft draft, Uint8List jpeg) async {
    await _send('PUT', '/admissions/applications/${draft.id}/photo',
        query: {'name': 'passport.jpg'}, bytes: jpeg, token: draft.token);
  }

  /// The screenshot of the payment message, sent before the application.
  /// It replaces an earlier one.
  Future<void> uploadPaymentProof(
    AdmissionDraft draft,
    String name,
    Uint8List bytes,
  ) async {
    await _send('PUT', '/admissions/applications/${draft.id}/proof',
        query: {'name': name}, bytes: bytes, token: draft.token);
  }

  /// A new screenshot after the first was refused. Found by reference and phone.
  Future<void> resendPaymentProof(
    String reference,
    String phone,
    String name,
    Uint8List bytes,
  ) async {
    await _send('PUT', '/admissions/payment-proof',
        query: {'name': name},
        bytes: bytes,
        headers: {
          'X-Application-Reference': reference,
          'X-Application-Phone': phone,
        });
  }

  /// Returns the name the Worker stored it under.
  Future<String> uploadDocument(
    AdmissionDraft draft,
    String name,
    Uint8List bytes,
  ) async {
    final data = await _send(
        'POST', '/admissions/applications/${draft.id}/documents',
        query: {'name': name}, bytes: bytes, token: draft.token);
    return data['file'] as String;
  }

  Future<void> removeDocument(AdmissionDraft draft, String file) async {
    await _send('DELETE', '/admissions/applications/${draft.id}/documents/$file',
        token: draft.token);
  }

  /// Returns the reference number.
  Future<String> submit(AdmissionDraft draft, PaymentClaim payment) async {
    final data = await _send(
        'POST', '/admissions/applications/${draft.id}/submit',
        json: {'payment': payment.toJson()}, token: draft.token);
    return data['reference'] as String;
  }

  Future<ApplicationState> status(String reference, String phone) async =>
      ApplicationState.fromJson(await _send('POST', '/admissions/status',
          json: {'reference': reference, 'phone': phone}));

  Future<void> sendPayment(
    String reference,
    String phone,
    PaymentClaim payment,
  ) async {
    await _send('POST', '/admissions/payment',
        json: {'reference': reference, 'phone': phone, ...payment.toJson()});
  }

  // --- Staff ---

  /// Registrar and assistants: submitted applications, newest first.
  Future<List<AdmissionRecord>> applications() async {
    final data = await _send('GET', '/admissions/applications', staff: true);
    return [
      for (final row in data['applications'] as List)
        AdmissionRecord((row as Map).cast<String, dynamic>()),
    ];
  }

  Future<List<AdmissionFile>> files(String id) async {
    final data = await _send('GET', '/admissions/applications/$id/files',
        staff: true);
    return [
      for (final f in data['files'] as List)
        (file: f['file'] as String, name: f['name'] as String),
    ];
  }

  Future<Uint8List> fileBytes(String id, String file) async {
    final response = await _respond(
      http.Request('GET',
          Uri.parse('$_baseUrl/admissions/applications/$id/files/$file')),
      staff: true,
    );
    if (response.statusCode != 200) {
      throw AdmissionFailure(
          'Could not download the file.', response.statusCode);
    }
    return response.bodyBytes;
  }

  /// The applicant's own photo, for their printed copy; null if it cannot be
  /// fetched, in which case the copy is printed without it.
  Future<Uint8List?> myPhoto(String reference, String phone) async {
    final request = http.Request('POST', Uri.parse('$_baseUrl/admissions/photo'))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({'reference': reference, 'phone': phone});
    final response = await _respond(request);
    return response.statusCode == 200 ? response.bodyBytes : null;
  }

  /// Registrar's office: `new`, `contacted` or `rejected`. A rejection needs a
  /// reason, which the applicant sees.
  Future<void> decide(String id, String stage, {String reason = ''}) async {
    await _send('POST', '/admissions/applications/$id/decision',
        json: {'stage': stage, if (reason.isNotEmpty) 'reason': reason},
        staff: true);
  }

  /// Bursar's and Registrar's offices: the screenshot of the payment message.
  Future<Uint8List> paymentProofBytes(String id) async {
    final response = await _respond(
      http.Request('GET', Uri.parse('$_baseUrl/admissions/applications/$id/proof')),
      staff: true,
    );
    if (response.statusCode != 200) {
      throw AdmissionFailure(
          'Could not open the payment screenshot.', response.statusCode);
    }
    return response.bodyBytes;
  }

  /// Registrar and assistants: the application became this student, with the
  /// details of the admission letter (kept on a retry, so [offer] may be null).
  Future<void> markAdmitted(
    String id,
    String studentNumber, {
    Map<String, dynamic>? offer,
  }) async {
    await _send('POST', '/admissions/applications/$id/admitted',
        json: {'studentNumber': studentNumber, if (offer != null) 'offer': offer},
        staff: true);
  }

  /// Registrar and assistants: how the interview went. [result] is `passed`
  /// or `not_admitted` (which needs a reason in [note]).
  Future<void> recordInterview(
    String id,
    String result, {
    String note = '',
    String date = '',
  }) async {
    await _send('POST', '/admissions/applications/$id/interview',
        json: {
          'result': result,
          'note': note,
          if (date.isNotEmpty) 'date': date,
        },
        staff: true);
  }

  /// The wording new admission letters start from.
  Future<({String requirements, String schoolInfo})> offerTemplate() async {
    final data = await _send('GET', '/admissions/offer-template', staff: true);
    return (
      requirements: data['requirements'] as String? ?? '',
      schoolInfo: data['schoolInfo'] as String? ?? '',
    );
  }

  Future<void> saveOfferTemplate(String requirements, String schoolInfo) async {
    await _send('PUT', '/admissions/offer-template',
        json: {'requirements': requirements, 'schoolInfo': schoolInfo},
        staff: true);
  }

  /// The applicant's phone, so a push can say the application has an update.
  Future<void> registerDevice(
    String reference,
    String phone,
    String token,
  ) async {
    await _send('POST', '/admissions/device',
        json: {'reference': reference, 'phone': phone, 'token': token});
  }

  /// Bursar and assistants.
  Future<List<AdmissionRecord>> payments() async {
    final data = await _send('GET', '/admissions/payments', staff: true);
    return [
      for (final row in data['payments'] as List)
        AdmissionRecord((row as Map).cast<String, dynamic>()),
    ];
  }

  /// Bursar only. [decision] is `confirm`, `reject` or `cash`.
  Future<void> decidePayment(
    AdmissionRecord record,
    String decision, {
    String reason = '',
  }) async {
    await _send('POST', '/admissions/applications/${record.id}/payment',
        json: {
          'decision': decision,
          'transactionId': record.transactionId,
          'reason': reason,
        },
        staff: true);
  }

  /// Bursar only.
  Future<void> savePaymentMethods(List<PayTo> methods) async {
    await _send('PUT', '/admissions/payment-details',
        json: {
          'methods': [
            for (final m in methods)
              {'method': m.method, 'number': m.number, 'name': m.name},
          ],
        },
        staff: true);
  }

  Future<http.Response> _respond(
    http.Request request, {
    bool staff = false,
  }) async {
    if (staff) {
      final idToken = await _idToken();
      if (idToken == null) {
        throw const AdmissionFailure('Please sign in again.', 401);
      }
      request.headers['Authorization'] = 'Bearer $idToken';
    }
    try {
      return await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 90)),
      );
    } on TimeoutException {
      throw const AdmissionFailure(
          'The connection is too slow. Try again.', 0);
    } on Exception {
      throw const AdmissionFailure(
          'Could not reach the school. Check your connection and try again.', 0);
    }
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? json,
    Uint8List? bytes,
    String? token,
    Map<String, String>? headers,
    bool staff = false,
  }) async {
    final request = http.Request(
      method,
      Uri.parse('$_baseUrl$path').replace(queryParameters: query),
    );
    if (token != null) request.headers['X-Application-Token'] = token;
    if (headers != null) request.headers.addAll(headers);
    if (json != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(json);
    }
    if (bytes != null) request.bodyBytes = bytes;

    final response = await _respond(request, staff: staff);
    if (response.statusCode == 204) return const {};
    Object? data;
    try {
      data = jsonDecode(response.body);
    } on FormatException {
      data = null;
    }
    if (response.statusCode >= 300 || data is! Map<String, dynamic>) {
      final message = data is Map ? data['error'] : null;
      throw AdmissionFailure(
        message is String ? message : 'Something went wrong. Please try again.',
        response.statusCode,
      );
    }
    return data;
  }
}
