import 'dart:io' show gzip;
import 'dart:convert';
import 'dart:isolate';

import 'package:drift/drift.dart';

import '../data/database.dart';
import 'catalog_import.dart';

/// Um arquivo de catálogo embarcado em assets/catalog.
class SeedFile {
  const SeedFile(this.asset, this.updateSource, {this.gzipped = false});
  final String asset;

  /// Rótulo gravado no histórico de atualizações (CatalogUpdates).
  final String updateSource;
  final bool gzipped;

  String get fileName => asset.split('/').last;
}

/// Catálogos embarcados no aplicativo.
const embeddedSeeds = [
  SeedFile('assets/catalog/seed_catalog.json', SeedLoader.updateSource),
  SeedFile('assets/catalog/anvisa_catalog.json.gz', SeedLoader.anvisaUpdateSource,
      gzipped: true),
];

/// Carrega o catálogo embarcado no aplicativo (assets/catalog). Cada arquivo
/// é aplicado apenas quando a sua versão ainda não foi aplicada.
class SeedLoader {
  SeedLoader(this.db);

  final AppDatabase db;
  static const sourceLabel = 'Open Beauty Facts (ODbL 1.0)';
  static const updateSource = 'Catálogo embarcado';
  static const anvisaUpdateSource = 'Catálogo embarcado — ANVISA';

  /// Decodifica (gzip opcional) e interpreta o JSON fora da thread de interface.
  static Future<CatalogParseResult> parseBytes(List<int> bytes, {bool gzipped = false}) =>
      Isolate.run(() {
        final raw = gzipped ? gzip.decode(bytes) : bytes;
        return CatalogParser.parseJson(utf8.decode(raw));
      });

  Future<bool> isApplied(String source, String version) async {
    final already = await (db.select(db.catalogUpdates)
          ..where((u) => u.source.equals(source) & u.version.equals(version))
          ..limit(1))
        .getSingleOrNull();
    return already != null;
  }

  Future<ImportResult?> loadIfNeeded(String jsonText,
          {String source = updateSource, String fileName = 'seed_catalog.json'}) =>
      loadParsed(CatalogParser.parseJson(jsonText), source: source, fileName: fileName);

  Future<ImportResult?> loadParsed(CatalogParseResult parsed,
      {String source = updateSource, String fileName = 'seed_catalog.json'}) async {
    final version = parsed.meta['versao']?.toString() ?? '';
    if (await isApplied(source, version)) return null;
    final importer = CatalogImporter(db);
    final plan = await importer.plan(parsed,
        sourceLabel: source, fileName: fileName, version: version);
    // Códigos de barras do catálogo embarcado vêm da mesma fonte curada.
    final approved = plan.items
        .where((i) => i.newBarcodesForExisting.isNotEmpty)
        .map((i) => i.record.rowNumber)
        .toSet();
    return importer.apply(plan, approvedBarcodeRows: approved);
  }
}
