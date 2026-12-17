import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import 'providers/theme_provider.dart';
import 'router/app_router.dart';

class SmartMarketApp extends ConsumerWidget {
  const SmartMarketApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = ref.watch(darkModeProvider);
    // Los colores de AppTheme no avisan al cambiar: se redibuja todo, sin
    // perder el estado de las pantallas ni recargar el mapa 3D.
    ref.listen(darkModeProvider, (_, _) => _rebuildAll(context));
    return MaterialApp.router(
      title: 'SmartMarket',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.current,
      // En oscuro, iconos claros en la barra de estado.
      builder: (context, child) => dark
          ? AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light,
              child: child!,
            )
          : child!,
      scrollBehavior: const _NoStretchScrollBehavior(),
      routerConfig: ref.watch(appRouterProvider),
    );
  }
}

void _rebuildAll(BuildContext context) {
  void visit(Element element) {
    element.markNeedsBuild();
    element.visitChildren(visit);
  }

  context.visitChildElements(visit);
}

/// Las listas se detienen en el borde: sin el estiramiento de Android ni el
/// brillo al llegar al final.
class _NoStretchScrollBehavior extends MaterialScrollBehavior {
  const _NoStretchScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();
}
