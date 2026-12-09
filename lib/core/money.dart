import 'package:intl/intl.dart';

/// Valores monetários são sempre inteiros em centavos.
class Money {
  Money._();

  static final NumberFormat _brl =
      NumberFormat.currency(locale: 'pt_BR', symbol: r'R$', decimalDigits: 2);

  /// Formata centavos em reais: 12345 -> "R$ 123,45".
  static String format(int cents) => _brl.format(cents / 100);

  /// Converte texto digitado ("12,50", "R$ 1.234,56", "10", "10.5") em
  /// centavos. Retorna null quando o texto é vazio ou inválido.
  static int? parse(String? input) {
    if (input == null) return null;
    var s = input.trim().replaceAll(RegExp(r'[R$\s]'), '');
    if (s.isEmpty) return null;
    var negative = false;
    if (s.startsWith('-')) {
      negative = true;
      s = s.substring(1);
    }
    final lastComma = s.lastIndexOf(',');
    final lastDot = s.lastIndexOf('.');
    String intPart;
    String fracPart = '';
    if (lastComma >= 0 && lastComma > lastDot) {
      // Formato brasileiro: 1.234,56
      intPart = s.substring(0, lastComma).replaceAll('.', '');
      fracPart = s.substring(lastComma + 1);
    } else if (lastDot >= 0) {
      final after = s.substring(lastDot + 1);
      final dotCount = '.'.allMatches(s).length;
      if (dotCount == 1 && after.length <= 2) {
        // Decimal com ponto: 10.5 / 10.50
        intPart = s.substring(0, lastDot).replaceAll(',', '');
        fracPart = after;
      } else {
        // Separador de milhar: 1.234 ou 1.234.567
        intPart = s.replaceAll('.', '').replaceAll(',', '');
      }
    } else {
      intPart = s;
    }
    if (intPart.isEmpty) intPart = '0';
    if (!RegExp(r'^\d+$').hasMatch(intPart) ||
        (fracPart.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fracPart))) {
      return null;
    }
    if (fracPart.length > 2) return null;
    fracPart = fracPart.padRight(2, '0');
    final cents = int.parse(intPart) * 100 + int.parse(fracPart);
    return negative ? -cents : cents;
  }

  /// Texto para campos de edição: 1250 -> "12,50".
  static String toInput(int? cents) {
    if (cents == null) return '';
    final neg = cents < 0;
    final abs = cents.abs();
    final s = '${abs ~/ 100},${(abs % 100).toString().padLeft(2, '0')}';
    return neg ? '-$s' : s;
  }
}

/// Indicadores financeiros calculados exclusivamente com inteiros.
class PriceMetrics {
  const PriceMetrics({
    required this.costCents,
    required this.saleCents,
    this.promoCents,
    this.quantity = 0,
    int? investedCents,
  }) : _investedCents = investedCents; // ignore: prefer_initializing_formals

  final int costCents;
  final int saleCents;
  final int? promoCents;
  final int quantity;
  final int? _investedCents;

  bool get hasPromo =>
      promoCents != null && promoCents! > 0 && promoCents! < saleCents;

  /// Preço efetivamente praticado (promocional quando houver).
  int get effectivePriceCents => hasPromo ? promoCents! : saleCents;

  int get unitProfitCents => effectivePriceCents - costCents;

  /// Margem de lucro sobre o preço de venda em pontos-base (1% = 100).
  int? get marginBasisPoints => effectivePriceCents <= 0
      ? null
      : (unitProfitCents * 10000 / effectivePriceCents).round();

  /// Markup sobre o custo em pontos-base.
  int? get markupBasisPoints =>
      costCents <= 0 ? null : (unitProfitCents * 10000 / costCents).round();

  /// Capital investido: custo dos lotes em estoque (ou quantidade × custo).
  int get investedCents => _investedCents ?? quantity * costCents;

  int get potentialRevenueCents => quantity * effectivePriceCents;

  int get potentialProfitCents => potentialRevenueCents - investedCents;

  static String formatBasisPoints(int? bp) {
    if (bp == null) return '—';
    final f = NumberFormat.decimalPatternDigits(locale: 'pt_BR', decimalDigits: 1);
    return '${f.format(bp / 100)}%';
  }
}
