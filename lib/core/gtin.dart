/// Validação de códigos GTIN (EAN-8, UPC-A, EAN-13, GTIN-14).
class Gtin {
  Gtin._();

  static String clean(String raw) => raw.replaceAll(RegExp(r'[^0-9]'), '');

  static bool isValid(String raw) {
    final code = clean(raw);
    if (code != raw.trim()) return false;
    if (![8, 12, 13, 14].contains(code.length)) return false;
    return checkDigit(code.substring(0, code.length - 1)) ==
        int.parse(code[code.length - 1]);
  }

  /// Dígito verificador GS1 para o corpo informado (sem o dígito final).
  static int checkDigit(String body) {
    var sum = 0;
    for (var i = 0; i < body.length; i++) {
      final digit = int.parse(body[body.length - 1 - i]);
      sum += digit * (i.isEven ? 3 : 1);
    }
    return (10 - sum % 10) % 10;
  }

  /// Formato descritivo do código.
  static String formatOf(String code) {
    if (!isValid(code)) return 'INTERNO';
    if (code.startsWith('2') && code.length == 13) return 'INTERNO';
    switch (code.length) {
      case 8:
        return 'EAN8';
      case 12:
        return 'UPC';
      case 13:
        return 'EAN13';
      default:
        return 'GTIN14';
    }
  }
}
