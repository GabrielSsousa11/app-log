/// Normalização de texto para pesquisa: minúsculas, sem acentos e sem
/// pontuação redundante.
String normalizeText(String input) {
  const from = 'àáâãäåāçèéêëēìíîïīñòóôõöōùúûüūýÿ';
  const to = 'aaaaaaaceeeeeiiiiinoooooouuuuuyy';
  final lower = input.toLowerCase();
  final buf = StringBuffer();
  for (final r in lower.runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    if (i >= 0) {
      buf.write(to[i]);
    } else if (RegExp(r'[a-z0-9]').hasMatch(ch)) {
      buf.write(ch);
    } else {
      buf.write(' ');
    }
  }
  return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Identificador amigável: "Perfumaria Feminina" -> "perfumaria-feminina".
String slugify(String input) => normalizeText(input).replaceAll(' ', '-');

/// Divide uma consulta em termos para pesquisa (todos devem coincidir).
List<String> searchTokens(String query) =>
    normalizeText(query).split(' ').where((t) => t.isNotEmpty).toList();
