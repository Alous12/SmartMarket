import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/empty_or_error_state.dart';
import '../../../../core/widgets/section_label.dart';
import '../../../../core/widgets/sm_buttons.dart';
import '../../../../core/widgets/sm_text_field.dart';
import '../../../users/data/user_api.dart';
import '../../../users/presentation/providers/users_providers.dart';

/// Perfil alimentario guardado y las opciones que ofrece el backend.
final foodPreferencesProvider = FutureProvider.autoDispose<FoodPreferences>(
  (ref) => ref.watch(userApiProvider).getFoodPreferences(),
  retry: (count, error) => null,
);

/// «Perfil alimentario»: dieta, alergias y lo que la persona evita. Se elige de
/// la lista o se escribe. Devuelve true si se guardaron cambios.
class FoodPreferencesScreen extends ConsumerStatefulWidget {
  const FoodPreferencesScreen({super.key});

  @override
  ConsumerState<FoodPreferencesScreen> createState() =>
      _FoodPreferencesScreenState();
}

class _FoodPreferencesScreenState extends ConsumerState<FoodPreferencesScreen> {
  final _custom = TextEditingController();

  /// Selección en pantalla; null hasta que la persona cambie algo.
  List<String>? _selected;
  bool _saving = false;
  String? _fieldError;

  @override
  void initState() {
    super.initState();
    _custom.addListener(
      () => setState(() {
        _fieldError = null;
      }),
    );
  }

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  void _toggle(List<String> current, String label) => setState(() {
    _selected = current.contains(label)
        ? [
            for (final entry in current)
              if (entry != label) entry,
          ]
        : [...current, label];
  });

  /// Agrega lo escrito. Si ya existe, usa la opción que corresponde.
  List<String>? _addCustom(FoodPreferences saved, List<String> current) {
    final text = _custom.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length < 2) {
      setState(() => _fieldError = 'Escribe al menos 2 letras.');
      return null;
    }
    bool same(String other) => other.toLowerCase() == text.toLowerCase();
    final label = saved.options.where(same).firstOrNull ?? text;
    final next = current.any(same) ? current : [...current, label];
    _custom.clear();
    setState(() => _selected = next);
    return next;
  }

  Future<void> _save(FoodPreferences saved, List<String> current) async {
    var preferences = current;
    // Lo que quedó escrito sin pulsar «Agregar» también cuenta.
    if (_custom.text.trim().isNotEmpty) {
      final added = _addCustom(saved, current);
      if (added == null) return;
      preferences = added;
    }
    setState(() => _saving = true);
    try {
      await ref.read(userApiProvider).saveFoodPreferences(preferences);
      if (mounted) Navigator.pop(context, true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(foodPreferencesProvider);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: Row(
                children: [
                  const SmBackButton(),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      'Perfil alimentario',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppTheme.ink,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: preferences.when(
                loading: () => Center(
                  child: CircularProgressIndicator(color: AppTheme.green),
                ),
                error: (error, stack) => EmptyOrErrorState(
                  icon: Icons.restaurant_outlined,
                  title: 'No se pudo cargar tu perfil alimentario.',
                  onRetry: () => ref.invalidate(foodPreferencesProvider),
                ),
                data: _form,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(FoodPreferences saved) {
    final selected = _selected ?? saved.selected;
    final custom = [
      for (final label in selected)
        if (!saved.options.contains(label)) label,
    ];
    final changed =
        selected.length != saved.selected.length ||
        !selected.every(saved.selected.contains);
    final hasText = _custom.text.trim().isNotEmpty;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
            children: [
              Text(
                'El asistente adapta tus recetas y deja fuera los productos que no van contigo.',
                style: TextStyle(
                  color: AppTheme.muted,
                  fontSize: 16,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              SectionLabel('Dieta y alergias'),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final option in saved.options)
                    PillChip(
                      label: option,
                      selected: selected.contains(option),
                      onTap: _saving ? null : () => _toggle(selected, option),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              SmTextField(
                label: '¿No está en la lista? Escríbela',
                controller: _custom,
                hintText: 'Ej.: Sin cilantro',
                enabled: !_saving,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                errorText: _fieldError,
                onFieldSubmitted: (_) => _addCustom(saved, selected),
                suffix: IconButton(
                  tooltip: 'Agregar preferencia',
                  onPressed: _saving || !hasText
                      ? null
                      : () => _addCustom(saved, selected),
                  icon: const Icon(Icons.add_rounded),
                ),
              ),
              if (custom.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final label in custom)
                      InputChip(
                        label: Text(label),
                        labelStyle: TextStyle(
                          color: AppTheme.ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                        backgroundColor: AppTheme.tint,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        deleteIconColor: AppTheme.green,
                        deleteButtonTooltipMessage: 'Quitar $label',
                        onDeleted: _saving
                            ? null
                            : () => _toggle(selected, label),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              Text(
                'Si tienes una alergia, revisa siempre la etiqueta: SmartMarket no verifica la composición de los productos.',
                style: TextStyle(
                  color: AppTheme.muted,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(58),
            ),
            onPressed: _saving || (!changed && !hasText)
                ? null
                : () => _save(saved, selected),
            child: Text(_saving ? 'Guardando…' : 'Guardar cambios'),
          ),
        ),
      ],
    );
  }
}
