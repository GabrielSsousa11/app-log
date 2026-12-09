import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/csv.dart';
import '../core/dates.dart';
import '../core/gtin.dart';
import '../core/text.dart';
import '../data/database.dart';
import 'catalog_repository.dart';

/// Registro de catálogo vindo de um arquivo (CSV ou JSON) ou do catálogo
/// embarcado. Contém apenas informações de catálogo — nunca preços,
/// quantidades ou lotes.
class CatalogRecord {
  CatalogRecord({
    required this.rowNumber,
    this.externalId = '',
    required this.name,
    required this.brand,
    this.line = '',
    this.category = '',
    this.subcategory = '',
    this.volume = '',
    this.description = '',
    this.barcodes = const [],
    this.reference = '',
    this.variant = '',
    this.status,
    this.source = '',
    this.sourceUrl = '',
    this.updatedAt,
    this.imageAsset = '',
    this.thumbAsset = '',
    this.imageUrl = '',
    this.imageLicense = '',
    this.imageAuthor = '',
    this.warnings = const [],
  });

  final int rowNumber;
  final String externalId;
  final String name;
  final String brand;
  final String line;
  final String category;
  final String subcategory;
  final String volume;
  final String description;
  final List<String> barcodes;
  final String reference;
  final String variant;
  final CommercialStatus? status;
  final String source;
  final String sourceUrl;
  final DateTime? updatedAt;
  final String imageAsset;
  final String thumbAsset;
  final String imageUrl;
  final String imageLicense;
  final String imageAuthor;
  final List<String> warnings;

  bool get hasAuthorizedImage =>
      imageAsset.isNotEmpty || (imageUrl.isNotEmpty && imageLicense.isNotEmpty);

  /// Chave usada para detectar duplicados quando não há identificador/EAN.
  String get naturalKey =>
      '${slugify(brand)}|${normalizeText(name)}|${normalizeText(volume)}|${normalizeText(variant)}';
}

class CatalogParseResult {
  CatalogParseResult(this.records, this.errors, {this.meta = const {}});
  final List<CatalogRecord> records;
  final List<String> errors;
  final Map<String, dynamic> meta;
}

/// Converte arquivos de catálogo nos registros [CatalogRecord].
///
/// Colunas/chaves aceitas (português, com sinônimos em inglês):
/// id_externo, nome, marca, linha, categoria, subcategoria, volume, descricao,
/// ean (vários separados por `|`), referencia, variante, situacao, fonte,
/// fonte_url, atualizado_em, imagem, miniatura, imagem_url, imagem_licenca,
/// imagem_autoria.
class CatalogParser {
  CatalogParser._();

  static const Map<String, List<String>> _aliases = {
    'id_externo': ['id_externo', 'id', 'external_id', 'uid', 'codigo_catalogo'],
    'nome': ['nome', 'name', 'produto', 'nome_oficial', 'product_name'],
    'marca': ['marca', 'brand'],
    'linha': ['linha', 'line', 'colecao'],
    'categoria': ['categoria', 'category'],
    'subcategoria': ['subcategoria', 'subcategory'],
    'volume': ['volume', 'peso', 'volume_peso', 'quantity', 'tamanho'],
    'descricao': ['descricao', 'descrição', 'description'],
    'ean': ['ean', 'eans', 'codigo_barras', 'código_de_barras', 'barcode', 'gtin'],
    'referencia': ['referencia', 'referência', 'codigo_referencia', 'reference', 'sku', 'cod'],
    'variante': ['variante', 'variant', 'cor', 'fragrancia'],
    'situacao': ['situacao', 'situação', 'status'],
    'fonte': ['fonte', 'source'],
    'fonte_url': ['fonte_url', 'source_url', 'url'],
    'atualizado_em': ['atualizado_em', 'updated_at', 'data_atualizacao'],
    'imagem': ['imagem', 'image_asset'],
    'miniatura': ['miniatura', 'thumb', 'thumbnail'],
    'imagem_url': ['imagem_url', 'image_url'],
    'imagem_licenca': ['imagem_licenca', 'image_license', 'licenca_imagem'],
    'imagem_autoria': ['imagem_autoria', 'image_author', 'autoria'],
  };

  static String _get(Map<String, dynamic> m, String key) {
    for (final alias in _aliases[key]!) {
      for (final entry in m.entries) {
        if (entry.key.trim().toLowerCase() == alias) {
          final v = entry.value;
          if (v == null) return '';
          if (v is List) return v.map((e) => e.toString()).join('|');
          return v.toString().trim();
        }
      }
    }
    return '';
  }

  static CommercialStatus? parseStatus(String s) {
    final n = normalizeText(s);
    if (n.isEmpty) return null;
    if (n.startsWith('ativ') || n == 'active' || n == 'disponivel') {
      return CommercialStatus.ativo;
    }
    if (n.startsWith('descontinu') || n == 'discontinued' || n == 'inativo') {
      return CommercialStatus.descontinuado;
    }
    return CommercialStatus.desconhecido;
  }

  static CatalogRecord? fromMap(Map<String, dynamic> m, int row, List<String> errors) {
    final name = _get(m, 'nome');
    final brand = _get(m, 'marca');
    if (name.isEmpty || brand.isEmpty) {
      errors.add('Linha $row: "nome" e "marca" são obrigatórios.');
      return null;
    }
    final warnings = <String>[];
    final codes = <String>[];
    for (final raw in _get(m, 'ean').split(RegExp(r'[|,;\s]+'))) {
      final c = raw.trim();
      if (c.isEmpty) continue;
      if (Gtin.isValid(c)) {
        if (!codes.contains(c)) codes.add(c);
      } else {
        warnings.add('Código "$c" descartado: dígito verificador inválido.');
      }
    }
    final statusText = _get(m, 'situacao');
    final imageUrl = _get(m, 'imagem_url');
    final license = _get(m, 'imagem_licenca');
    if (imageUrl.isNotEmpty && license.isEmpty) {
      warnings.add('Imagem ignorada: nenhuma licença/autorização informada.');
    }
    return CatalogRecord(
      rowNumber: row,
      externalId: _get(m, 'id_externo'),
      name: name,
      brand: brand,
      line: _get(m, 'linha'),
      category: _get(m, 'categoria'),
      subcategory: _get(m, 'subcategoria'),
      volume: _get(m, 'volume'),
      description: _get(m, 'descricao'),
      barcodes: codes,
      reference: _get(m, 'referencia'),
      variant: _get(m, 'variante'),
      status: parseStatus(statusText),
      source: _get(m, 'fonte'),
      sourceUrl: _get(m, 'fonte_url'),
      updatedAt: Dates.parse(_get(m, 'atualizado_em')),
      imageAsset: _get(m, 'imagem'),
      thumbAsset: _get(m, 'miniatura'),
      imageUrl: license.isEmpty ? '' : imageUrl,
      imageLicense: license,
      imageAuthor: _get(m, 'imagem_autoria'),
      warnings: warnings,
    );
  }

  static CatalogParseResult parseJson(String text) {
    final errors = <String>[];
    dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (e) {
      return CatalogParseResult([], ['JSON inválido: ${e.message}']);
    }
    List<dynamic> list;
    Map<String, dynamic> meta = {};
    if (decoded is List) {
      list = decoded;
    } else if (decoded is Map<String, dynamic>) {
      meta = (decoded['meta'] as Map?)?.cast<String, dynamic>() ?? {};
      list = (decoded['produtos'] ?? decoded['products'] ?? []) as List<dynamic>;
    } else {
      return CatalogParseResult([], ['Estrutura JSON não reconhecida.']);
    }
    final records = <CatalogRecord>[];
    for (var i = 0; i < list.length; i++) {
      final item = list[i];
      if (item is! Map) {
        errors.add('Item ${i + 1}: não é um objeto.');
        continue;
      }
      final r = fromMap(item.cast<String, dynamic>(), i + 1, errors);
      if (r != null) records.add(r);
    }
    return CatalogParseResult(records, errors, meta: meta);
  }

  static CatalogParseResult parseCsv(String text) {
    final errors = <String>[];
    final rows = CsvCodec.decodeWithHeader(text);
    final records = <CatalogRecord>[];
    for (var i = 0; i < rows.length; i++) {
      final r = fromMap(rows[i], i + 2, errors);
      if (r != null) records.add(r);
    }
    return CatalogParseResult(records, errors);
  }

  static CatalogParseResult parse(String fileName, String text) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.json')) return parseJson(text);
    return parseCsv(text);
  }
}

enum ImportAction { novo, atualizar, semAlteracao, duplicadoNoArquivo, protegido, conflito }

class FieldChange {
  FieldChange(this.field, this.before, this.after);
  final String field;
  final String before;
  final String after;
}

class ImportItem {
  ImportItem(this.record, this.action, {this.existingId, this.existingName});
  final CatalogRecord record;
  ImportAction action;
  final int? existingId;
  final String? existingName;
  final List<FieldChange> changes = [];

  /// Códigos novos para um produto já existente — exigem confirmação.
  final List<String> newBarcodesForExisting = [];

  /// Códigos que pertencem a outro produto — nunca são associados.
  final List<String> barcodeConflicts = [];
  final List<String> notes = [];
}

class ImportPlan {
  ImportPlan({
    required this.sourceLabel,
    required this.fileName,
    required this.version,
    required this.items,
    required this.missingFromSource,
    required this.parseErrors,
  });

  final String sourceLabel;
  final String fileName;
  final String version;
  final List<ImportItem> items;

  /// Produtos da mesma fonte ausentes no arquivo (possivelmente descontinuados).
  final List<CatalogProduct> missingFromSource;
  final List<String> parseErrors;

  int count(ImportAction a) => items.where((i) => i.action == a).length;
  int get discontinuedInFile => items
      .where((i) => i.record.status == CommercialStatus.descontinuado)
      .length;
  int get pendingBarcodeConfirmations =>
      items.fold(0, (s, i) => s + i.newBarcodesForExisting.length);
}

class ImportResult {
  ImportResult(this.update, {this.imagesQueued = 0});
  final CatalogUpdate update;
  final int imagesQueued;
}

/// Planeja e aplica atualizações do catálogo. Garantia central: nenhuma
/// operação toca StoreInventory, InventoryBatches, InventoryMovements ou
/// PriceHistory.
class CatalogImporter {
  CatalogImporter(this.db) : repo = CatalogRepository(db);

  final AppDatabase db;
  final CatalogRepository repo;

  Future<ImportPlan> plan(
    CatalogParseResult parsed, {
    required String sourceLabel,
    String fileName = '',
    String version = '',
  }) async {
    final idx = await _Index.load(db);
    final items = <ImportItem>[];
    final seenKeys = <String, int>{};
    final seenCodes = <String, int>{};
    final matchedIds = <int>{};

    for (final r in parsed.records) {
      // Duplicados dentro do próprio arquivo.
      final keys = <String>[
        if (r.externalId.isNotEmpty) 'id:${r.externalId}',
        ...r.barcodes.map((c) => 'ean:$c'),
        if (r.externalId.isEmpty && r.barcodes.isEmpty) 'nat:${r.naturalKey}',
      ];
      final dupOf = keys.map((k) => seenKeys[k]).whereType<int>().firstOrNull;
      if (dupOf != null) {
        items.add(ImportItem(r, ImportAction.duplicadoNoArquivo)
          ..notes.add('Repete o registro da linha $dupOf.'));
        continue;
      }
      for (final k in keys) {
        seenKeys[k] = r.rowNumber;
      }

      final existing = idx.match(r);
      if (existing == null) {
        final item = ImportItem(r, ImportAction.novo);
        for (final c in r.barcodes) {
          final owner = idx.barcodeOwner[c];
          if (owner != null) {
            item.barcodeConflicts.add(c);
          } else if (seenCodes.containsKey(c)) {
            item.barcodeConflicts.add(c);
          } else {
            seenCodes[c] = r.rowNumber;
          }
        }
        if (item.barcodeConflicts.isNotEmpty) {
          item.notes.add('Códigos já associados a outro produto não serão vinculados.');
        }
        items.add(item);
        continue;
      }

      matchedIds.add(existing.id);
      if (existing.origin == ProductOrigin.manual) {
        items.add(ImportItem(r, ImportAction.protegido,
            existingId: existing.id, existingName: existing.name)
          ..notes.add('Produto cadastrado/editado pelo proprietário: não será alterado.'));
        continue;
      }
      final item = ImportItem(r, ImportAction.atualizar,
          existingId: existing.id, existingName: existing.name);
      _diff(idx, existing, r, item);
      for (final c in r.barcodes) {
        final owner = idx.barcodeOwner[c];
        if (owner == null) {
          item.newBarcodesForExisting.add(c);
        } else if (owner != existing.id) {
          item.barcodeConflicts.add(c);
        }
      }
      if (item.changes.isEmpty && item.newBarcodesForExisting.isEmpty) {
        item.action = ImportAction.semAlteracao;
      }
      items.add(item);
    }

    // Fontes presentes no arquivo: usadas para listar produtos ausentes
    // (candidatos a descontinuados quando o arquivo é o catálogo completo).
    final sources = {
      if (sourceLabel.isNotEmpty) sourceLabel,
      ...parsed.records.map((r) => r.source).where((s) => s.isNotEmpty),
    };
    final missing = sources.isEmpty
        ? <CatalogProduct>[]
        : await (db.select(db.catalogProducts)
              ..where((p) =>
                  p.source.isIn(sources) &
                  p.origin.equalsValue(ProductOrigin.catalogo) &
                  p.status.equalsValue(CommercialStatus.descontinuado).not()))
            .get();
    missing.removeWhere((p) => matchedIds.contains(p.id));

    return ImportPlan(
      sourceLabel: sourceLabel,
      fileName: fileName,
      version: version,
      items: items,
      missingFromSource: missing,
      parseErrors: parsed.errors,
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _diff(_Index idx, CatalogProduct p, CatalogRecord r, ImportItem item) {
    void cmp(String field, String before, String after) {
      // Valores vazios no arquivo nunca apagam informações existentes.
      if (after.trim().isEmpty) return;
      if (before.trim() != after.trim()) item.changes.add(FieldChange(field, before, after));
    }

    cmp('Nome', p.name, r.name);
    cmp('Linha', idx.lineNames[p.lineId] ?? '', r.line);
    cmp('Categoria', idx.categoryNames[p.categoryId] ?? '', r.category);
    cmp('Subcategoria', idx.categoryNames[p.subcategoryId] ?? '', r.subcategory);
    cmp('Volume/peso', p.volume, r.volume);
    cmp('Descrição', p.description, r.description);
    cmp('Referência', p.referenceCode, r.reference);
    cmp('Variante', p.variant, r.variant);
    cmp('Fonte', p.source, r.source);
    cmp('URL da fonte', p.sourceUrl, r.sourceUrl);
    if (r.status != null && r.status != p.status) {
      item.changes.add(FieldChange('Situação', p.status.name, r.status!.name));
    }
    if (r.updatedAt != null &&
        (p.sourceUpdatedAt == null || !_sameDay(p.sourceUpdatedAt!, r.updatedAt!))) {
      item.changes.add(FieldChange(
          'Atualizado na fonte', Dates.format(p.sourceUpdatedAt), Dates.format(r.updatedAt)));
    }
  }

  /// Aplica o plano em uma única transação atômica.
  ///
  /// [approvedBarcodeRows]: linhas cujos códigos novos para produtos já
  /// existentes foram confirmados pelo usuário.
  Future<ImportResult> apply(
    ImportPlan plan, {
    Set<int> approvedBarcodeRows = const {},
    bool markMissingAsDiscontinued = false,
  }) {
    return db.transaction(() async {
      var added = 0, updated = 0, discontinued = 0, imagesQueued = 0;
      final touched = <int>[];
      final cache = _EntityCache(repo);
      for (final item in plan.items) {
        final r = item.record;
        switch (item.action) {
          case ImportAction.novo:
            final id = await _insert(cache, r, plan.sourceLabel, item.barcodeConflicts);
            for (final c in r.barcodes.where((c) => !item.barcodeConflicts.contains(c))) {
              await db.into(db.productBarcodes).insert(
                    ProductBarcodesCompanion.insert(
                        productId: id,
                        code: c,
                        format: Gtin.formatOf(c),
                        source: Value(r.source.isEmpty ? plan.sourceLabel : r.source)),
                    mode: InsertMode.insertOrIgnore,
                  );
            }
            if (await _applyImage(id, r)) imagesQueued++;
            added++;
            if (r.status == CommercialStatus.descontinuado) discontinued++;
          case ImportAction.atualizar:
            final id = item.existingId!;
            await _update(cache, id, r);
            if (approvedBarcodeRows.contains(r.rowNumber)) {
              for (final c in item.newBarcodesForExisting) {
                await db.into(db.productBarcodes).insert(
                      ProductBarcodesCompanion.insert(
                          productId: id,
                          code: c,
                          format: Gtin.formatOf(c),
                          source: Value(r.source.isEmpty ? plan.sourceLabel : r.source)),
                      mode: InsertMode.insertOrIgnore,
                    );
              }
            }
            if (await _applyImage(id, r)) imagesQueued++;
            touched.add(id);
            updated++;
            if (item.changes.any((c) => c.field == 'Situação' && c.after == 'descontinuado')) {
              discontinued++;
            }
          case ImportAction.semAlteracao:
            if (await _applyImage(item.existingId!, r)) imagesQueued++;
          case ImportAction.duplicadoNoArquivo:
          case ImportAction.protegido:
          case ImportAction.conflito:
            break;
        }
      }
      if (markMissingAsDiscontinued) {
        for (final p in plan.missingFromSource) {
          await (db.update(db.catalogProducts)..where((x) => x.id.equals(p.id))).write(
              CatalogProductsCompanion(
                  status: const Value(CommercialStatus.descontinuado),
                  updatedAt: Value(DateTime.now())));
          discontinued++;
        }
      }
      for (final id in touched) {
        await repo.rebuildSearchText(id);
      }
      final summary = jsonEncode({
        'erros_leitura': plan.parseErrors.length,
        'protegidos': plan.count(ImportAction.protegido),
        'codigos_confirmados': approvedBarcodeRows.length,
        'ausentes_na_fonte': plan.missingFromSource.length,
      });
      final updateId = await db.into(db.catalogUpdates).insert(CatalogUpdatesCompanion.insert(
            source: plan.sourceLabel,
            fileName: Value(plan.fileName),
            version: Value(plan.version),
            added: Value(added),
            updated: Value(updated),
            unchanged: Value(plan.count(ImportAction.semAlteracao)),
            discontinued: Value(discontinued),
            duplicates: Value(plan.count(ImportAction.duplicadoNoArquivo)),
            skipped: Value(plan.count(ImportAction.protegido) + plan.parseErrors.length),
            summary: Value(summary),
          ));
      final update = await (db.select(db.catalogUpdates)..where((u) => u.id.equals(updateId)))
          .getSingle();
      return ImportResult(update, imagesQueued: imagesQueued);
    });
  }

  Future<int> _insert(
      _EntityCache cache, CatalogRecord r, String sourceLabel, List<String> conflicts) async {
    final brand = await cache.brand(r.brand);
    final line = await cache.line(brand.id, r.line);
    final category = await cache.category(r.category);
    final sub = category == null ? null : await cache.category(r.subcategory, parent: category.id);
    final uid = r.externalId.isNotEmpty
        ? r.externalId
        : (r.barcodes.isNotEmpty ? 'ean:${r.barcodes.first}' : 'imp:${r.naturalKey}');
    return db.into(db.catalogProducts).insert(CatalogProductsCompanion.insert(
          uid: uid,
          name: r.name,
          brandId: brand.id,
          lineId: Value(line?.id),
          categoryId: Value(category?.id),
          subcategoryId: Value(sub?.id),
          volume: Value(r.volume),
          description: Value(r.description),
          referenceCode: Value(r.reference),
          variant: Value(r.variant),
          source: Value(r.source.isEmpty ? sourceLabel : r.source),
          sourceUrl: Value(r.sourceUrl),
          sourceUpdatedAt: Value(r.updatedAt),
          status: Value(r.status ?? CommercialStatus.desconhecido),
          origin: const Value(ProductOrigin.catalogo),
          // Texto de busca calculado já na inserção (evita releitura por produto).
          searchText: Value(normalizeText([
            r.name,
            brand.name,
            line?.name ?? '',
            category?.name ?? '',
            sub?.name ?? '',
            r.volume,
            r.variant,
            r.reference,
            uid,
            ...r.barcodes.where((c) => !conflicts.contains(c)),
          ].join(' '))),
        ));
  }

  Future<void> _update(_EntityCache cache, int id, CatalogRecord r) async {
    final current =
        await (db.select(db.catalogProducts)..where((p) => p.id.equals(id))).getSingle();
    final brand = await cache.brand(r.brand);
    final line = r.line.isEmpty ? null : await cache.line(brand.id, r.line);
    final category = r.category.isEmpty ? null : await cache.category(r.category);
    final catId = category?.id ?? current.categoryId;
    final sub = (r.subcategory.isEmpty || catId == null)
        ? null
        : await cache.category(r.subcategory, parent: catId);
    String keep(String incoming, String existing) =>
        incoming.trim().isEmpty ? existing : incoming.trim();
    await (db.update(db.catalogProducts)..where((p) => p.id.equals(id))).write(
      CatalogProductsCompanion(
        name: Value(keep(r.name, current.name)),
        brandId: Value(brand.id),
        lineId: Value(line?.id ?? current.lineId),
        categoryId: Value(catId),
        subcategoryId: Value(sub?.id ?? current.subcategoryId),
        volume: Value(keep(r.volume, current.volume)),
        description: Value(keep(r.description, current.description)),
        referenceCode: Value(keep(r.reference, current.referenceCode)),
        variant: Value(keep(r.variant, current.variant)),
        source: Value(keep(r.source, current.source)),
        sourceUrl: Value(keep(r.sourceUrl, current.sourceUrl)),
        sourceUpdatedAt: Value(r.updatedAt ?? current.sourceUpdatedAt),
        status: Value(r.status ?? current.status),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Registra a imagem autorizada do registro, sem substituir imagens
  /// fornecidas pelo proprietário. Retorna true se ficou pendente de download.
  Future<bool> _applyImage(int productId, CatalogRecord r) async {
    if (!r.hasAuthorizedImage) return false;
    final images = await (db.select(db.productImages)
          ..where((i) => i.productId.equals(productId)))
        .get();
    if (images.any((i) => i.origin != ImageOrigin.catalogo)) return false;
    final localPath = r.imageAsset.isNotEmpty ? 'asset:${r.imageAsset}' : null;
    final thumbPath = r.thumbAsset.isNotEmpty ? 'asset:${r.thumbAsset}' : null;
    final same = images.any((i) =>
        i.isPrimary &&
        ((localPath != null && i.localPath == localPath) ||
            (localPath == null && r.imageUrl.isNotEmpty && i.remoteUrl == r.imageUrl)));
    if (same) return false;
    await repo.setPrimaryImage(
      productId,
      localPath: localPath,
      thumbPath: thumbPath,
      origin: ImageOrigin.catalogo,
      remoteUrl: r.imageUrl,
      license: r.imageLicense,
      attribution: r.imageAuthor,
    );
    return localPath == null;
  }
}

/// Índices em memória do catálogo atual, carregados uma única vez por
/// planejamento: evita consultas por registro em importações grandes
/// (dezenas de milhares de produtos).
class _Index {
  final byUid = <String, CatalogProduct>{};
  final byId = <int, CatalogProduct>{};
  final barcodeOwner = <String, int>{};
  final brandIdBySlug = <String, int>{};
  final byReference = <String, CatalogProduct>{};
  final byNatural = <String, CatalogProduct>{};
  final lineNames = <int?, String>{};
  final categoryNames = <int?, String>{};

  static String _nat(int brandId, String name, String volume, String variant) =>
      '$brandId|${normalizeText(name)}|${normalizeText(volume)}|${normalizeText(variant)}';

  static Future<_Index> load(AppDatabase db) async {
    final i = _Index();
    for (final b in await db.select(db.brands).get()) {
      i.brandIdBySlug[b.slug] = b.id;
    }
    for (final l in await db.select(db.productLines).get()) {
      i.lineNames[l.id] = l.name;
    }
    for (final c in await db.select(db.categories).get()) {
      i.categoryNames[c.id] = c.name;
    }
    for (final p in await db.select(db.catalogProducts).get()) {
      i.byUid[p.uid] = p;
      i.byId[p.id] = p;
      if (p.referenceCode.isNotEmpty) {
        i.byReference.putIfAbsent('${p.brandId}|${p.referenceCode}', () => p);
      }
      i.byNatural.putIfAbsent(_nat(p.brandId, p.name, p.volume, p.variant), () => p);
    }
    for (final b in await db.select(db.productBarcodes).get()) {
      i.barcodeOwner[b.code] = b.productId;
    }
    return i;
  }

  /// Ordem de correspondência: id externo → código de barras →
  /// marca + referência → marca + nome + volume + variante.
  CatalogProduct? match(CatalogRecord r) {
    if (r.externalId.isNotEmpty) {
      final p = byUid[r.externalId];
      if (p != null) return p;
    }
    for (final c in r.barcodes) {
      final owner = barcodeOwner[c];
      if (owner != null && byId[owner] != null) return byId[owner];
    }
    final brandId = brandIdBySlug[slugify(r.brand)];
    if (brandId == null) return null;
    if (r.reference.isNotEmpty) {
      final p = byReference['$brandId|${r.reference}'];
      if (p != null) return p;
    }
    return byNatural[_nat(brandId, r.name, r.volume, r.variant)];
  }
}

/// Cache de marcas, linhas e categorias durante a aplicação de um plano.
class _EntityCache {
  _EntityCache(this.repo);
  final CatalogRepository repo;
  final _brands = <String, Brand>{};
  final _lines = <String, ProductLine?>{};
  final _categories = <String, Category?>{};

  Future<Brand> brand(String name) async =>
      _brands[slugify(name)] ??= await repo.ensureBrand(name);

  Future<ProductLine?> line(int brandId, String name) async {
    final key = '$brandId|${slugify(name)}';
    if (_lines.containsKey(key)) return _lines[key];
    return _lines[key] = await repo.ensureLine(brandId, name);
  }

  Future<Category?> category(String name, {int? parent}) async {
    final key = '$parent|${slugify(name)}';
    if (_categories.containsKey(key)) return _categories[key];
    return _categories[key] = await repo.ensureCategory(name, parentId: parent);
  }
}
