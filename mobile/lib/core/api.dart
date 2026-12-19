import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'config.dart';

/// A failed request. [code] is the server's error code, or one of: network, invalid_input, server_error.
class ApiException implements Exception {
  const ApiException(this.code, [this.body]);
  final String code;
  final Map<String, dynamic>? body;

  @override
  String toString() => 'ApiException($code)';
}

class Tokens {
  const Tokens(this.access, this.refresh);
  final String access;
  final String refresh;
}

abstract interface class TokenStore {
  Future<Tokens?> read();
  Future<void> write(Tokens? tokens);
}

class SecureTokenStore implements TokenStore {
  static const _key = 'tokens';
  final _storage = const FlutterSecureStorage();

  @override
  Future<Tokens?> read() async {
    final value = await _storage.read(key: _key);
    if (value == null) return null;
    final json = jsonDecode(value) as Map<String, dynamic>;
    return Tokens(json['access'] as String, json['refresh'] as String);
  }

  @override
  Future<void> write(Tokens? tokens) => tokens == null
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: jsonEncode({'access': tokens.access, 'refresh': tokens.refresh}));
}

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());
final httpClientProvider = Provider<http.Client>((ref) => http.Client());
final apiProvider = Provider((ref) => Api(ref.watch(httpClientProvider), ref.watch(tokenStoreProvider)));

class Api {
  Api(this._http, this._store);

  /// Long, because the free test server needs about a minute to wake up.
  static const _timeout = Duration(seconds: 90);

  final http.Client _http;
  final TokenStore _store;
  Tokens? _tokens;
  Future<void>? _refreshing;

  /// Sent as X-Branch-Id with every request.
  String? branchId;

  /// Called when the login expired or access to the branch was taken away.
  void Function()? onSessionLost;

  /// Loads the saved login. False if there is none.
  Future<bool> restore() async => (_tokens ??= await _store.read()) != null;

  /// Logs in with the token pair returned by [path].
  Future<void> authenticate(String path, Map<String, dynamic> body) async {
    final response = await _request('POST', path, body, null);
    await _save(_tokensFrom(_decode(response)));
  }

  Future<void> logOut() => _save(null);

  Future<dynamic> get(String path) => _send('GET', path, null);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body);
  Future<dynamic> put(String path, [Object? body]) => _send('PUT', path, body);
  Future<dynamic> delete(String path) => _send('DELETE', path, null);

  Future<dynamic> _send(String method, String path, Object? body) async {
    final used = _tokens;
    var response = await _request(method, path, body, used);
    if (response.statusCode == 401 && used != null) {
      // Another request may have renewed the tokens meanwhile; then only the retry is needed.
      if (identical(_tokens, used)) await (_refreshing ??= _refresh(used).whenComplete(() => _refreshing = null));
      response = await _request(method, path, body, _tokens);
    }
    try {
      return _decode(response);
    } on ApiException catch (e) {
      if (e.code == 'no_branch_access') onSessionLost?.call();
      rethrow;
    }
  }

  /// A refresh token works only once, so simultaneous requests must share a single refresh.
  Future<void> _refresh(Tokens expired) async {
    final response = await _request('POST', '/auth/refresh', {'refreshToken': expired.refresh}, null);
    if (response.statusCode == 401) {
      await _save(null);
      onSessionLost?.call();
      throw const ApiException('session_expired');
    }
    await _save(_tokensFrom(_decode(response)));
  }

  Future<http.Response> _request(String method, String path, Object? body, Tokens? tokens) async {
    final request = http.Request(method, Uri.parse('$apiUrl$path'));
    if (tokens != null) request.headers['Authorization'] = 'Bearer ${tokens.access}';
    if (branchId case final id?) request.headers['X-Branch-Id'] = id;
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      return await _http.send(request).then(http.Response.fromStream).timeout(_timeout);
    } on Exception {
      throw const ApiException('network');
    }
  }

  static dynamic _decode(http.Response response) {
    dynamic json;
    try {
      json = response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      json = null; // For example an HTML error page from a proxy.
    }
    if (response.statusCode < 300) return json;
    final body = json is Map<String, dynamic> ? json : null;
    final fallback = response.statusCode == 400 ? 'invalid_input' : 'server_error';
    throw ApiException(body?['code'] as String? ?? fallback, body);
  }

  static Tokens _tokensFrom(dynamic json) => Tokens(json['accessToken'] as String, json['refreshToken'] as String);

  Future<void> _save(Tokens? tokens) {
    _tokens = tokens;
    return _store.write(tokens);
  }
}
