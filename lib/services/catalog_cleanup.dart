import 'package:drift/drift.dart';

import '../data/database.dart';

/// O aplicativo não traz mais catálogo pré-cadastrado: os produtos são
/// cadastrados pelo proprietário. Versões anteriores embarcavam catálogos
/// (Open Beauty Facts e ANVISA); esta rotina os remove uma única vez.
///
/// Nunca remove produtos que estão no estoque nem os cadastrados ou editados
/// pelo proprietário.
class CatalogCleanup {
  CatalogCleanup(this.db);

  final AppDatabase db;
  static const marker = 'Remoção do catálogo pré-cadastrado';
  static const markerVersion = '1';

  /// Prefixos de identificador usados pelos catálogos embarcados antigos.
  static const embeddedPrefixes = ['obf:', 'anvisa:'];

  /// Retorna quantos produtos foram removidos (null se já executada).
  Future<int?> runOnce() async {
    final done = await (db.select(db.catalogUpdates)
          ..where((u) => u.source.equals(marker))
          ..limit(1))
        .getSingleOrNull();
    if (done != null) return null;
    return db.transaction(() async {
      final removed = await _removeEmbedded();
      await db.into(db.catalogUpdates).insert(CatalogUpdatesCompanion.insert(
            source: marker,
            version: const Value(markerVersion),
            summary: Value('{"removidos": $removed}'),
          ));
      return removed;
    });
  }

  Future<int> _removeEmbedded() async {
    Expression<bool> embedded(CatalogProducts p) => embeddedPrefixes
        .map((pre) => p.uid.like('$pre%'))
        .reduce((a, b) => a | b);

    final candidates = await (db.select(db.catalogProducts)
          ..where((p) => embedded(p) & p.origin.equalsValue(ProductOrigin.catalogo)))
        .get();
    if (candidates.isEmpty) return 0;
    final inStock = {for (final i in await db.select(db.storeInventory).get()) i.productId};
    final remove = [for (final p in candidates) if (!inStock.contains(p.id)) p.id];
    for (var i = 0; i < remove.length; i += 500) {
      final end = i + 500 > remove.length ? remove.length : i + 500;
      final chunk = remove.sublist(i, end);
      // Imagens e códigos de barras são removidos em cascata.
      await (db.delete(db.catalogProducts)..where((p) => p.id.isIn(chunk))).go();
    }
    // Fotos embarcadas deixaram de existir no aplicativo.
    await (db.delete(db.productImages)..where((i) => i.localPath.like('asset:%'))).go();
    // Linhas e marcas que ficaram sem produtos.
    await db.customStatement('DELETE FROM product_lines WHERE id NOT IN '
        '(SELECT line_id FROM catalog_products WHERE line_id IS NOT NULL)');
    await db.customStatement('DELETE FROM brands WHERE id NOT IN '
        '(SELECT brand_id FROM catalog_products) AND id NOT IN (SELECT brand_id FROM product_lines)');
    return remove.length;
  }
}
