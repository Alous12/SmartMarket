import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/format/currency.dart';
import '../../../../core/theme/app_theme.dart';

/// Compara el total estimado con el presupuesto de la petición.
class BudgetStatus extends StatelessWidget {
  const BudgetStatus({super.key, required this.total, required this.budget});

  final double total;
  final double budget;

  @override
  Widget build(BuildContext context) {
    // En centavos: la suma de precios decimales puede traer restos mínimos.
    final left = (budget * 100).round() - (total * 100).round();
    final fits = left >= 0;
    return Text(
      fits
          ? 'Dentro de tus ${formatBs(budget)}'
          : 'Te pasas ${formatBs(-left / 100)} de ${formatBs(budget)}',
      style: TextStyle(
        color: fits ? AppTheme.green : AppTheme.danger,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

/// Recuerda qué perfil alimentario se aplicó a la lista.
class FoodProfileNote extends StatelessWidget {
  const FoodProfileNote({super.key, required this.preferences});

  final List<String> preferences;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.restaurant_rounded, size: 18, color: AppTheme.green),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Según tu perfil: ${preferences.join(', ')}',
            style: TextStyle(color: AppTheme.muted, fontSize: 14, height: 1.3),
          ),
        ),
      ],
    );
  }
}

/// Resultado de [showBudgetDialog]; [budget] es null si se quitó.
class BudgetChoice {
  const BudgetChoice(this.budget);

  final double? budget;
}

const _maxBudget = 100000;

/// Monto escrito como `80`, `80,5` o `80.50`; null si no es válido.
double? parseBudget(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value != null && value > 0 && value <= _maxBudget ? value : null;
}

/// Pide el presupuesto de la compra. Devuelve null si se cancela.
Future<BudgetChoice?> showBudgetDialog(BuildContext context, double? current) =>
    showDialog<BudgetChoice>(
      context: context,
      builder: (_) => _BudgetDialog(current: current),
    );

class _BudgetDialog extends StatefulWidget {
  const _BudgetDialog({required this.current});

  final double? current;

  @override
  State<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<_BudgetDialog> {
  late final _amount = TextEditingController(
    text: switch (widget.current) {
      null => '',
      final value when value == value.roundToDouble() =>
        value.toInt().toString(),
      final value => value.toStringAsFixed(2).replaceAll('.', ','),
    },
  );
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    final budget = parseBudget(_amount.text);
    if (budget == null) {
      setState(() => _error = 'Escribe un monto mayor que 0.');
      return;
    }
    Navigator.pop(context, BudgetChoice(budget));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Presupuesto'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'El asistente buscará no pasarse de este monto y te avisará si no alcanza.',
            style: TextStyle(color: AppTheme.muted, fontSize: 15),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              LengthLimitingTextInputFormatter(9),
            ],
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Monto',
              prefixText: '$currencySymbol ',
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            onPressed: () => Navigator.pop(context, const BudgetChoice(null)),
            child: const Text('Quitar'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        TextButton(onPressed: _submit, child: const Text('Usar')),
      ],
    );
  }
}
