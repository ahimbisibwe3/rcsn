import 'package:flutter_test/flutter_test.dart';
import 'package:rcsn_mobile_app/data/services/auth_links.dart';

void main() {
  test('with no domain set the standard Firebase email is used', () {
    expect(authActionSettings(invite: true, base: ''), isNull);
    expect(kAuthLinkBase, isEmpty);
  });

  test('an invite and a reset point at the handler with their kind', () {
    final invite = authActionSettings(invite: true, base: 'https://auth.example.org');
    final reset = authActionSettings(invite: false, base: 'https://auth.example.org/');
    expect(invite!.url, 'https://auth.example.org/done?kind=invite');
    expect(reset!.url, 'https://auth.example.org/done?kind=reset');
    expect(invite.handleCodeInApp, isFalse);
  });
}
