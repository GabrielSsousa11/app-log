import 'package:drift/drift.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/database.dart';
import 'catalog_repository.dart';

/// Dados de entrada para adicionar unidades ao estoque.
class StockEntryInput {
  StockEntryInput({
    required this.productId,
    required this.quantity,
    required this.costCents,
    required this.saleCents,
    this.promoCents,
    this.minQuantity,
    DateTime? acquiredAt,
    this.expiresAt,
    this.lot = '',
    this.supplierName = '',
    this.location,
    this.notes = '',
  }) : acquiredAt = acquiredAt ?? DateTime.now();

  final int productId;
  final int quantity;
  final int costCents;
  final int saleCents;
  final int? promoCents;
  final int? minQuantity;
  final DateTime acquiredAt;
  final DateTime? expiresAt;
  final String lot;
  final String supplierName;
  final String? location;
  final String notes;

  List<String> validate() {
    final e = <String>[];
    if (quantity <= 0) e.add('Quantidade deve ser maior que zero.');
    if (costCents < 0) e.add('Preço de custo inválido.');
    if (saleCents <= 0) e.add('Preço de venda deve ser maior que zero.');
    if (promoCents != null && (promoCents! <= 0 || promoCents! >= saleCents)) {
      e.add('Preço promocional deve ser maior que zero e menor que o preço de venda.');
    }
    if (minQuantity != null && minQuantity! < 0) e.add('Quantidade mínima inválida.');
    if (expiresAt != null && expiresAt!.isBefore(DateTime(2000))) {
      e.add('Data de validade inválida.');
    }
    return e;
  }
}

class InsufficientStockException implements Exception {
  InsufficientStockException(this.available, this.requested);
  final int available;
  final int requested;
  @override
  String toString() =>
      'Estoque insuficiente: disponível $available, solicitado $requested.';
}

class StockValidationException implements Exception {
  StockValidationException(this.errors);
  final List<String> errors;
  @override
  String toString() => errors.join('\n');
}

/// Filtros do estoque.
enum InventoryFilter {
  todos('Todos'),
  disponiveis('Disponíveis'),
  semEstoque('Sem estoque'),
  estoqueBaixo('Estoque baixo'),
  proximosVencimento('Vencendo'),
  vencidos('Vencidos'),
  promocao('Em promoção'),
  maisVendidos('Mais vendidos'),
  maiorMargem('Maior margem');

  const InventoryFilter(this.label);
  final String label;
}

/// Linha do estoque com indicadores calculados.
class InventoryView {
  InventoryView({
    required this.item,
    required this.product,
    required this.metrics,
    required this.soldUnits,
    required this.nextExpiry,
    required this.expiredUnits,
    required this.expiringUnits,
  });

  final InventoryItem item;
  final ProductView product;
  final PriceMetrics metrics;
  final int soldUnits;
  final DateTime? nextExpiry;
  final int expiredUnits;
  final int expiringUnits;

  bool get isLow => item.minQuantity > 0 && item.quantity <= item.minQuantity;
  bool get isOut => item.quantity <= 0;
}

class InventoryTotals {
  const InventoryTotals({
    this.items = 0,
    this.units = 0,
    this.investedCents = 0,
    this.potentialRevenueCents = 0,
    this.potentialProfitCents = 0,
    this.low = 0,
    this.out = 0,
    this.expiring = 0,
    this.expired = 0,
  });
  final int items;
  final int units;
  final int investedCents;
  final int potentialRevenueCents;
  final int potentialProfitCents;
  final int low;
  final int out;
  final int expiring;
  final int expired;
}

class InventoryService {
  InventoryService(this.db) : catalog = CatalogRepository(db);

  final AppDatabase db;
  final CatalogRepository catalog;

  static const expiringWindowDays = 30;

  Future<InventoryItem?> itemForProduct(int productId) =>
      (db.select(db.storeInventory)..where((i) => i.productId.equals(productId)))
          .getSingleOrNull();

  /// Adiciona unidades ao estoque criando um lote, uma movimentação de
  /// entrada e, se os preços mudarem, um registro no histórico de preços.
  Future<InventoryItem> addStock(StockEntryInput input) async {
    final errors = input.validate();
    if (errors.isNotEmpty) throw StockValidationException(errors);
    return db.transaction(() => _addStockInTx(input));
  }

  /// Cadastro em massa: tudo ou nada.
  Future<int> bulkAddStock(List<StockEntryInput> inputs) async {
    final errors = <String>[];
    for (var i = 0; i < inputs.length; i++) {
      for (final e in inputs[i].validate()) {
        errors.add('Item ${i + 1}: $e');
      }
    }
    if (errors.isNotEmpty) throw StockValidationException(errors);
    return db.transaction(() async {
      for (final input in inputs) {
        await _addStockInTx(input);
      }
      return inputs.length;
    });
  }

  Future<InventoryItem> _addStockInTx(StockEntryInput input) async {
    int? supplierId;
    if (input.supplierName.trim().isNotEmpty) {
      supplierId = (await catalog.ensureSupplier(input.supplierName)).id;
    }
    var item = await itemForProduct(input.productId);
    final now = DateTime.now();
    if (item == null) {
      final id = await db.into(db.storeInventory).insert(StoreInventoryCompanion.insert(
            productId: input.productId,
            costCents: Value(input.costCents),
            saleCents: Value(input.saleCents),
            promoCents: Value(input.promoCents),
            minQuantity: Value(input.minQuantity ?? 0),
            location: Value(input.location ?? ''),
            notes: Value(input.notes),
          ));
      item = await (db.select(db.storeInventory)..where((i) => i.id.equals(id))).getSingle();
      await _recordPrice(item.id, input.costCents, input.saleCents, input.promoCents,
          'Cadastro inicial');
    } else {
      final priceChanged = item.costCents != input.costCents ||
          item.saleCents != input.saleCents ||
          item.promoCents != input.promoCents;
      await (db.update(db.storeInventory)..where((i) => i.id.equals(item!.id))).write(
        StoreInventoryCompanion(
          costCents: Value(input.costCents),
          saleCents: Value(input.saleCents),
          promoCents: Value(input.promoCents),
          minQuantity: input.minQuantity == null ? const Value.absent() : Value(input.minQuantity!),
          location: input.location == null ? const Value.absent() : Value(input.location!),
          updatedAt: Value(now),
        ),
      );
      if (priceChanged) {
        await _recordPrice(item.id, input.costCents, input.saleCents, input.promoCents,
            'Entrada de estoque');
      }
    }
    final batchId = await db.into(db.inventoryBatches).insert(InventoryBatchesCompanion.insert(
          inventoryId: item.id,
          lot: Value(input.lot.trim()),
          initialQuantity: input.quantity,
          remaining: input.quantity,
          unitCostCents: input.costCents,
          acquiredAt: input.acquiredAt,
          expiresAt: Value(input.expiresAt),
          supplierId: Value(supplierId),
          notes: Value(input.notes),
        ));
    await db.into(db.inventoryMovements).insert(InventoryMovementsCompanion.insert(
          inventoryId: item.id,
          batchId: Value(batchId),
          type: MovementType.entrada,
          quantity: input.quantity,
          unitCostCents: Value(input.costCents),
          unitPriceCents: Value(input.saleCents),
          note: Value(input.lot.isEmpty ? '' : 'Lote ${input.lot}'),
        ));
    await _syncQuantity(item.id);
    return (db.select(db.storeInventory)..where((i) => i.id.equals(item!.id))).getSingle();
  }

  Future<void> _recordPrice(int inventoryId, int cost, int sale, int? promo, String reason) {
    return db.into(db.priceHistory).insert(PriceHistoryCompanion.insert(
        inventoryId: inventoryId,
        costCents: cost,
        saleCents: sale,
        promoCents: Value(promo),
        reason: Value(reason)));
  }

  Future<void> _syncQuantity(int inventoryId) async {
    final sum = db.inventoryBatches.remaining.sum();
    final total = (await (db.selectOnly(db.inventoryBatches)
              ..addColumns([sum])
              ..where(db.inventoryBatches.inventoryId.equals(inventoryId)))
            .getSingle())
        .read(sum);
    await (db.update(db.storeInventory)..where((i) => i.id.equals(inventoryId))).write(
        StoreInventoryCompanion(quantity: Value(total ?? 0), updatedAt: Value(DateTime.now())));
  }

  /// Atualiza preços e dados comerciais. Mudanças de preço são registradas
  /// no histórico (o histórico nunca é apagado).
  Future<void> updateCommercial(
    int inventoryId, {
    required int costCents,
    required int saleCents,
    int? promoCents,
    required int minQuantity,
    required String location,
    required String notes,
  }) {
    if (saleCents <= 0 || costCents < 0) {
      throw StockValidationException(['Preços inválidos.']);
    }
    if (promoCents != null && (promoCents <= 0 || promoCents >= saleCents)) {
      throw StockValidationException(
          ['Preço promocional deve ser maior que zero e menor que o preço de venda.']);
    }
    return db.transaction(() async {
      final item = await (db.select(db.storeInventory)..where((i) => i.id.equals(inventoryId)))
          .getSingle();
      await (db.update(db.storeInventory)..where((i) => i.id.equals(inventoryId))).write(
        StoreInventoryCompanion(
          costCents: Value(costCents),
          saleCents: Value(saleCents),
          promoCents: Value(promoCents),
          minQuantity: Value(minQuantity),
          location: Value(location),
          notes: Value(notes),
          updatedAt: Value(DateTime.now()),
        ),
      );
      if (item.costCents != costCents ||
          item.saleCents != saleCents ||
          item.promoCents != promoCents) {
        await _recordPrice(inventoryId, costCents, saleCents, promoCents, 'Alteração manual');
      }
    });
  }

  /// Registra uma venda consumindo os lotes por ordem de vencimento (FEFO).
  Future<void> registerSale(int inventoryId, int quantity,
      {int? unitPriceCents, String note = ''}) {
    if (quantity <= 0) throw StockValidationException(['Quantidade inválida.']);
    return db.transaction(() async {
      final item = await (db.select(db.storeInventory)..where((i) => i.id.equals(inventoryId)))
          .getSingle();
      final price = unitPriceCents ??
          PriceMetrics(
                  costCents: item.costCents,
                  saleCents: item.saleCents,
                  promoCents: item.promoCents)
              .effectivePriceCents;
      await _consume(item, quantity, MovementType.venda, price, note);
    });
  }

  /// Baixa por perda/avaria/vencimento.
  Future<void> registerLoss(int inventoryId, int quantity, {String note = ''}) {
    if (quantity <= 0) throw StockValidationException(['Quantidade inválida.']);
    return db.transaction(() async {
      final item = await (db.select(db.storeInventory)..where((i) => i.id.equals(inventoryId)))
          .getSingle();
      await _consume(item, quantity, MovementType.perda, 0, note);
    });
  }

  Future<void> _consume(
      InventoryItem item, int quantity, MovementType type, int price, String note) async {
    final batches = await (db.select(db.inventoryBatches)
          ..where((b) => b.inventoryId.equals(item.id) & b.remaining.isBiggerThanValue(0)))
        .get();
    batches.sort((a, b) {
      // Lotes com validade primeiro (mais próxima), depois os mais antigos.
      if (a.expiresAt != null && b.expiresAt != null) {
        final c = a.expiresAt!.compareTo(b.expiresAt!);
        if (c != 0) return c;
      } else if (a.expiresAt != null) {
        return -1;
      } else if (b.expiresAt != null) {
        return 1;
      }
      final c = a.acquiredAt.compareTo(b.acquiredAt);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    final available = batches.fold<int>(0, (s, b) => s + b.remaining);
    if (available < quantity) throw InsufficientStockException(available, quantity);
    var left = quantity;
    for (final b in batches) {
      if (left == 0) break;
      final take = left < b.remaining ? left : b.remaining;
      await (db.update(db.inventoryBatches)..where((x) => x.id.equals(b.id)))
          .write(InventoryBatchesCompanion(remaining: Value(b.remaining - take)));
      await db.into(db.inventoryMovements).insert(InventoryMovementsCompanion.insert(
            inventoryId: item.id,
            batchId: Value(b.id),
            type: type,
            quantity: -take,
            unitCostCents: Value(b.unitCostCents),
            unitPriceCents: Value(price),
            note: Value(note),
          ));
      left -= take;
    }
    await _syncQuantity(item.id);
  }

  Future<List<InventoryBatch>> batches(int inventoryId) => (db.select(db.inventoryBatches)
        ..where((b) => b.inventoryId.equals(inventoryId))
        ..orderBy([(b) => OrderingTerm.desc(b.acquiredAt), (b) => OrderingTerm.desc(b.id)]))
      .get();

  Future<List<InventoryMovement>> movements(int inventoryId) =>
      (db.select(db.inventoryMovements)
            ..where((m) => m.inventoryId.equals(inventoryId))
            ..orderBy([(m) => OrderingTerm.desc(m.createdAt), (m) => OrderingTerm.desc(m.id)]))
          .get();

  Future<List<PriceHistoryEntry>> priceHistory(int inventoryId) =>
      (db.select(db.priceHistory)
            ..where((m) => m.inventoryId.equals(inventoryId))
            ..orderBy([(m) => OrderingTerm.desc(m.changedAt), (m) => OrderingTerm.desc(m.id)]))
          .get();

  /// Lista o estoque com indicadores e aplica o filtro solicitado.
  Future<List<InventoryView>> list({
    InventoryFilter filter = InventoryFilter.todos,
    String text = '',
    DateTime? now,
  }) async {
    final today = Dates.today(now);
    final soon = today.add(const Duration(days: expiringWindowDays));
    final items = await db.select(db.storeInventory).get();
    if (items.isEmpty) return [];
    final productIds = items.map((i) => i.productId).toList();
    final productsById = <int, ProductView>{};
    // Reaproveita a pesquisa (com filtro textual) para hidratar produtos.
    final views = await catalog
        .search(CatalogQuery(text: text, ids: productIds, limit: productIds.length));
    for (final v in views) {
      productsById[v.id] = v;
    }
    final allBatches = await (db.select(db.inventoryBatches)
          ..where((b) => b.remaining.isBiggerThanValue(0)))
        .get();
    final batchesByInv = <int, List<InventoryBatch>>{};
    for (final b in allBatches) {
      batchesByInv.putIfAbsent(b.inventoryId, () => []).add(b);
    }
    final soldSum = db.inventoryMovements.quantity.sum();
    final soldRows = await (db.selectOnly(db.inventoryMovements)
          ..addColumns([db.inventoryMovements.inventoryId, soldSum])
          ..where(db.inventoryMovements.type.equalsValue(MovementType.venda))
          ..groupBy([db.inventoryMovements.inventoryId]))
        .get();
    final sold = {
      for (final r in soldRows)
        r.read(db.inventoryMovements.inventoryId)!: -(r.read(soldSum) ?? 0),
    };

    final result = <InventoryView>[];
    for (final item in items) {
      final product = productsById[item.productId];
      if (product == null) continue;
      final bs = batchesByInv[item.id] ?? const [];
      final invested = bs.fold<int>(0, (s, b) => s + b.remaining * b.unitCostCents);
      DateTime? next;
      var expired = 0, expiring = 0;
      for (final b in bs) {
        final e = b.expiresAt;
        if (e == null) continue;
        final day = Dates.today(e);
        if (day.isBefore(today)) {
          expired += b.remaining;
        } else {
          if (next == null || day.isBefore(next)) next = day;
          if (!day.isAfter(soon)) expiring += b.remaining;
        }
      }
      result.add(InventoryView(
        item: item,
        product: product,
        metrics: PriceMetrics(
          costCents: item.costCents,
          saleCents: item.saleCents,
          promoCents: item.promoCents,
          quantity: item.quantity,
          investedCents: invested,
        ),
        soldUnits: sold[item.id] ?? 0,
        nextExpiry: next,
        expiredUnits: expired,
        expiringUnits: expiring,
      ));
    }

    Iterable<InventoryView> out = result;
    switch (filter) {
      case InventoryFilter.todos:
        break;
      case InventoryFilter.disponiveis:
        out = out.where((v) => v.item.quantity > 0);
      case InventoryFilter.semEstoque:
        out = out.where((v) => v.isOut);
      case InventoryFilter.estoqueBaixo:
        out = out.where((v) => v.isLow);
      case InventoryFilter.proximosVencimento:
        out = out.where((v) => v.expiringUnits > 0);
      case InventoryFilter.vencidos:
        out = out.where((v) => v.expiredUnits > 0);
      case InventoryFilter.promocao:
        out = out.where((v) => v.metrics.hasPromo);
      case InventoryFilter.maisVendidos:
        out = out.where((v) => v.soldUnits > 0);
      case InventoryFilter.maiorMargem:
        out = out.where((v) => v.metrics.marginBasisPoints != null);
    }
    final list = out.toList();
    switch (filter) {
      case InventoryFilter.maisVendidos:
        list.sort((a, b) => b.soldUnits.compareTo(a.soldUnits));
      case InventoryFilter.maiorMargem:
        list.sort((a, b) => b.metrics.marginBasisPoints!.compareTo(a.metrics.marginBasisPoints!));
      case InventoryFilter.proximosVencimento:
      case InventoryFilter.vencidos:
        list.sort((a, b) => (a.nextExpiry ?? DateTime(9999)).compareTo(b.nextExpiry ?? DateTime(9999)));
      default:
        list.sort((a, b) => a.product.product.name.toLowerCase().compareTo(b.product.product.name.toLowerCase()));
    }
    return list;
  }

  Future<InventoryTotals> totals({DateTime? now}) async {
    final all = await list(now: now);
    var units = 0, invested = 0, revenue = 0, profit = 0, low = 0, out = 0, expiring = 0, expired = 0;
    for (final v in all) {
      units += v.item.quantity;
      invested += v.metrics.investedCents;
      revenue += v.metrics.potentialRevenueCents;
      profit += v.metrics.potentialProfitCents;
      if (v.isLow) low++;
      if (v.isOut) out++;
      if (v.expiringUnits > 0) expiring++;
      if (v.expiredUnits > 0) expired++;
    }
    return InventoryTotals(
      items: all.length,
      units: units,
      investedCents: invested,
      potentialRevenueCents: revenue,
      potentialProfitCents: profit,
      low: low,
      out: out,
      expiring: expiring,
      expired: expired,
    );
  }
}
