import 'package:intl/intl.dart';

class Dates {
  Dates._();

  static final DateFormat _br = DateFormat('dd/MM/yyyy', 'pt_BR');
  static final DateFormat _brTime = DateFormat('dd/MM/yyyy HH:mm', 'pt_BR');

  static String format(DateTime? d) => d == null ? '—' : _br.format(d);
  static String formatTime(DateTime? d) => d == null ? '—' : _brTime.format(d);

  /// Aceita "dd/mm/aaaa", "dd/mm/aa", "aaaa-mm-dd" e "mm/aaaa" (validade).
  static DateTime? parse(String? input) {
    final s = input?.trim() ?? '';
    if (s.isEmpty) return null;
    var m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(s);
    if (m != null) {
      return _safe(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    }
    m = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})$').firstMatch(s);
    if (m != null) {
      var y = int.parse(m[3]!);
      if (y < 100) y += 2000;
      return _safe(y, int.parse(m[2]!), int.parse(m[1]!));
    }
    m = RegExp(r'^(\d{1,2})[/.-](\d{4})$').firstMatch(s);
    if (m != null) {
      // Validade no formato mês/ano: último dia do mês.
      final month = int.parse(m[1]!);
      final year = int.parse(m[2]!);
      if (month < 1 || month > 12) return null;
      return DateTime(year, month + 1, 0);
    }
    return null;
  }

  static DateTime? _safe(int y, int mo, int d) {
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, mo, d);
    if (dt.month != mo) return null;
    return dt;
  }

  static DateTime today([DateTime? now]) {
    final n = now ?? DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }
}
