import '../../../core/auth/api_error.dart';
import 'platform_models.dart';
import 'platform_repositories.dart';

/// In-memory sign-in for `PLATFORM_MOCK=true` and the tests.
///
/// Accounts (PLAN exit test 1): `superadmin@platform.local` / `Platform@123` (Super Admin) and
/// `support@platform.local` / `Support@123` (Support). The first sign-in of an account enrols an authenticator
/// (any app can scan the QR or use the secret); every account then accepts the code [validCode]. Five wrong
/// codes in a row lock the account (`TOO_MANY_ATTEMPTS`).
class MockPlatformAuthRepository implements PlatformAuthRepository {
  MockPlatformAuthRepository();

  static const validCode = '123456';
  static const secret = 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP';

  static final _accounts = <String, _Account>{
    'superadmin@platform.local': const _Account('Platform@123', PlatformRoles.superAdmin, 'Ravi', 'pu-1'),
    'support@platform.local': const _Account('Support@123', PlatformRoles.support, 'Meera', 'pu-2'),
  };

  final Set<String> _enrolled = {};
  final Set<String> _trusted = {};
  final Map<String, String> _challenges = {};
  final Map<String, bool> _challengeNeedsEnrol = {};
  int _failures = 0;
  int _seq = 0;

  PlatformUser _userOf(String email) {
    final a = _accounts[email]!;
    return PlatformUser(id: a.id, email: email, role: a.role, name: a.name);
  }

  PlatformAuthResult _result(String email, {String? trust}) => PlatformAuthResult(
        accessToken: 'mock-access-${++_seq}',
        refreshToken: 'mock-refresh-$_seq',
        user: _userOf(email),
        trustToken: trust,
      );

  @override
  Future<PlatformLoginResult> login(String email, String password) async {
    final key = email.trim().toLowerCase();
    final account = _accounts[key];
    if (account == null || account.password != password) {
      throw const ApiError(status: 401, code: 'INVALID_CREDENTIALS', message: 'Wrong email or password.');
    }
    if (_trusted.contains(key)) {
      return PlatformLoginResult(step: PlatformLoginSteps.done, auth: _result(key));
    }
    final challenge = 'mock-challenge-${++_seq}';
    _challenges[challenge] = key;
    final needsEnrol = !_enrolled.contains(key);
    _challengeNeedsEnrol[challenge] = needsEnrol;
    if (needsEnrol) {
      return PlatformLoginResult(
        step: PlatformLoginSteps.totpEnrol,
        challenge: challenge,
        enrolSecret: secret,
        otpauthUrl: 'otpauth://totp/Pub%20ERP%20platform:$key?secret=$secret&issuer=Pub%20ERP%20platform',
      );
    }
    return PlatformLoginResult(step: PlatformLoginSteps.totpRequired, challenge: challenge);
  }

  @override
  Future<PlatformAuthResult> verify(String challenge, String code, {bool trustBrowser = false}) async {
    final email = _challenges[challenge];
    if (email == null) {
      throw const ApiError(status: 401, code: 'CHALLENGE_EXPIRED', message: 'Start again.');
    }
    if (_failures >= 5) {
      throw const ApiError(status: 429, code: 'TOO_MANY_ATTEMPTS', message: 'Too many attempts. Try again in 15 minutes.');
    }
    if (code != validCode) {
      _failures++;
      throw const ApiError(status: 401, code: 'TOTP_INVALID', message: 'Invalid code.');
    }
    _failures = 0;
    _enrolled.add(email);
    _challenges.remove(challenge);
    if (trustBrowser) _trusted.add(email);
    return _result(email, trust: trustBrowser ? 'mock-trust-$email' : null);
  }

  @override
  Future<void> logout(String? refreshToken) async {}

  @override
  Future<PlatformUser> me() async => _userOf('superadmin@platform.local');
}

class _Account {
  const _Account(this.password, this.role, this.name, this.id);

  final String password;
  final String role;
  final String name;
  final String id;
}
