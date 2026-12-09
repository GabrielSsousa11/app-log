import 'package:drift/drift.dart';

import '../data/database.dart';
import 'catalog_import.dart';

/// Carrega o catálogo embarcado no aplicativo (assets/catalog). Executa
/// apenas quando a versão embarcada ainda não foi aplicada.
class SeedLoader {
  SeedLoader(this.db);

  final AppDatabase db;
  static const sourceLabel = 'Open Beauty Facts (ODbL 1.0)';
  static const updateSource = 'Catálogo embarcado';

  Future<ImportResult?> loadIfNeeded(String jsonText) async {
    final parsed = CatalogParser.parseJson(jsonText);
    final version = parsed.meta['versao']?.toString() ?? '';
    final already = await (db.select(db.catalogUpdates)
          ..where((u) => u.source.equals(updateSource) & u.version.equals(version)))
        .getSingleOrNull();
    if (already != null) return null;
    final importer = CatalogImporter(db);
    final plan = await importer.plan(parsed,
        sourceLabel: updateSource, fileName: 'seed_catalog.json', version: version);
    // Códigos de barras do catálogo embarcado vêm da mesma fonte curada.
    final approved = plan.items
        .where((i) => i.newBarcodesForExisting.isNotEmpty)
        .map((i) => i.record.rowNumber)
        .toSet();
    return importer.apply(plan, approvedBarcodeRows: approved);
  }
}
