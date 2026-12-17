import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smartmarket/core/theme/app_theme.dart';
import 'package:smartmarket/features/assistant/data/assistant_api.dart';
import 'package:smartmarket/features/assistant/domain/entities/recipe_availability.dart';
import 'package:smartmarket/features/assistant/presentation/providers/assistant_providers.dart';
import 'package:smartmarket/features/assistant/presentation/screens/assistant_screen.dart';
import 'package:smartmarket/features/assistant/presentation/widgets/plan_notes.dart';
import 'package:smartmarket/features/assistant/presentation/widgets/shopping_plan.dart';
import 'package:smartmarket/features/auth/data/auth_api.dart';
import 'package:smartmarket/features/auth/presentation/providers/auth_provider.dart';

class _SignedIn extends AuthController {
  @override
  Future<AuthSession?> build() async =>
      const AuthSession(token: 't', username: 'Ana', role: 'user');
}

http.Response _json(Object? data, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode({'data': data})),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> _availability({double? budget}) => {
  'branch_id': 2,
  'budget': budget,
  'food_preferences': ['Vegetariano'],
  'items': [
    {
      'item_id': 1,
      'name': 'Arroz',
      'availability': 'AVAILABLE',
      'other_branches': <Object?>[],
      'substitutes': <Object?>[],
      'blocked_by': null,
      'product_options': [
        {
          'product_id': 10,
          'branch_id': 2,
          'branch_name': 'Piloto',
          'name': 'Arroz popular',
          'price': 17.4,
          'unit_of_measure': 'unidad',
          'ingredient_name': 'Arroz',
          'is_substitute': false,
          'selected': false,
        },
      ],
    },
    {
      'item_id': 2,
      'name': 'Pollo',
      'availability': 'UNAVAILABLE',
      'other_branches': <Object?>[],
      'substitutes': <Object?>[],
      'blocked_by': 'Vegetariano',
      'product_options': <Object?>[],
    },
  ],
  'routes': [
    {
      'branch_id': 2,
      'branch_name': 'Piloto',
      'model_3d_url': null,
      'missing': ['Pollo'],
      'stops': [
        {
          'item_id': 1,
          'ingredient_name': 'Arroz',
          'product_id': 10,
          'product_name': 'Arroz popular',
          'is_substitute': false,
        },
      ],
    },
  ],
};

Future<List<Map<String, dynamic>>> _pump(
  WidgetTester tester, {
  double? budget,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final sent = <Map<String, dynamic>>[];
  final client = MockClient((request) async {
    if (request.method == 'POST') {
      sent.add(jsonDecode(request.body) as Map<String, dynamic>);
      return _json({
        'request_id': 1,
        'prompt': 'Arroz con pollo',
        'status': 'PROCESSING',
      }, 201);
    }
    if (request.url.path.endsWith('/availability')) {
      return _json(_availability(budget: budget));
    }
    if (request.url.path.endsWith('/models')) return _json(<Object?>[]);
    return _json({
      'request_id': 1,
      'prompt': 'Arroz con pollo',
      'status': 'COMPLETED',
      'recipe_name': 'Arroz vegetariano',
      'ingredients': <Object?>[],
    });
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(_SignedIn.new),
        assistantApiProvider.overrideWithValue(
          AssistantApi(
            client: client,
            baseUri: Uri.parse('http://localhost:3000/api'),
          ),
        ),
        assistantBranchIdProvider.overrideWith((ref) => Future.value(2)),
        assistantPollIntervalProvider.overrideWithValue(Duration.zero),
      ],
      child: MaterialApp(
        theme: AppTheme.current,
        home: const AssistantScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return sent;
}

Future<void> _ask(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField), 'Arroz con pollo');
  await tester.tap(find.byTooltip('Enviar'));
  await tester.pumpAndSettle();
}

void main() {
  test(
    'lee el monto con coma o punto y rechaza lo que no es un presupuesto',
    () {
      expect(parseBudget('80'), 80);
      expect(parseBudget(' 80,5 '), 80.5);
      expect(parseBudget('80.50'), 80.5);
      for (final text in ['', '0', '1.2.3', ',', '9999999']) {
        expect(parseBudget(text), isNull, reason: text);
      }
    },
  );

  test('explica que un ingrediente no va con el perfil', () {
    final availability = RecipeAvailability.fromJson(_availability());
    final rows = planRows(availability, availability.routes.first);
    expect(rows.last.status, PlanStatus.missing);
    expect(rows.last.detail, 'No va con tu perfil: Vegetariano');
    expect(planTotal(rows), 17.4);
  });

  testWidgets('sin presupuesto no lo envía ni lo muestra', (tester) async {
    final sent = await _pump(tester);
    await _ask(tester);
    expect(sent.single.containsKey('budget'), isFalse);
    expect(find.byType(BudgetStatus), findsNothing);
    expect(find.text('Según tu perfil: Vegetariano'), findsOneWidget);
  });

  testWidgets('fija el presupuesto, lo envía y avisa si alcanza', (
    tester,
  ) async {
    final sent = await _pump(tester, budget: 20.5);
    await tester.ensureVisible(find.text('Presupuesto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Presupuesto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Monto'), '0');
    await tester.tap(find.text('Usar'));
    await tester.pump();
    expect(find.text('Escribe un monto mayor que 0.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Monto'), '20,5');
    await tester.tap(find.text('Usar'));
    await tester.pumpAndSettle();
    expect(find.text('Hasta Bs 20,50'), findsOneWidget);

    await _ask(tester);
    expect(sent.single['budget'], 20.5);
    expect(find.text('Dentro de tus Bs 20,50'), findsOneWidget);

    await tester.ensureVisible(find.text('Hasta Bs 20,50'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hasta Bs 20,50'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    expect(find.text('Presupuesto'), findsOneWidget);
  });

  testWidgets('la lista de compras dice cuánto se pasa del presupuesto', (
    tester,
  ) async {
    await _pump(tester, budget: 10);
    await _ask(tester);
    final open = find.text('Ver lista de compras');
    await tester.ensureVisible(open);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('Lista de compras'), findsOneWidget);
    expect(find.text('Te pasas Bs 7,40 de Bs 10,00'), findsOneWidget);
    expect(find.text('No va con tu perfil: Vegetariano'), findsOneWidget);
  });
}
