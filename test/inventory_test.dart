import 'package:essence_pro/data/database.dart';
import 'package:essence_pro/services/catalog_repository.dart';
import 'package:essence_pro/services/inventory_service.dart';
import 'package:essence_pro/services/stock_import.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late AppDatabase db;
  late InventoryService inv;
  late CatalogRepository repo;
  late int p1, p2;

  setUp(() async {
    db = memoryDb();
    inv = InventoryService(db);
    repo = CatalogRepository(db);
    p1 = await repo.createManualProduct(
        name: 'Egeo Dolce', brandName: 'O Boticário', confirmedBarcodes: ['7891033491391']);
    p2 = await repo.createManualProduct(
        name: 'Ekos Maracujá', brandName: 'Natura', referenceCode: 'NAT-55');
  });
  tearDown(() => db.close());

  test('produto do catálogo começa sem estoque', () async {
    expect(await inv.itemForProduct(p1), isNull);
    expect(await inv.list(), isEmpty);
  });

  test('entrada cria estoque, lote, movimentação e histórico de preço', () async {
    final item = await inv.addStock(StockEntryInput(
      productId: p1,
      quantity: 10,
      costCents: 5000,
      saleCents: 9990,
      minQuantity: 2,
      lot: 'A1',
      expiresAt: DateTime(2030, 1, 1),
      supplierName: 'Distribuidora X',
      location: 'Prateleira 3',
    ));
    expect(item.quantity, 10);
    expect(item.location, 'Prateleira 3');
    final batches = await inv.batches(item.id);
    expect(batches.single.remaining, 10);
    expect(batches.single.supplierId, isNotNull);
    expect((await inv.movements(item.id)).single.type, MovementType.entrada);
    expect(await inv.priceHistory(item.id), hasLength(1));

    // Nova entrada com novo preço -> outro lote + histórico preservado.
    await inv.addStock(StockEntryInput(
        productId: p1, quantity: 5, costCents: 5500, saleCents: 10990, lot: 'A2'));
    final after = (await inv.itemForProduct(p1))!;
    expect(after.quantity, 15);
    expect(after.costCents, 5500);
    expect(after.minQuantity, 2, reason: 'mínimo não informado é preservado');
    expect(await inv.priceHistory(item.id), hasLength(2));
    expect(await inv.batches(item.id), hasLength(2));
  });

  test('validação de entrada', () async {
    expect(
      () => inv.addStock(StockEntryInput(productId: p1, quantity: 0, costCents: 1, saleCents: 0)),
      throwsA(isA<StockValidationException>()),
    );
    expect(
      () => inv.addStock(
          StockEntryInput(productId: p1, quantity: 1, costCents: 1, saleCents: 100, promoCents: 150)),
      throwsA(isA<StockValidationException>()),
    );
  });

  test('venda consome lotes por vencimento (FEFO) e preserva custo do lote', () async {
    await inv.addStock(StockEntryInput(
        productId: p1, quantity: 3, costCents: 1000, saleCents: 3000, expiresAt: DateTime(2031)));
    await inv.addStock(StockEntryInput(
        productId: p1, quantity: 2, costCents: 1200, saleCents: 3000, expiresAt: DateTime(2029)));
    final item = (await inv.itemForProduct(p1))!;
    await inv.registerSale(item.id, 3);
    final batches = await inv.batches(item.id);
    final b2029 = batches.firstWhere((b) => b.expiresAt == DateTime(2029));
    final b2031 = batches.firstWhere((b) => b.expiresAt == DateTime(2031));
    expect(b2029.remaining, 0);
    expect(b2031.remaining, 2);
    final sales = (await inv.movements(item.id)).where((m) => m.type == MovementType.venda);
    expect(sales.map((m) => m.quantity).fold<int>(0, (a, b) => a + b), -3);
    expect(sales.map((m) => m.unitCostCents).toSet(), {1000, 1200});
    expect((await inv.itemForProduct(p1))!.quantity, 2);

    expect(() => inv.registerSale(item.id, 5), throwsA(isA<InsufficientStockException>()));
    expect((await inv.itemForProduct(p1))!.quantity, 2, reason: 'transação revertida');
  });

  test('indicadores: capital investido, valor e lucro potencial', () async {
    await inv.addStock(StockEntryInput(productId: p1, quantity: 2, costCents: 1000, saleCents: 2500));
    await inv.addStock(StockEntryInput(productId: p1, quantity: 1, costCents: 1300, saleCents: 2500));
    final v = (await inv.list()).single;
    expect(v.metrics.investedCents, 3300);
    expect(v.metrics.potentialRevenueCents, 7500);
    expect(v.metrics.potentialProfitCents, 4200);
    expect(v.metrics.unitProfitCents, 1200);
    expect(v.metrics.marginBasisPoints, 4800);
    final t = await inv.totals();
    expect(t.units, 3);
    expect(t.investedCents, 3300);
  });

  test('filtros: estoque baixo, sem estoque, vencidos, vencendo, promoção, mais vendidos, margem',
      () async {
    final now = DateTime(2026, 12, 9);
    await inv.addStock(StockEntryInput(
        productId: p1, quantity: 2, costCents: 1000, saleCents: 2000, minQuantity: 3,
        promoCents: 1800, expiresAt: DateTime(2026, 12, 20)));
    await inv.addStock(StockEntryInput(
        productId: p2, quantity: 1, costCents: 500, saleCents: 2000, expiresAt: DateTime(2026, 11, 1)));
    final i2 = (await inv.itemForProduct(p2))!;
    await inv.registerSale(i2.id, 1);
    // Lote vencido zerado não conta mais como vencido.
    expect((await inv.list(filter: InventoryFilter.vencidos, now: now)), isEmpty);
    await inv.addStock(StockEntryInput(
        productId: p2, quantity: 4, costCents: 500, saleCents: 2000, expiresAt: DateTime(2026, 12, 1)));

    Future<List<String>> names(InventoryFilter f) async =>
        (await inv.list(filter: f, now: now)).map((v) => v.product.product.name).toList();

    expect(await names(InventoryFilter.estoqueBaixo), ['Egeo Dolce']);
    expect(await names(InventoryFilter.proximosVencimento), ['Egeo Dolce']);
    expect(await names(InventoryFilter.vencidos), ['Ekos Maracujá']);
    expect(await names(InventoryFilter.promocao), ['Egeo Dolce']);
    expect(await names(InventoryFilter.maisVendidos), ['Ekos Maracujá']);
    expect(await names(InventoryFilter.maiorMargem), ['Ekos Maracujá', 'Egeo Dolce']);
    expect(await names(InventoryFilter.disponiveis), hasLength(2));

    final i1 = (await inv.itemForProduct(p1))!;
    await inv.registerSale(i1.id, 2);
    expect(await names(InventoryFilter.semEstoque), ['Egeo Dolce']);
  });

  test('alteração de preços gera histórico e respeita validação', () async {
    final item = await inv.addStock(
        StockEntryInput(productId: p1, quantity: 1, costCents: 1000, saleCents: 2000));
    await inv.updateCommercial(item.id,
        costCents: 1000, saleCents: 2200, promoCents: 2100, minQuantity: 1, location: 'A', notes: '');
    await inv.updateCommercial(item.id,
        costCents: 1000, saleCents: 2200, promoCents: 2100, minQuantity: 2, location: 'B', notes: '');
    expect(await inv.priceHistory(item.id), hasLength(2));
  });

  test('cadastro em massa é atômico', () async {
    expect(
      () => inv.bulkAddStock([
        StockEntryInput(productId: p1, quantity: 1, costCents: 100, saleCents: 200),
        StockEntryInput(productId: p2, quantity: -1, costCents: 100, saleCents: 200),
      ]),
      throwsA(isA<StockValidationException>()),
    );
    expect(await db.select(db.storeInventory).get(), isEmpty);
    await inv.bulkAddStock([
      StockEntryInput(productId: p1, quantity: 1, costCents: 100, saleCents: 200),
      StockEntryInput(productId: p2, quantity: 2, costCents: 100, saleCents: 200),
    ]);
    expect((await inv.totals()).units, 3);
  });

  test('planilha de estoque: pré-visualização, validação e confirmação', () async {
    const csv = '''ean;referencia;quantidade;custo;venda;promocional;minimo;lote;validade;fornecedor
7891033491391;;3;45,90;89,90;;1;L9;12/2027;Fornecedor A
;NAT-55;2;R\$ 30,00;59,90;49,90;;;;
9999999999994;;1;1;2;;;;;
7891033491391;;x;1;2;;;;;
;NAT-55;1;10;;;;;31/02/2027;
''';
    final importer = StockImporter(db);
    final preview = await importer.preview(csv);
    expect(preview.valid, hasLength(2));
    expect(preview.invalid, hasLength(3));
    expect(preview.invalid[0].errors.single, contains('não encontrado'));
    expect(preview.invalid[1].errors.single, contains('Quantidade'));
    expect(preview.invalid[2].errors, anyElement(contains('Validade')));
    expect(await db.select(db.storeInventory).get(), isEmpty, reason: 'nada antes de confirmar');
    await importer.apply(preview);
    final i1 = (await inv.itemForProduct(p1))!;
    expect(i1.quantity, 3);
    expect(i1.costCents, 4590);
    expect(i1.saleCents, 8990);
    final b = (await inv.batches(i1.id)).single;
    expect(b.lot, 'L9');
    expect(b.expiresAt, DateTime(2027, 12, 31));
    final i2 = (await inv.itemForProduct(p2))!;
    expect(i2.promoCents, 4990);
  });
}
