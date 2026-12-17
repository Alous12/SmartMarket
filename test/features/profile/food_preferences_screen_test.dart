import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smartmarket/features/auth/data/auth_api.dart';
import 'package:smartmarket/features/auth/presentation/providers/auth_provider.dart';
import 'package:smartmarket/features/profile/presentation/screens/profile_screen.dart';
import 'package:smartmarket/features/users/data/user_api.dart';
import 'package:smartmarket/features/users/presentation/providers/users_providers.dart';

class _Controller extends AuthController {
  _Controller(this.role);

  final String role;

  @override
  Future<AuthSession?> build() async =>
      AuthSession(token: 't', username: 'Ana', role: role);
}

http.Response _json(Object? data, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(status < 300 ? {'data': data} : {'error': data})),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Backend falso: guarda el perfil alimentario que recibe.
class _Backend {
  _Backend({this.selected = const [], this.role = 'user'});

  List<String> selected;
  final String role;
  final saved = <List<String>>[];
  bool missing = false;

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path == '/api/users/me/food-preferences') {
      if (missing) return _json('Ruta no encontrada.', 404);
      if (request.method == 'PUT') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        selected = (body['preferences'] as List).cast<String>();
        saved.add(selected);
      }
      return _json({
        'options': ['Vegetariano', 'Sin gluten', 'Sin maní'],
        'selected': selected,
      });
    }
    if (request.url.path.endsWith('/assistant-settings')) {
      return _json({'prioritize_cheapest': false, 'remember_brands': true});
    }
    return _json({
      'user_id': 7,
      'name': 'Ana',
      'last_name': 'Pérez',
      'email': 'ana@mail.com',
      'role': role,
      'status': true,
    });
  }
}

Future<void> _pumpProfile(WidgetTester tester, _Backend backend) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(() => _Controller(backend.role)),
        userApiProvider.overrideWithValue(
          UserApi(
            client: MockClient(backend.handle),
            baseUri: Uri.parse('http://localhost:3000/api'),
            tokenReader: () async => 't',
          ),
        ),
      ],
      child: const MaterialApp(home: ProfileScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Perfil alimentario'));
  await tester.pumpAndSettle();
}

final _save = find.widgetWithText(FilledButton, 'Guardar cambios');

void main() {
  testWidgets('elige de la lista, escribe una propia y guarda ambas', (
    tester,
  ) async {
    final backend = _Backend();
    await _pumpProfile(tester, backend);
    await _open(tester);
    expect(tester.widget<FilledButton>(_save).onPressed, isNull);

    await tester.tap(find.text('Vegetariano'));
    await tester.enterText(find.byType(TextFormField), '  Sin   cilantro ');
    await tester.pump();
    await tester.tap(find.byTooltip('Agregar preferencia'));
    await tester.pump();
    expect(find.widgetWithText(InputChip, 'Sin cilantro'), findsOneWidget);

    await tester.tap(_save);
    await tester.pumpAndSettle();
    expect(backend.saved, [
      ['Vegetariano', 'Sin cilantro'],
    ]);
    expect(find.text('Tu perfil alimentario se guardó.'), findsOneWidget);
  });

  testWidgets('guarda lo escrito aunque no se pulse Agregar', (tester) async {
    final backend = _Backend();
    await _pumpProfile(tester, backend);
    await _open(tester);
    await tester.enterText(find.byType(TextFormField), 'sin GLUTEN');
    await tester.pump();
    await tester.tap(_save);
    await tester.pumpAndSettle();
    // Coincide con una opción de la lista: no se duplica.
    expect(backend.saved, [
      ['Sin gluten'],
    ]);
  });

  testWidgets('muestra lo guardado y permite quitarlo', (tester) async {
    final backend = _Backend(selected: ['Sin maní', 'Sin cilantro']);
    await _pumpProfile(tester, backend);
    await _open(tester);
    await tester.tap(find.byTooltip('Quitar Sin cilantro'));
    await tester.pump();
    await tester.tap(find.text('Sin maní'));
    await tester.pump();
    await tester.tap(_save);
    await tester.pumpAndSettle();
    expect(backend.saved, [<String>[]]);
  });

  testWidgets('con un backend sin esta función avisa y no rompe Perfil', (
    tester,
  ) async {
    await _pumpProfile(tester, _Backend()..missing = true);
    await _open(tester);
    expect(
      find.text('No se pudo cargar tu perfil alimentario.'),
      findsOneWidget,
    );
  });

  testWidgets('el administrador no tiene perfil alimentario', (tester) async {
    await _pumpProfile(tester, _Backend(role: 'admin'));
    expect(find.text('Perfil alimentario'), findsNothing);
  });
}
