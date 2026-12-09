/// Leitor/gravador CSV (RFC 4180) com detecção automática de separador
/// (`;`, `,` ou tabulação), compatível com planilhas exportadas pelo Excel,
/// LibreOffice e Google Planilhas.
class CsvCodec {
  CsvCodec._();

  static String detectDelimiter(String text) {
    final firstLine = text.split(RegExp(r'\r?\n')).firstWhere(
          (l) => l.trim().isNotEmpty,
          orElse: () => '',
        );
    final counts = {
      ';': _countOutsideQuotes(firstLine, ';'),
      ',': _countOutsideQuotes(firstLine, ','),
      '\t': _countOutsideQuotes(firstLine, '\t'),
    };
    var best = ',';
    var bestCount = 0;
    counts.forEach((k, v) {
      if (v > bestCount) {
        best = k;
        bestCount = v;
      }
    });
    return best;
  }

  static int _countOutsideQuotes(String line, String d) {
    var inQuotes = false;
    var n = 0;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '"') inQuotes = !inQuotes;
      if (!inQuotes && c == d) n++;
    }
    return n;
  }

  static List<List<String>> decode(String input, {String? delimiter}) {
    var text = input;
    if (text.startsWith('﻿')) text = text.substring(1);
    final d = delimiter ?? detectDelimiter(text);
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    var i = 0;
    void endField() {
      row.add(field.toString());
      field.clear();
    }

    void endRow() {
      endField();
      if (!(row.length == 1 && row.first.trim().isEmpty)) rows.add(row);
      row = <String>[];
    }

    while (i < text.length) {
      final c = text[i];
      if (inQuotes) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(c);
        }
      } else {
        if (c == '"' && field.isEmpty) {
          inQuotes = true;
        } else if (text.startsWith(d, i)) {
          endField();
          i += d.length - 1;
        } else if (c == '\r') {
          if (i + 1 < text.length && text[i + 1] == '\n') i++;
          endRow();
        } else if (c == '\n') {
          endRow();
        } else {
          field.write(c);
        }
      }
      i++;
    }
    if (field.isNotEmpty || row.isNotEmpty) endRow();
    return rows;
  }

  /// Converte as linhas em mapas usando a primeira linha como cabeçalho.
  static List<Map<String, String>> decodeWithHeader(String input) {
    final rows = decode(input);
    if (rows.isEmpty) return [];
    final header = rows.first.map((h) => h.trim().toLowerCase()).toList();
    return [
      for (final r in rows.skip(1))
        {
          for (var c = 0; c < header.length; c++)
            header[c]: c < r.length ? r[c].trim() : '',
        },
    ];
  }

  static String encode(List<List<Object?>> rows, {String delimiter = ';'}) {
    String esc(Object? v) {
      final s = v?.toString() ?? '';
      if (s.contains(delimiter) ||
          s.contains('"') ||
          s.contains('\n') ||
          s.contains('\r')) {
        return '"${s.replaceAll('"', '""')}"';
      }
      return s;
    }

    return rows.map((r) => r.map(esc).join(delimiter)).join('\r\n');
  }
}
