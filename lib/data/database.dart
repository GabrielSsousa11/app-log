import 'package:drift/drift.dart';

part 'database.g.dart';

/// Situação comercial de um produto do catálogo.
enum CommercialStatus { ativo, descontinuado, desconhecido }

/// Origem de um registro do catálogo.
enum ProductOrigin { catalogo, manual }

/// Origem de uma imagem.
enum ImageOrigin { catalogo, importada, camera, galeria }

/// Tipo de movimentação de estoque.
enum MovementType { entrada, venda, ajuste, perda, devolucao }

@DataClassName('Brand')
class Brands extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get slug => text().unique()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('ProductLine')
class ProductLines extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get brandId => integer().references(Brands, #id)();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get slug => text()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {brandId, slug},
      ];
}

@DataClassName('Category')
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Nulo para categorias principais; preenchido para subcategorias.
  IntColumn get parentId => integer().nullable().references(Categories, #id)();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get slug => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(100))();
}

@DataClassName('CatalogProduct')
class CatalogProducts extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Identificador único estável (ex.: `obf:7891033491391`, `manual:<uuid>`).
  TextColumn get uid => text().unique()();
  TextColumn get name => text().withLength(min: 1, max: 300)();
  IntColumn get brandId => integer().references(Brands, #id)();
  IntColumn get lineId => integer().nullable().references(ProductLines, #id)();
  @ReferenceName('productsInCategory')
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  @ReferenceName('productsInSubcategory')
  IntColumn get subcategoryId =>
      integer().nullable().references(Categories, #id)();
  TextColumn get volume => text().withDefault(const Constant(''))();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get referenceCode => text().withDefault(const Constant(''))();
  TextColumn get variant => text().withDefault(const Constant(''))();
  TextColumn get source => text().withDefault(const Constant(''))();
  TextColumn get sourceUrl => text().withDefault(const Constant(''))();

  /// Data da última atualização informada pela fonte.
  DateTimeColumn get sourceUpdatedAt => dateTime().nullable()();
  TextColumn get status => textEnum<CommercialStatus>()
      .withDefault(Constant(CommercialStatus.desconhecido.name))();
  TextColumn get origin =>
      textEnum<ProductOrigin>().withDefault(Constant(ProductOrigin.catalogo.name))();

  /// Texto normalizado (sem acentos, minúsculo) usado pela pesquisa.
  TextColumn get searchText => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('ProductImage')
class ProductImages extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId =>
      integer().references(CatalogProducts, #id, onDelete: KeyAction.cascade)();

  /// Caminho local: `asset:` para imagens embarcadas ou caminho absoluto.
  TextColumn get localPath => text().nullable()();
  TextColumn get thumbPath => text().nullable()();

  /// URL remota autorizada (baixada sob demanda quando há licença).
  TextColumn get remoteUrl => text().withDefault(const Constant(''))();
  TextColumn get license => text().withDefault(const Constant(''))();
  TextColumn get attribution => text().withDefault(const Constant(''))();
  TextColumn get origin => textEnum<ImageOrigin>()();
  BoolColumn get isPrimary => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('ProductBarcode')
class ProductBarcodes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId =>
      integer().references(CatalogProducts, #id, onDelete: KeyAction.cascade)();
  TextColumn get code => text().unique()();

  /// EAN13, EAN8, UPC, GTIN14 ou INTERNO.
  TextColumn get format => text()();
  TextColumn get source => text().withDefault(const Constant(''))();
  DateTimeColumn get confirmedAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('Supplier')
class Suppliers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 160).unique()();
  TextColumn get contact => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Estoque físico da loja. Independente do catálogo: só existe quando o
/// proprietário adiciona o produto ao estoque.
@DataClassName('InventoryItem')
class StoreInventory extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId =>
      integer().unique().references(CatalogProducts, #id)();

  /// Quantidade atual (soma dos lotes), mantida na mesma transação.
  IntColumn get quantity => integer().withDefault(const Constant(0))();
  IntColumn get costCents => integer().withDefault(const Constant(0))();
  IntColumn get saleCents => integer().withDefault(const Constant(0))();
  IntColumn get promoCents => integer().nullable()();
  IntColumn get minQuantity => integer().withDefault(const Constant(0))();
  TextColumn get location => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('InventoryBatch')
class InventoryBatches extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get inventoryId => integer().references(StoreInventory, #id)();
  TextColumn get lot => text().withDefault(const Constant(''))();
  IntColumn get initialQuantity => integer()();
  IntColumn get remaining => integer()();
  IntColumn get unitCostCents => integer()();
  DateTimeColumn get acquiredAt => dateTime()();
  DateTimeColumn get expiresAt => dateTime().nullable()();
  IntColumn get supplierId => integer().nullable().references(Suppliers, #id)();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('InventoryMovement')
class InventoryMovements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get inventoryId => integer().references(StoreInventory, #id)();
  IntColumn get batchId =>
      integer().nullable().references(InventoryBatches, #id)();
  TextColumn get type => textEnum<MovementType>()();

  /// Positivo para entradas, negativo para saídas.
  IntColumn get quantity => integer()();
  IntColumn get unitCostCents => integer().withDefault(const Constant(0))();
  IntColumn get unitPriceCents => integer().withDefault(const Constant(0))();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('PriceHistoryEntry')
class PriceHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get inventoryId => integer().references(StoreInventory, #id)();
  IntColumn get costCents => integer()();
  IntColumn get saleCents => integer()();
  IntColumn get promoCents => integer().nullable()();
  TextColumn get reason => text().withDefault(const Constant(''))();
  DateTimeColumn get changedAt => dateTime().withDefault(currentDateAndTime)();
}

@DataClassName('CatalogUpdate')
class CatalogUpdates extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get source => text()();
  TextColumn get fileName => text().withDefault(const Constant(''))();
  TextColumn get version => text().withDefault(const Constant(''))();
  IntColumn get added => integer().withDefault(const Constant(0))();
  IntColumn get updated => integer().withDefault(const Constant(0))();
  IntColumn get unchanged => integer().withDefault(const Constant(0))();
  IntColumn get discontinued => integer().withDefault(const Constant(0))();
  IntColumn get duplicates => integer().withDefault(const Constant(0))();
  IntColumn get skipped => integer().withDefault(const Constant(0))();
  TextColumn get summary => text().withDefault(const Constant(''))();
  DateTimeColumn get appliedAt => dateTime().withDefault(currentDateAndTime)();
}

@DriftDatabase(tables: [
  Brands,
  ProductLines,
  Categories,
  CatalogProducts,
  ProductImages,
  ProductBarcodes,
  Suppliers,
  StoreInventory,
  InventoryBatches,
  InventoryMovements,
  PriceHistory,
  CatalogUpdates,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Versão do esquema. Toda alteração estrutural deve incrementar este valor
  /// e adicionar um passo em [_migrationSteps]; os dados nunca são apagados.
  static const int currentSchemaVersion = 1;

  @override
  int get schemaVersion => currentSchemaVersion;

  /// Passos de migração versionados: chave = versão de destino.
  /// Ex.: `2: (m, db) async => m.addColumn(db.storeInventory, db.storeInventory.x)`.
  static final Map<int, Future<void> Function(Migrator m, AppDatabase db)>
      _migrationSteps = {};

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
        },
        onUpgrade: (m, from, to) async {
          for (var v = from + 1; v <= to; v++) {
            final step = _migrationSteps[v];
            if (step == null) {
              throw StateError('Migração ausente para a versão $v');
            }
            await step(m, this);
          }
          await _createIndexes();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Future<void> _createIndexes() async {
    const statements = [
      'CREATE INDEX IF NOT EXISTS idx_products_search ON catalog_products (search_text)',
      'CREATE INDEX IF NOT EXISTS idx_products_name ON catalog_products (name)',
      'CREATE INDEX IF NOT EXISTS idx_products_brand ON catalog_products (brand_id)',
      'CREATE INDEX IF NOT EXISTS idx_products_category ON catalog_products (category_id)',
      'CREATE INDEX IF NOT EXISTS idx_products_reference ON catalog_products (reference_code)',
      'CREATE INDEX IF NOT EXISTS idx_products_status ON catalog_products (status)',
      'CREATE INDEX IF NOT EXISTS idx_barcodes_product ON product_barcodes (product_id)',
      'CREATE INDEX IF NOT EXISTS idx_images_product ON product_images (product_id)',
      'CREATE INDEX IF NOT EXISTS idx_lines_brand ON product_lines (brand_id)',
      'CREATE INDEX IF NOT EXISTS idx_categories_parent ON categories (parent_id)',
      'CREATE INDEX IF NOT EXISTS idx_batches_inventory ON inventory_batches (inventory_id)',
      'CREATE INDEX IF NOT EXISTS idx_batches_expiry ON inventory_batches (expires_at)',
      'CREATE INDEX IF NOT EXISTS idx_movements_inventory ON inventory_movements (inventory_id, created_at)',
      'CREATE INDEX IF NOT EXISTS idx_movements_type ON inventory_movements (type)',
      'CREATE INDEX IF NOT EXISTS idx_price_history_inventory ON price_history (inventory_id, changed_at)',
    ];
    for (final s in statements) {
      await customStatement(s);
    }
  }
}
