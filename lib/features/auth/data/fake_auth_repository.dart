import '../../../core/storage/session_storage.dart';
import '../../../data/fake/fake_account_store.dart';
import '../../../data/fake/sample_data.dart';
import '../domain/auth_repository.dart';
import '../domain/user.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/utils/validators.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({
    required this._storage,
    FakeAccountStore? store,
    this.delay = const Duration(milliseconds: 800),
  }) : _store = store ?? FakeAccountStore();

  static const invalidCredentialsMessage = AppTeks.kredensialSalah;
  static const accountTakenMessage = AppTeks.akunSudahAda;

  final SessionStorage _storage;
  final FakeAccountStore _store;
  final Duration delay;
  String? _currentUserId;

  /// Selalu dibaca dari store, jadi perubahan status langsung terlihat.
  @override
  User? get currentUser =>
      _currentUserId == null ? null : _store.byId(_currentUserId!)?.user;

  @override
  Stream<User?> pantauUser() => const Stream.empty();

  /// Akun contoh dianggap sudah memverifikasi email kampusnya.
  @override
  bool get emailTerverifikasi => true;

  @override
  Future<void> kirimUlangVerifikasiEmail() async {}

  @override
  Future<bool> periksaVerifikasiEmail() async => true;

  Future<User> _startSession(User user) async {
    await _storage.saveSession(user.id);
    _currentUserId = user.id;
    return user;
  }

  @override
  Future<User> login(String identifier, String password) async {
    await Future<void>.delayed(delay);
    final account = _store.byIdentifier(identifier);
    if (account == null || account.password != password) {
      throw const AuthException(invalidCredentialsMessage);
    }
    return _startSession(account.user);
  }

  @override
  Future<User> register({
    required String nama,
    required String nim,
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(delay);
    if (_store.nimTaken(nim)) {
      throw const AuthException(accountTakenMessage, field: AuthField.nim);
    }
    if (_store.emailTaken(email)) {
      throw const AuthException(accountTakenMessage, field: AuthField.email);
    }
    final user = User(
      id: 'usr-${(_store.length + 1).toString().padLeft(3, '0')}',
      nama: nama.trim(),
      nim: nim.trim(),
      email: email.trim().toLowerCase(),
    );
    _store.add(SampleAccount(user: user, password: password));
    return _startSession(user);
  }

  @override
  Future<User?> restoreSession() async {
    final id = _storage.sessionUserId;
    if (id == null) return null;
    final account = _store.byId(id);
    if (account == null) {
      // Akun hasil daftar hanya hidup di memori; sesinya tidak bisa dipulihkan.
      await _storage.clearSession();
      return null;
    }
    _currentUserId = id;
    return account.user;
  }

  @override
  Future<void> logout() async {
    await Future<void>.delayed(delay ~/ 4);
    await _storage.clearSession();
    _currentUserId = null;
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    await Future<void>.delayed(delay);
    if (AuthValidators.campusEmail(email) != null) {
      throw const AuthException('Pakai email @students.usu.ac.id',
          field: AuthField.email);
    }
    final account = _store.byIdentifier(email);
    if (account != null) _store.buatTokenReset(account.user.id);
  }

  @override
  Future<void> resetPassword(String token, String passwordBaru) async {
    await Future<void>.delayed(delay);
    final masalah = AuthValidators.newPassword(passwordBaru);
    if (masalah != null) throw AuthException(masalah);
    final userId = _store.pakaiTokenReset(token);
    if (userId == null) {
      throw const AuthException(
          'Tautan reset ini tidak berlaku. Minta tautan baru, ya.');
    }
    _store.updatePassword(userId, passwordBaru);
  }

  @override
  Future<void> hapusAkun() async {
    await Future<void>.delayed(delay);
    final id = _currentUserId;
    if (id == null) throw const AuthException(AppTeks.sesiHabis);
    _store.remove(id);
    await _storage.clearSession();
    _currentUserId = null;
  }

  @override
  Future<User> updateProfile({
    required String nama,
    String? bio,
    required WarnaAvatar warnaAvatar,
  }) async {
    await Future<void>.delayed(delay);
    final user = currentUser;
    if (user == null) throw const AuthException(AppTeks.sesiHabis);
    final namaBersih = nama.trim();
    if (namaBersih.length < 3 || namaBersih.length > 40) {
      throw const AuthException('Nama 3–40 karakter, ya.');
    }
    final bioBersih = bio?.trim() ?? '';
    if (bioBersih.length > maksBio) {
      throw const AuthException('Bio maksimal $maksBio karakter.');
    }
    return _store.updateUser(user.copyWith(
      nama: namaBersih,
      bio: bioBersih.isEmpty ? null : bioBersih,
      warnaAvatar: warnaAvatar,
    ));
  }
}
