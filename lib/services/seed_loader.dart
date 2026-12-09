import 'dart:io' show gzip;
import 'dart:convert';
import 'dart:isolate';

import 'package:drift/drift.dart';

import '../data/database.dart';
import 'catalog_import.dart';

/// Um arquivo de catálogo embarcado em assets/catalog.
class SeedFile {
  const SeedFile(this.asset, this.updateSource, {this.gzipped = false, this.prune = false});
  final String asset;

  /// Remove produtos desta fonte que saíram do arquivo (ver [SeedLoader.pruneSource]).
  final bool prune;

  /// Rótulo gravado no histórico de atualizações (CatalogUpdates).
  final String updateSource;
  final bool gzipped;

  String get fileName => asset.split('/').last;
}

/// Catálogos embarcados no aplicativo.
const embeddedSeeds = [
  SeedFile('assets/catalog/seed_catalog.json', SeedLoader.updateSource),
  SeedFile('assets/catalog/anvisa_catalog.json.gz', SeedLoader.anvisaUpdateSource,
      gzipped: true, prune: true),
];

/// Carrega o catálogo embarcado no aplicativo (assets/catalog). Cada arquivo
/// é aplicado apenas quando a sua versão ainda não foi aplicada.
class SeedLoader {
  SeedLoader(this.db);

  final AppDatabase db;
  static const sourceLabel = 'Open Beauty Facts (ODbL 1.0)';
  static const updateSource = 'Catálogo embarcado';
  static const anvisaUpdateSource = 'Catálogo embarcado — ANVISA';
  static const anvisaSource = 'ANVISA — Dados Abertos (cosméticos regularizados)';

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
      {String source = updateSource,
      String fileName = 'seed_catalog.json',
      bool prune = false}) async {
    final version = parsed.meta['versao']?.toString() ?? '';
    if (await isApplied(source, version)) return null;
    if (prune) await pruneSource(parsed);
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

  /// Remove do catálogo os produtos vindos da mesma fonte do arquivo que não
  /// constam mais nele (ex.: marcas retiradas do catálogo embarcado).
  ///
  /// Nunca remove produtos que estão no estoque, que receberam código de
  /// barras ou foto, ou que foram editados pelo proprietário.
  /// Retorna quantos produtos foram removidos.
  Future<int> pruneSource(CatalogParseResult parsed) {
    final sources = parsed.records.map((r) => r.source).where((s) => s.isNotEmpty).toSet();
    final keep = parsed.records.map((r) => r.externalId).where((u) => u.isNotEmpty).toSet();
    if (sources.isEmpty) return Future.value(0);
    return db.transaction(() async {
      final candidates = await (db.select(db.catalogProducts)
            ..where((p) => p.source.isIn(sources) & p.origin.equalsValue(ProductOrigin.catalogo)))
          .get();
      final inStock = {for (final i in await db.select(db.storeInventory).get()) i.productId};
      final withCode = {for (final b in await db.select(db.productBarcodes).get()) b.productId};
      final withImage = {for (final i in await db.select(db.productImages).get()) i.productId};
      final remove = [
        for (final p in candidates)
          if (!keep.contains(p.uid) &&
              !inStock.contains(p.id) &&
              !withCode.contains(p.id) &&
              !withImage.contains(p.id))
            p.id,
      ];
      for (var i = 0; i < remove.length; i += 500) {
        final chunk = remove.sublist(i, i + 500 > remove.length ? remove.length : i + 500);
        await (db.delete(db.catalogProducts)..where((p) => p.id.isIn(chunk))).go();
      }
      if (remove.isNotEmpty) {
        // Linhas e marcas que ficaram sem nenhum produto.
        await db.customStatement('DELETE FROM product_lines WHERE id NOT IN '
            '(SELECT line_id FROM catalog_products WHERE line_id IS NOT NULL)');
        await db.customStatement('DELETE FROM brands WHERE id NOT IN '
            '(SELECT brand_id FROM catalog_products) AND id NOT IN (SELECT brand_id FROM product_lines)');
      }
      return remove.length;
    });
  }
}
