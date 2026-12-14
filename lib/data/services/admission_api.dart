import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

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

/// The public admission endpoints. No sign-in.
class AdmissionApi {
  final http.Client _client;
  final String _baseUrl;

  AdmissionApi({http.Client? client, String baseUrl = StorageConfig.baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl;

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

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? json,
    Uint8List? bytes,
    String? token,
  }) async {
    final request = http.Request(
      method,
      Uri.parse('$_baseUrl$path').replace(queryParameters: query),
    );
    if (token != null) request.headers['X-Application-Token'] = token;
    if (json != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(json);
    }
    if (bytes != null) request.bodyBytes = bytes;

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 90)),
      );
    } on TimeoutException {
      throw const AdmissionFailure(
          'The connection is too slow. Try again.', 0);
    } on Exception {
      throw const AdmissionFailure(
          'Could not reach the school. Check your connection and try again.', 0);
    }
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
