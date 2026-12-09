import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../data/database.dart';

/// Imagem do produto com carregamento sob demanda e cache em memória
/// limitado ao tamanho exibido.
class ProductThumb extends StatelessWidget {
  const ProductThumb({super.key, this.image, this.size = 56, this.full = false, this.label = ''});

  final ProductImage? image;
  final double size;
  final bool full;
  final String label;

  @override
  Widget build(BuildContext context) {
    final path = full ? (image?.localPath ?? image?.thumbPath) : (image?.thumbPath ?? image?.localPath);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cache = (size * dpr).round();
    Widget child;
    if (path == null || path.isEmpty) {
      child = _placeholder();
    } else if (path.startsWith('asset:')) {
      child = Image.asset(path.substring(6),
          fit: BoxFit.cover, cacheWidth: cache, errorBuilder: (_, _, _) => _placeholder());
    } else {
      child = Image.file(File(path),
          fit: BoxFit.cover, cacheWidth: cache, errorBuilder: (_, _, _) => _placeholder());
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(size > 120 ? 20 : 12),
      child: SizedBox(width: size, height: size, child: child),
    );
  }

  Widget _placeholder() {
    final initials = label.trim().isEmpty
        ? ''
        : label.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
    return Container(
      color: EssenceColors.goldSoft,
      alignment: Alignment.center,
      child: initials.isEmpty
          ? Icon(Icons.spa_outlined, color: EssenceColors.gold, size: size * 0.45)
          : Text(initials,
              style: TextStyle(
                  color: EssenceColors.plum, fontWeight: FontWeight.w700, fontSize: size * 0.3)),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, required this.child, this.trailing, this.padding});
  final String? title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding ?? const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Expanded(
                    child: Text(title!,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700, color: EssenceColors.ink)),
                  ),
                  ?trailing,
                ]),
              ),
            child,
          ],
        ),
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.icon, this.color});
  final String label;
  final String value;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? EssenceColors.plum;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) Icon(icon, color: c, size: 20),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c)),
            ),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.copyable = false});
  final String label;
  final String value;
  final bool copyable;

  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 130,
              child: Text(label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.black54))),
          Expanded(child: SelectableText(value)),
          if (copyable)
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                showSnack(context, 'Copiado');
              },
              child: const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Icon(Icons.copy, size: 16, color: Colors.black45),
              ),
            ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message = '', this.action});
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56, color: EssenceColors.gold),
          const SizedBox(height: 12),
          Text(title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          if (message.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      ),
    );
  }
}

/// Campo monetário (aceita "12,50", "R$ 12,50" ou "12.50").
class MoneyField extends StatelessWidget {
  const MoneyField({super.key, required this.controller, required this.label, this.required = false, this.onChanged});
  final TextEditingController controller;
  final String label;
  final bool required;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: InputDecoration(labelText: label, prefixText: r'R$ '),
      onChanged: onChanged,
      validator: (v) {
        if ((v ?? '').trim().isEmpty) return required ? 'Obrigatório' : null;
        return Money.parse(v) == null ? 'Valor inválido' : null;
      },
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, {super.key, this.color = EssenceColors.plum});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w700)),
      );
}

String statusLabel(CommercialStatus s) => switch (s) {
      CommercialStatus.ativo => 'Ativo',
      CommercialStatus.descontinuado => 'Descontinuado',
      CommercialStatus.desconhecido => 'Situação desconhecida',
    };

Color statusColor(CommercialStatus s) => switch (s) {
      CommercialStatus.ativo => EssenceColors.success,
      CommercialStatus.descontinuado => EssenceColors.danger,
      CommercialStatus.desconhecido => Colors.black54,
    };

void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? EssenceColors.danger : EssenceColors.ink,
      behavior: SnackBarBehavior.floating,
    ));
}

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String message, String confirm = 'Confirmar'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(confirm)),
      ],
    ),
  );
  return r ?? false;
}

String formatQty(int q) => q == 1 ? '1 unidade' : '$q unidades';
String moneyOrDash(int? c) => c == null ? '—' : Money.format(c);

/// Campo de texto com sugestões (fornecedores, marcas…).
class SuggestField extends StatefulWidget {
  const SuggestField({super.key, required this.controller, required this.label, required this.suggestions, this.validator});
  final TextEditingController controller;
  final String label;
  final Iterable<String> suggestions;
  final FormFieldValidator<String>? validator;

  @override
  State<SuggestField> createState() => _SuggestFieldState();
}

class _SuggestFieldState extends State<SuggestField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (t) {
        final q = t.text.toLowerCase();
        return widget.suggestions.where((s) => q.isEmpty || s.toLowerCase().contains(q)).take(8);
      },
      fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
        controller: ctrl,
        focusNode: focus,
        validator: widget.validator,
        decoration: InputDecoration(labelText: widget.label),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 360),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final o in options) ListTile(dense: true, title: Text(o), onTap: () => onSelected(o)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// Máscara de data: o usuário digita só os números (ddmmaaaa) e as barras
/// são inseridas automaticamente ("12122028" → "12/12/2028").
class DateMaskFormatter extends TextInputFormatter {
  const DateMaskFormatter();

  static String _digits(String s) => s.replaceAll(RegExp(r'\D'), '');

  /// Formata até 8 dígitos como dd/mm/aaaa.
  static String mask(String digits, {bool trailingSlash = false}) {
    final d = digits.length > 8 ? digits.substring(0, 8) : digits;
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 2 || i == 4) b.write('/');
      b.write(d[i]);
    }
    // Ao completar o dia ou o mês, a barra já aparece.
    if (trailingSlash && (d.length == 2 || d.length == 4)) b.write('/');
    return b.toString();
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = _digits(newValue.text);
    final oldDigits = _digits(oldValue.text);
    final deleting = newValue.text.length < oldValue.text.length;
    // Apagar uma barra apaga também o número anterior a ela.
    if (deleting && digits.length == oldDigits.length && digits.isNotEmpty) {
      digits = digits.substring(0, digits.length - 1);
    }
    final text = mask(digits, trailingSlash: !deleting);
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Campo de data digitável (dd/mm/aaaa com barras automáticas) e com
/// calendário opcional no ícone.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.controller,
    required this.label,
    this.required = false,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final bool required;
  final ValueChanged<String>? onChanged;

  static final _complete = RegExp(r'^\d{2}/\d{2}/(\d{2}|\d{4})$');

  /// Data digitada, ou null se vazia/inválida.
  static DateTime? valueOf(TextEditingController c) =>
      _complete.hasMatch(c.text.trim()) ? Dates.parse(c.text) : null;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final current = valueOf(controller);
    final d = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 20),
      locale: const Locale('pt', 'BR'),
    );
    if (d != null) {
      controller.text = Dates.format(d);
      onChanged?.call(controller.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: const [DateMaskFormatter()],
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: 'dd/mm/aaaa',
        suffixIcon: IconButton(
          icon: const Icon(Icons.calendar_month_outlined),
          tooltip: 'Abrir calendário',
          onPressed: () => _pick(context),
        ),
      ),
      validator: (v) {
        final t = (v ?? '').trim();
        if (t.isEmpty) return required ? 'Obrigatório' : null;
        if (!_complete.hasMatch(t) || Dates.parse(t) == null) return 'Data inválida';
        return null;
      },
    );
  }
}
