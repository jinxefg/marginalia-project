import 'package:flutter_test/flutter_test.dart';
import 'package:marginalia/sync/auth_errors.dart';

void main() {
  group('friendlyAuthError', () {
    test('email rate limit explains the hourly cap and offers the password path', () {
      final msg = friendlyAuthError(Exception(
          'AuthApiException(message: email rate limit exceeded, statusCode: 429, code: over_email_send_rate_limit)'));
      expect(msg, contains('hourly send limit'));
      expect(msg, contains('password'));
      expect(msg, isNot(contains('AuthApiException')));
    });

    test('wrong password says where passwords come from', () {
      final msg = friendlyAuthError(Exception(
          'AuthApiException(message: Invalid login credentials, statusCode: 400)'));
      expect(msg, contains('didn’t match'));
      expect(msg, contains('Account tab'));
    });

    test('short password rule is restated plainly', () {
      final msg = friendlyAuthError(Exception(
          'AuthApiException(message: Password should be at least 6 characters.)'));
      expect(msg, 'Passwords need at least 6 characters.');
    });

    test('network failures read as connectivity, not code', () {
      for (final raw in [
        'ClientException: Failed to fetch, uri=https://x.supabase.co',
        'SocketException: Failed host lookup: x.supabase.co',
      ]) {
        expect(friendlyAuthError(Exception(raw)), contains('connection'));
      }
    });

    test('unknown errors pass through untouched', () {
      final e = Exception('something novel');
      expect(friendlyAuthError(e), '$e');
    });
  });
}
