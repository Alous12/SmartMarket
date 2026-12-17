import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../domain/entities/user.dart';

/// Backend desplegado en Render. Para desarrollo local usa
/// `--dart-define=API_BASE_URL=http://10.0.2.2:3000/api`.
const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://smartmarket-api-nkhp.onrender.com/api',
);

/// Interruptores de Perfil que ajustan cómo elige el asistente.
class AssistantSettings {
  const AssistantSettings({
    required this.prioritizeCheapest,
    required this.rememberBrands,
  });

  /// El precio manda siempre al sugerir productos.
  final bool prioritizeCheapest;

  /// Se sugieren los productos que el usuario repite.
  final bool rememberBrands;

  factory AssistantSettings.fromJson(Map<String, dynamic> json) =>
      AssistantSettings(
        prioritizeCheapest: json['prioritize_cheapest'] as bool,
        rememberBrands: json['remember_brands'] as bool,
      );
}

/// Perfil alimentario: las opciones de la lista y lo que la persona tiene.
class FoodPreferences {
  const FoodPreferences({required this.options, required this.selected});

  final List<String> options;

  /// Incluye las que escribió la persona, que no están en [options].
  final List<String> selected;

  factory FoodPreferences.fromJson(Map<String, dynamic> json) =>
      FoodPreferences(
        options: (json['options'] as List).cast<String>().toList(),
        selected: (json['selected'] as List).cast<String>().toList(),
      );
}

class UserApiException implements Exception {
  const UserApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UserApi {
  UserApi({
    required http.Client client,
    required Uri baseUri,
    Future<String?> Function()? tokenReader,
  }) : this._internal(client, baseUri, tokenReader);

  UserApi._internal(this._client, Uri baseUri, this._tokenReader)
    : _usersUri = Uri.parse(
        '${baseUri.toString().replaceFirst(RegExp(r'/+$'), '')}/users',
      );

  final http.Client _client;
  final Future<String?> Function()? _tokenReader;
  final Uri _usersUri;
  static const _timeout = Duration(seconds: 10);

  Future<List<User>> getUsers() async {
    final token = await _tokenReader?.call();
    final response = await _send(
      () => _client.get(
        _usersUri,
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      ),
    );
    final body = _decodeResponse(response);
    final data = body['data'];
    if (data is! List) {
      throw const UserApiException('El servidor devolvió una lista inválida.');
    }

    try {
      return data
          .map((item) => User.fromJson(item as Map<String, dynamic>))
          .toList(growable: false);
    } on Object {
      throw const UserApiException('El servidor devolvió usuarios inválidos.');
    }
  }

  Future<User> createUser({
    required String name,
    required String lastName,
    required String email,
    required String password,
  }) async {
    final response = await _send(
      () => _client.post(
        _usersUri,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name,
          'last_name': lastName,
          'email': email,
          'password': password,
        }),
      ),
    );
    final body = _decodeResponse(response);
    try {
      return User.fromJson(body['data'] as Map<String, dynamic>);
    } on Object {
      throw const UserApiException('El servidor devolvió un usuario inválido.');
    }
  }

  /// Datos de la persona con la sesión iniciada.
  Future<User> getProfile() async {
    final response = await _send(
      () async => _client.get(_profileUri, headers: await _authHeaders()),
    );
    return _readUser(_decodeResponse(response));
  }

  /// Cambia nombre, apellido o correo de la persona con la sesión iniciada.
  Future<User> updateProfile({
    String? name,
    String? lastName,
    String? email,
  }) async {
    final response = await _send(
      () async => _client.patch(
        _profileUri,
        headers: await _authHeaders(json: true),
        body: jsonEncode({
          'name': ?name,
          'last_name': ?lastName,
          'email': ?email,
        }),
      ),
    );
    return _readUser(_decodeResponse(response));
  }

  /// Cambia la contraseña; el servidor comprueba primero la actual.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await _send(
      () async => _client.put(
        _profileUri.replace(path: '${_profileUri.path}/password'),
        headers: await _authHeaders(json: true),
        body: jsonEncode({
          'current_password': currentPassword,
          'new_password': newPassword,
        }),
      ),
    );
    // Sin contenido si salió bien; si no, el cuerpo trae el error.
    if (response.statusCode != 204) _decodeResponse(response);
  }

  /// Cambia los datos de otra cuenta (solo admin): `PATCH /users/:userId`.
  /// Solo se envía lo que no es null; `status` en false desactiva la cuenta.
  Future<User> updateUser(
    int userId, {
    String? name,
    String? lastName,
    String? email,
    bool? status,
  }) async {
    final response = await _send(
      () async => _client.patch(
        _usersUri.replace(path: '${_usersUri.path}/$userId'),
        headers: await _authHeaders(json: true),
        body: jsonEncode({
          'name': ?name,
          'last_name': ?lastName,
          'email': ?email,
          'status': ?status,
        }),
      ),
    );
    return _readUser(_decodeResponse(response));
  }

  /// Ajustes del asistente de la persona con la sesión iniciada.
  Future<AssistantSettings> getAssistantSettings() async {
    final response = await _send(
      () async => _client.get(_settingsUri, headers: await _authHeaders()),
    );
    return _readSettings(_decodeResponse(response));
  }

  /// Cambia uno o ambos interruptores; solo se envía lo que no es null.
  Future<AssistantSettings> updateAssistantSettings({
    bool? prioritizeCheapest,
    bool? rememberBrands,
  }) async {
    final response = await _send(
      () async => _client.patch(
        _settingsUri,
        headers: await _authHeaders(json: true),
        body: jsonEncode({
          'prioritize_cheapest': ?prioritizeCheapest,
          'remember_brands': ?rememberBrands,
        }),
      ),
    );
    return _readSettings(_decodeResponse(response));
  }

  /// Dieta, alergias y lo que evita la persona con la sesión iniciada.
  Future<FoodPreferences> getFoodPreferences() async {
    final response = await _send(
      () async => _client.get(_foodUri, headers: await _authHeaders()),
    );
    return _readFood(_decodeResponse(response));
  }

  /// Reemplaza el perfil alimentario completo.
  Future<FoodPreferences> saveFoodPreferences(List<String> preferences) async {
    final response = await _send(
      () async => _client.put(
        _foodUri,
        headers: await _authHeaders(json: true),
        body: jsonEncode({'preferences': preferences}),
      ),
    );
    return _readFood(_decodeResponse(response));
  }

  Uri get _foodUri =>
      _usersUri.replace(path: '${_usersUri.path}/me/food-preferences');

  FoodPreferences _readFood(Map<String, dynamic> body) {
    try {
      return FoodPreferences.fromJson(body['data'] as Map<String, dynamic>);
    } on Object {
      throw const UserApiException(
        'El servidor devolvió preferencias inválidas.',
      );
    }
  }

  Uri get _settingsUri =>
      _usersUri.replace(path: '${_usersUri.path}/me/assistant-settings');

  AssistantSettings _readSettings(Map<String, dynamic> body) {
    try {
      return AssistantSettings.fromJson(body['data'] as Map<String, dynamic>);
    } on Object {
      throw const UserApiException('El servidor devolvió ajustes inválidos.');
    }
  }

  Uri get _profileUri => _usersUri.replace(path: '${_usersUri.path}/me');

  Future<Map<String, String>> _authHeaders({bool json = false}) async {
    final token = await _tokenReader?.call();
    return {
      if (json) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  User _readUser(Map<String, dynamic> body) {
    try {
      return User.fromJson(body['data'] as Map<String, dynamic>);
    } on Object {
      throw const UserApiException('El servidor devolvió un usuario inválido.');
    }
  }

  Future<http.Response> _send(Future<http.Response> Function() send) async {
    try {
      return await send().timeout(_timeout);
    } on SocketException {
      throw const UserApiException(
        'No se pudo conectar con el backend. Verifica la URL y que el servidor esté activo.',
      );
    } on http.ClientException {
      throw const UserApiException(
        'No se pudo conectar con el backend. Verifica la URL y que el servidor esté activo.',
      );
    } on TimeoutException {
      throw const UserApiException(
        'El backend tardó demasiado en responder. Inténtalo de nuevo.',
      );
    }
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const UserApiException(
        'El servidor devolvió una respuesta inválida.',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const UserApiException(
        'El servidor devolvió una respuesta inválida.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded['error'];
      throw UserApiException(
        error is String
            ? error
            : 'La solicitud falló (${response.statusCode}).',
      );
    }
    return decoded;
  }
}
