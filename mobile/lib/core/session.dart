import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api.dart';
import 'models.dart';
import 'push.dart';

/// Who is logged in and where they work. Null while logged out.
class Session {
  const Session(this.memberships);
  final List<Membership> memberships;

  /// The branch the app works in. Choosing between several branches comes later.
  Membership? get active => memberships.where((m) => m.isActive).firstOrNull;
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Session?>(SessionNotifier.new);

class SessionNotifier extends AsyncNotifier<Session?> {
  Api get _api => ref.read(apiProvider);

  @override
  Future<Session?> build() async {
    _api.onSessionLost = ref.invalidateSelf;
    if (await _api.restore()) return _load();
    ref.read(pushRegistrationProvider).forget();
    return null;
  }

  Future<void> logIn(String email, String password) =>
      _authenticate('/auth/login', {'email': email, 'password': password});

  Future<void> register(String fullName, String email, String password) =>
      _authenticate('/auth/register', {'fullName': fullName, 'email': email, 'password': password});

  Future<void> logOut() async {
    await ref.read(pushRegistrationProvider).stop();
    await _api.logOut();
    _api.branchId = null;
    state = const AsyncData(null);
  }

  Future<void> createOrganization(String organizationName, String branchName) async {
    await _api.post('/organizations', {'organizationName': organizationName, 'branchName': branchName});
    await reload();
  }

  Future<void> join(String code, Role role) async {
    await _api.post('/memberships/join', {'joinCode': code, 'role': role.api});
    await reload();
  }

  /// Unlike invalidating, throws to the caller and keeps the current screen when it fails.
  Future<void> reload() async => state = AsyncData(await _load());

  Future<void> _authenticate(String path, Map<String, dynamic> body) async {
    await _api.authenticate(path, body);
    await reload();
  }

  Future<Session> _load() async {
    final session = Session(parseList(await _api.get('/memberships'), Membership.fromJson));
    _api.branchId = session.active?.branchId;
    unawaited(ref.read(pushRegistrationProvider).start());
    return session;
  }
}
