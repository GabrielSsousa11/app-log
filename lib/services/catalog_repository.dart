import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/gtin.dart';
import '../core/text.dart';
import '../data/database.dart';

/// Produto do catálogo com os dados relacionados necessários para exibição.
class ProductView {
  ProductView({
    required this.product,
    required this.brand,
    this.line,
    this.category,
    this.subcategory,
    this.image,
    this.barcodes = const [],
    this.inventory,
  });

  final CatalogProduct product;
  final Brand brand;
  final ProductLine? line;
  final Category? category;
  final Category? subcategory;
  final ProductImage? image;
  final List<ProductBarcode> barcodes;
  final InventoryItem? inventory;

  int get id => product.id;
  String get primaryBarcode => barcodes.isEmpty ? '' : barcodes.first.code;
}

/// Filtros da pesquisa do catálogo.
class CatalogQuery {
  const CatalogQuery({
    this.text = '',
    this.brandId,
    this.categoryId,
    this.status,
    this.onlyNotInInventory = false,
    this.hideDiscontinued = false,
    this.ids,
    this.limit = 300,
  });

  /// Restringe a pesquisa a estes produtos.
  final List<int>? ids;

  final String text;
  final int? brandId;
  final int? categoryId;
  final CommercialStatus? status;
  final bool onlyNotInInventory;

  /// Oculta produtos descontinuados (padrão da tela de catálogo). A busca por
  /// código ([CatalogRepository.findByCode]) continua encontrando todos.
  final bool hideDiscontinued;
  final int limit;
}

class BarcodeConflictException implements Exception {
  BarcodeConflictException(this.code, this.productId);
  final String code;
  final int productId;
  @override
  String toString() =>
      'O código $code já está associado a outro produto (#$productId).';
}

class CatalogRepository {
  CatalogRepository(this.db);

  final AppDatabase db;
  static const _uuid = Uuid();

  // ---------------------------------------------------------------------------
  // Entidades auxiliares
  // ---------------------------------------------------------------------------

  Future<Brand> ensureBrand(String name) async {
    final slug = slugify(name);
    final existing = await (db.select(db.brands)..where((b) => b.slug.equals(slug)))
        .getSingleOrNull();
    if (existing != null) return existing;
    final id = await db
        .into(db.brands)
        .insert(BrandsCompanion.insert(name: name.trim(), slug: slug));
    return (db.select(db.brands)..where((b) => b.id.equals(id))).getSingle();
  }

  Future<ProductLine?> ensureLine(int brandId, String name) async {
    if (name.trim().isEmpty) return null;
    final slug = slugify(name);
    final existing = await (db.select(db.productLines)
          ..where((l) => l.brandId.equals(brandId) & l.slug.equals(slug)))
        .getSingleOrNull();
    if (existing != null) return existing;
    final id = await db.into(db.productLines).insert(ProductLinesCompanion.insert(
        brandId: brandId, name: name.trim(), slug: slug));
    return (db.select(db.productLines)..where((l) => l.id.equals(id))).getSingle();
  }

  Future<Category?> ensureCategory(String name, {int? parentId}) async {
    if (name.trim().isEmpty) return null;
    final slug = slugify(name);
    final q = db.select(db.categories)..where((c) => c.slug.equals(slug));
    if (parentId == null) {
      q.where((c) => c.parentId.isNull());
    } else {
      q.where((c) => c.parentId.equals(parentId));
    }
    final existing = await q.getSingleOrNull();
    if (existing != null) return existing;
    final id = await db.into(db.categories).insert(CategoriesCompanion.insert(
        name: name.trim(), slug: slug, parentId: Value(parentId)));
    return (db.select(db.categories)..where((c) => c.id.equals(id))).getSingle();
  }

  Future<List<Brand>> brands() =>
      (db.select(db.brands)..orderBy([(b) => OrderingTerm.asc(b.name)])).get();

  Future<List<Category>> topCategories() => (db.select(db.categories)
        ..where((c) => c.parentId.isNull())
        ..orderBy([(c) => OrderingTerm.asc(c.sortOrder), (c) => OrderingTerm.asc(c.name)]))
      .get();

  Future<List<Supplier>> suppliers() =>
      (db.select(db.suppliers)..orderBy([(s) => OrderingTerm.asc(s.name)])).get();

  Future<Supplier> ensureSupplier(String name) async {
    final n = name.trim();
    final existing =
        await (db.select(db.suppliers)..where((s) => s.name.equals(n))).getSingleOrNull();
    if (existing != null) return existing;
    final id = await db.into(db.suppliers).insert(SuppliersCompanion.insert(name: n));
    return (db.select(db.suppliers)..where((s) => s.id.equals(id))).getSingle();
  }

  // ---------------------------------------------------------------------------
  // Pesquisa
  // ---------------------------------------------------------------------------

  Future<List<ProductView>> search(CatalogQuery q) async {
    final cat = db.alias(db.categories, 'cat');
    final sub = db.alias(db.categories, 'sub');
    final query = db.select(db.catalogProducts).join([
      innerJoin(db.brands, db.brands.id.equalsExp(db.catalogProducts.brandId)),
      leftOuterJoin(db.productLines,
          db.productLines.id.equalsExp(db.catalogProducts.lineId)),
      leftOuterJoin(cat, cat.id.equalsExp(db.catalogProducts.categoryId)),
      leftOuterJoin(sub, sub.id.equalsExp(db.catalogProducts.subcategoryId)),
      leftOuterJoin(db.storeInventory,
          db.storeInventory.productId.equalsExp(db.catalogProducts.id)),
    ]);
    final tokens = searchTokens(q.text);
    final digits = q.text.replaceAll(RegExp(r'\D'), '');
    for (final t in tokens) {
      query.where(db.catalogProducts.searchText.like('%$t%'));
    }
    if (q.brandId != null) query.where(db.catalogProducts.brandId.equals(q.brandId!));
    if (q.categoryId != null) {
      query.where(db.catalogProducts.categoryId.equals(q.categoryId!) |
          db.catalogProducts.subcategoryId.equals(q.categoryId!));
    }
    if (q.status != null) {
      query.where(db.catalogProducts.status.equalsValue(q.status!));
    }
    if (q.onlyNotInInventory) query.where(db.storeInventory.id.isNull());
    if (q.hideDiscontinued && q.status == null) {
      query.where(db.catalogProducts.status.equalsValue(CommercialStatus.descontinuado).not());
    }
    if (q.ids != null) query.where(db.catalogProducts.id.isIn(q.ids!));
    query
      ..orderBy([
        OrderingTerm.asc(db.brands.name),
        OrderingTerm.asc(db.catalogProducts.name),
      ])
      ..limit(q.limit);
    final rows = await query.get();
    var views = await _hydrate(rows, cat, sub);
    // Código de barras exato vem primeiro.
    if (digits.length >= 8) {
      views.sort((a, b) {
        final ea = a.barcodes.any((c) => c.code == digits) ? 0 : 1;
        final eb = b.barcodes.any((c) => c.code == digits) ? 0 : 1;
        return ea.compareTo(eb);
      });
    }
    return views;
  }

  Future<List<ProductView>> _hydrate(
      List<TypedResult> rows, $CategoriesTable cat, $CategoriesTable sub) async {
    final ids = rows.map((r) => r.readTable(db.catalogProducts).id).toList();
    final images = await imagesFor(ids);
    final codes = await barcodesFor(ids);
    return [
      for (final r in rows)
        ProductView(
          product: r.readTable(db.catalogProducts),
          brand: r.readTable(db.brands),
          line: r.readTableOrNull(db.productLines),
          category: r.readTableOrNull(cat),
          subcategory: r.readTableOrNull(sub),
          inventory: r.readTableOrNull(db.storeInventory),
          image: images[r.readTable(db.catalogProducts).id],
          barcodes: codes[r.readTable(db.catalogProducts).id] ?? const [],
        ),
    ];
  }

  Future<Map<int, ProductImage>> imagesFor(List<int> productIds) async {
    if (productIds.isEmpty) return {};
    final result = <int, ProductImage>{};
    for (final chunk in _chunks(productIds, 500)) {
      final rows = await (db.select(db.productImages)
            ..where((i) => i.productId.isIn(chunk) & i.isPrimary.equals(true))
            ..orderBy([(i) => OrderingTerm.desc(i.id)]))
          .get();
      for (final r in rows) {
        result.putIfAbsent(r.productId, () => r);
      }
    }
    return result;
  }

  Future<Map<int, List<ProductBarcode>>> barcodesFor(List<int> productIds) async {
    if (productIds.isEmpty) return {};
    final result = <int, List<ProductBarcode>>{};
    for (final chunk in _chunks(productIds, 500)) {
      final rows = await (db.select(db.productBarcodes)
            ..where((b) => b.productId.isIn(chunk))
            ..orderBy([(b) => OrderingTerm.asc(b.id)]))
          .get();
      for (final r in rows) {
        result.putIfAbsent(r.productId, () => []).add(r);
      }
    }
    return result;
  }

  Iterable<List<int>> _chunks(List<int> list, int size) sync* {
    for (var i = 0; i < list.length; i += size) {
      yield list.sublist(i, i + size > list.length ? list.length : i + size);
    }
  }

  Future<ProductView?> byId(int productId) async {
    final cat = db.alias(db.categories, 'cat');
    final sub = db.alias(db.categories, 'sub');
    final query = db.select(db.catalogProducts).join([
      innerJoin(db.brands, db.brands.id.equalsExp(db.catalogProducts.brandId)),
      leftOuterJoin(db.productLines,
          db.productLines.id.equalsExp(db.catalogProducts.lineId)),
      leftOuterJoin(cat, cat.id.equalsExp(db.catalogProducts.categoryId)),
      leftOuterJoin(sub, sub.id.equalsExp(db.catalogProducts.subcategoryId)),
      leftOuterJoin(db.storeInventory,
          db.storeInventory.productId.equalsExp(db.catalogProducts.id)),
    ])
      ..where(db.catalogProducts.id.equals(productId));
    final rows = await query.get();
    if (rows.isEmpty) return null;
    return (await _hydrate(rows, cat, sub)).first;
  }

  /// Procura um produto pelo código lido (EAN, referência ou identificador).
  Future<ProductView?> findByCode(String rawCode) async {
    final code = rawCode.trim();
    if (code.isEmpty) return null;
    final bc = await (db.select(db.productBarcodes)..where((b) => b.code.equals(code)))
        .getSingleOrNull();
    if (bc != null) return byId(bc.productId);
    final byRef = await (db.select(db.catalogProducts)
          ..where((p) => p.referenceCode.equals(code) | p.uid.equals(code))
          ..limit(1))
        .getSingleOrNull();
    if (byRef != null) return byId(byRef.id);
    return null;
  }

  Future<int> countProducts() async {
    final c = db.catalogProducts.id.count();
    return (await (db.selectOnly(db.catalogProducts)..addColumns([c])).getSingle())
            .read(c) ??
        0;
  }

  Future<Map<String, int>> countByBrand() async {
    final c = db.catalogProducts.id.count();
    final q = db.selectOnly(db.catalogProducts).join([
      innerJoin(db.brands, db.brands.id.equalsExp(db.catalogProducts.brandId)),
    ])
      ..addColumns([db.brands.name, c])
      ..groupBy([db.brands.name])
      ..orderBy([OrderingTerm.asc(db.brands.name)]);
    return {
      for (final r in await q.get()) r.read(db.brands.name)!: r.read(c) ?? 0,
    };
  }

  Future<CatalogUpdate?> lastUpdate() => (db.select(db.catalogUpdates)
        ..orderBy([(u) => OrderingTerm.desc(u.appliedAt), (u) => OrderingTerm.desc(u.id)])
        ..limit(1))
      .getSingleOrNull();

  Future<List<CatalogUpdate>> updates() => (db.select(db.catalogUpdates)
        ..orderBy([(u) => OrderingTerm.desc(u.appliedAt), (u) => OrderingTerm.desc(u.id)]))
      .get();

  // ---------------------------------------------------------------------------
  // Escrita
  // ---------------------------------------------------------------------------

  /// Recalcula o texto de pesquisa (nome, marca, linha, categorias, códigos).
  Future<void> rebuildSearchText(int productId) async {
    final v = await byId(productId);
    if (v == null) return;
    final parts = [
      v.product.name,
      v.brand.name,
      v.line?.name ?? '',
      v.category?.name ?? '',
      v.subcategory?.name ?? '',
      v.product.volume,
      v.product.variant,
      v.product.referenceCode,
      v.product.uid,
      ...v.barcodes.map((b) => b.code),
    ];
    await (db.update(db.catalogProducts)..where((p) => p.id.equals(productId)))
        .write(CatalogProductsCompanion(searchText: Value(normalizeText(parts.join(' ')))));
  }

  /// Cadastro manual de produto (não vindo do catálogo). Os códigos de barras
  /// informados devem ter sido confirmados pelo usuário na interface.
  Future<int> createManualProduct({
    required String name,
    required String brandName,
    String lineName = '',
    String categoryName = '',
    String subcategoryName = '',
    String volume = '',
    String description = '',
    String referenceCode = '',
    String variant = '',
    List<String> confirmedBarcodes = const [],
    CommercialStatus status = CommercialStatus.ativo,
  }) {
    return db.transaction(() async {
      for (final code in confirmedBarcodes) {
        await _assertBarcodeFree(code, null);
      }
      final brand = await ensureBrand(brandName);
      final line = await ensureLine(brand.id, lineName);
      final category = await ensureCategory(categoryName);
      final sub = category == null
          ? null
          : await ensureCategory(subcategoryName, parentId: category.id);
      final now = DateTime.now();
      final id = await db.into(db.catalogProducts).insert(CatalogProductsCompanion.insert(
            uid: 'manual:${_uuid.v4()}',
            name: name.trim(),
            brandId: brand.id,
            lineId: Value(line?.id),
            categoryId: Value(category?.id),
            subcategoryId: Value(sub?.id),
            volume: Value(volume.trim()),
            description: Value(description.trim()),
            referenceCode: Value(referenceCode.trim()),
            variant: Value(variant.trim()),
            source: const Value('Cadastro manual do proprietário'),
            sourceUpdatedAt: Value(now),
            status: Value(status),
            origin: const Value(ProductOrigin.manual),
          ));
      for (final code in confirmedBarcodes) {
        await db.into(db.productBarcodes).insert(ProductBarcodesCompanion.insert(
            productId: id, code: code, format: Gtin.formatOf(code),
            source: const Value('Confirmado pelo proprietário')));
      }
      await rebuildSearchText(id);
      return id;
    });
  }

  Future<void> updateManualFields(
    int productId, {
    required String name,
    required String brandName,
    String lineName = '',
    String categoryName = '',
    String subcategoryName = '',
    String volume = '',
    String description = '',
    String referenceCode = '',
    String variant = '',
    CommercialStatus status = CommercialStatus.desconhecido,
  }) {
    return db.transaction(() async {
      final brand = await ensureBrand(brandName);
      final line = await ensureLine(brand.id, lineName);
      final category = await ensureCategory(categoryName);
      final sub = category == null
          ? null
          : await ensureCategory(subcategoryName, parentId: category.id);
      await (db.update(db.catalogProducts)..where((p) => p.id.equals(productId))).write(
        CatalogProductsCompanion(
          name: Value(name.trim()),
          brandId: Value(brand.id),
          lineId: Value(line?.id),
          categoryId: Value(category?.id),
          subcategoryId: Value(sub?.id),
          volume: Value(volume.trim()),
          description: Value(description.trim()),
          referenceCode: Value(referenceCode.trim()),
          variant: Value(variant.trim()),
          status: Value(status),
          // Produto editado pelo proprietário passa a ser protegido contra
          // sobrescrita por importações de catálogo.
          origin: const Value(ProductOrigin.manual),
          updatedAt: Value(DateTime.now()),
        ),
      );
      await rebuildSearchText(productId);
    });
  }

  Future<void> _assertBarcodeFree(String code, int? productId) async {
    final existing = await (db.select(db.productBarcodes)..where((b) => b.code.equals(code)))
        .getSingleOrNull();
    if (existing != null && existing.productId != productId) {
      throw BarcodeConflictException(code, existing.productId);
    }
  }

  /// Associa um código a um produto. Deve ser chamado somente depois da
  /// confirmação explícita do usuário.
  Future<void> addConfirmedBarcode(int productId, String code,
      {String source = 'Confirmado pelo proprietário'}) {
    final c = code.trim();
    return db.transaction(() async {
      await _assertBarcodeFree(c, productId);
      await db.into(db.productBarcodes).insert(
            ProductBarcodesCompanion.insert(
                productId: productId, code: c, format: Gtin.formatOf(c), source: Value(source)),
            mode: InsertMode.insertOrIgnore,
          );
      await rebuildSearchText(productId);
    });
  }

  Future<void> removeBarcode(int productId, String code) {
    return db.transaction(() async {
      await (db.delete(db.productBarcodes)
            ..where((b) => b.productId.equals(productId) & b.code.equals(code)))
          .go();
      await rebuildSearchText(productId);
    });
  }

  /// Define a imagem principal do produto. Imagens anteriores são mantidas
  /// como secundárias (histórico).
  Future<void> setPrimaryImage(
    int productId, {
    required String? localPath,
    String? thumbPath,
    required ImageOrigin origin,
    String remoteUrl = '',
    String license = '',
    String attribution = '',
  }) {
    return db.transaction(() async {
      await (db.update(db.productImages)..where((i) => i.productId.equals(productId)))
          .write(const ProductImagesCompanion(isPrimary: Value(false)));
      await db.into(db.productImages).insert(ProductImagesCompanion.insert(
            productId: productId,
            localPath: Value(localPath),
            thumbPath: Value(thumbPath),
            remoteUrl: Value(remoteUrl),
            license: Value(license),
            attribution: Value(attribution),
            origin: origin,
          ));
    });
  }
}
