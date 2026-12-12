import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rcsn_mobile_app/data/services/student_account_api.dart';

// The app side of the Worker's /student endpoints: what is sent, and how each
// refusal is told apart.
StudentAccountApi _api(
  MockClient client, {
  Future<String?> Function()? token,
}) =>
    StudentAccountApi(
      client: client,
      idToken: token ?? () async => 'id-token',
      baseUrl: 'https://worker.example',
    );

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

void main() {
  test('status sends the Bearer token and reads the three flags', () async {
    late http.Request seen;
    final api = _api(MockClient((request) async {
      seen = request;
      return _json({'linked': true, 'pinSet': false, 'locked': false});
    }));
    final status = await api.status();
    expect(seen.method, 'GET');
    expect(seen.url.path, '/student/status');
    expect(seen.headers['Authorization'], 'Bearer id-token');
    expect(status.linked, isTrue);
    expect(status.pinSet, isFalse);
    expect(status.locked, isFalse);
  });

  test('claim sends the three details and returns the record and ticket',
      () async {
    late Map<String, dynamic> body;
    final api = _api(MockClient((request) async {
      body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(request.url.path, '/student/claim');
      return _json({
        'student': {
          'name': 'Mary Anne Banda',
          'studentNumber': 'ADM-JULY26-DNE-024',
          'programType': 'dne',
          'status': 'active',
        },
        'ticket': 'abc.def',
      });
    }));
    final preview = await api.claim(
      studentNumber: 'ADM-JULY26-DNE-024',
      fullNames: 'Mary Anne Banda',
      dateOfBirth: '2001-05-14',
    );
    expect(body, {
      'studentNumber': 'ADM-JULY26-DNE-024',
      'fullNames': 'Mary Anne Banda',
      'dateOfBirth': '2001-05-14',
    });
    expect(preview.name, 'Mary Anne Banda');
    expect(preview.ticket, 'abc.def');
  });

  test('a mismatch, a taken number, a wrong PIN and a lockout keep their status',
      () async {
    for (final status in [401, 403, 409, 429]) {
      final api = _api(MockClient(
        (_) async => _json({'error': 'No.'}, status),
      ));
      await expectLater(
        api.verifyPin('123456'),
        throwsA(
          isA<StudentAccountFailure>()
              .having((e) => e.status, 'status', status)
              .having((e) => e.message, 'message', 'No.'),
        ),
      );
    }
  });

  test('the PIN goes only in the body of the two PIN calls', () async {
    final urls = <String>[];
    final bodies = <String>[];
    final api = _api(MockClient((request) async {
      urls.add(request.url.toString());
      bodies.add(request.body);
      return _json({'ok': true});
    }));
    await api.setPin('123456');
    await api.verifyPin('654321');
    expect(urls.any((u) => u.contains('123456') || u.contains('654321')), isFalse);
    expect(bodies, ['{"pin":"123456"}', '{"pin":"654321"}']);
  });

  test('accept sends the ticket and sign-out posts to /student/signout',
      () async {
    final seen = <String>[];
    final api = _api(MockClient((request) async {
      seen.add('${request.method} ${request.url.path} ${request.body}');
      return _json({'ok': true});
    }));
    await api.acceptClaim('t.k');
    await api.endSession();
    expect(seen, [
      'POST /student/claim/accept {"ticket":"t.k"}',
      'POST /student/signout {}',
    ]);
  });

  test('no network is status 0, not a refusal', () async {
    final api = _api(MockClient((_) async => throw http.ClientException('x')));
    await expectLater(
      api.status(),
      throwsA(isA<StudentAccountFailure>().having((e) => e.isOffline, 'offline', true)),
    );
  });

  test('without a sign-in nothing is sent', () async {
    var sent = false;
    final api = _api(
      MockClient((_) async {
        sent = true;
        return _json({});
      }),
      token: () async => null,
    );
    await expectLater(api.status(), throwsA(isA<StudentAccountFailure>()));
    expect(sent, isFalse);
  });
}
