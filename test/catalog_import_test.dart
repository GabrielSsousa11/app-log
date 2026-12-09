import 'dart:convert';
import 'dart:io';

import 'package:essence_pro/data/database.dart';
import 'package:essence_pro/services/catalog_import.dart';
import 'package:essence_pro/services/catalog_repository.dart';
import 'package:essence_pro/services/inventory_service.dart';
import 'package:essence_pro/services/seed_loader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers.dart';

const csv1 = '''id_externo;nome;marca;linha;categoria;subcategoria;volume;ean;referencia;situacao;fonte
loja:1;Kaiak Clássico Desodorante Colônia;Natura;Kaiak;Perfumaria masculina;Desodorante colônia;100 ml;7898496310474;REF-1;ativo;Catálogo da loja
loja:2;Match Leave-in;O Boticário;Match;Produtos capilares;Leave-in;150 ml;7891033491391;;ativo;Catálogo da loja
loja:3;Produto repetido;Natura;;;;;7898496310474;;;Catálogo da loja
loja:4;Código inválido;Avon;;;;;7891033491392;;;Catálogo da loja
;;Avon;;;;;;;;
''';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));
  late AppDatabase db;
  late CatalogImporter importer;
  late CatalogRepository repo;

  setUp(() {
    db = memoryDb();
    importer = CatalogImporter(db);
    repo = CatalogRepository(db);
  });
  tearDown(() => db.close());

  test('pré-visualiza novos, duplicados no arquivo e erros', () async {
    final parsed = CatalogParser.parseCsv(csv1);
    expect(parsed.errors, hasLength(1)); // linha sem nome
    final plan = await importer.plan(parsed, sourceLabel: 'Catálogo da loja');
    expect(plan.count(ImportAction.novo), 3);
    expect(plan.count(ImportAction.duplicadoNoArquivo), 1);
    final invalid = plan.items.firstWhere((i) => i.record.externalId == 'loja:4');
    expect(invalid.record.barcodes, isEmpty);
    expect(invalid.record.warnings.single, contains('dígito verificador'));
    // Nada é gravado antes da confirmação.
    expect(await repo.countProducts(), 0);
  });

  test('aplica, pesquisa e registra a atualização', () async {
    final plan = await importer.plan(CatalogParser.parseCsv(csv1), sourceLabel: 'Catálogo da loja');
    final result = await importer.apply(plan);
    expect(result.update.added, 3);
    expect(result.update.duplicates, 1);
    expect(await repo.countProducts(), 3);

    final byName = await repo.search(const CatalogQuery(text: 'kaiak classico'));
    expect(byName.single.brand.name, 'Natura');
    expect(byName.single.line?.name, 'Kaiak');
    expect(byName.single.category?.name, 'Perfumaria masculina');
    expect(byName.single.subcategory?.name, 'Desodorante colônia');

    expect((await repo.search(const CatalogQuery(text: '7891033491391'))).single.product.name,
        'Match Leave-in');
    expect((await repo.search(const CatalogQuery(text: 'REF-1'))).single.product.uid, 'loja:1');
    expect((await repo.search(const CatalogQuery(text: 'boticario'))), hasLength(1));
    expect((await repo.search(const CatalogQuery(text: 'capilares'))), hasLength(1));
    expect((await repo.findByCode('7898496310474'))!.product.uid, 'loja:1');
    expect((await repo.lastUpdate())!.added, 3);
  });

  test('atualização mostra diferenças, não apaga campos e não toca no estoque', () async {
    await importer.apply(
        await importer.plan(CatalogParser.parseCsv(csv1), sourceLabel: 'Catálogo da loja'));
    final kaiak = (await repo.findByCode('7898496310474'))!;
    final inventory = InventoryService(db);
    await inventory.addStock(StockEntryInput(
        productId: kaiak.id, quantity: 5, costCents: 8000, saleCents: 15990, lot: 'L1'));

    const csv2 = '''id_externo;nome;marca;volume;descricao;situacao;ean
loja:1;Kaiak Clássico Desodorante Colônia;Natura;100 ml;Nova descrição;descontinuado;7898496310474|7891033926497
loja:2;Match Leave-in;O Boticário;;;;
''';
    final plan = await importer.plan(CatalogParser.parseCsv(csv2), sourceLabel: 'Catálogo da loja');
    final item = plan.items.firstWhere((i) => i.record.externalId == 'loja:1');
    expect(item.action, ImportAction.atualizar);
    expect(item.changes.map((c) => c.field), containsAll(['Descrição', 'Situação']));
    expect(item.newBarcodesForExisting, ['7891033926497']);
    final match = plan.items.firstWhere((i) => i.record.externalId == 'loja:2');
    expect(match.action, ImportAction.semAlteracao, reason: 'campos vazios não apagam dados');
    expect(plan.missingFromSource.map((p) => p.uid), ['loja:4']); // loja:3 era duplicado

    // Sem confirmação o novo código NÃO é associado.
    await importer.apply(plan);
    var v = (await repo.findByCode('7898496310474'))!;
    expect(v.barcodes.map((b) => b.code), ['7898496310474']);
    expect(v.product.status, CommercialStatus.descontinuado);
    expect(v.product.volume, '100 ml');
    expect(v.line?.name, 'Kaiak', reason: 'linha vazia no arquivo é preservada');

    // Estoque, lote e preços do proprietário intactos.
    final item2 = (await inventory.itemForProduct(kaiak.id))!;
    expect(item2.quantity, 5);
    expect(item2.costCents, 8000);
    expect(item2.saleCents, 15990);
    expect((await inventory.batches(item2.id)).single.lot, 'L1');
    expect(await inventory.priceHistory(item2.id), hasLength(1));

    // Com confirmação explícita o código é associado.
    final plan2 = await importer.plan(CatalogParser.parseCsv(csv2), sourceLabel: 'Catálogo da loja');
    final row = plan2.items.firstWhere((i) => i.record.externalId == 'loja:1').record.rowNumber;
    await importer.apply(plan2, approvedBarcodeRows: {row});
    v = (await repo.findByCode('7891033926497'))!;
    expect(v.product.uid, 'loja:1');
  });

  test('marca ausentes como descontinuados somente quando solicitado', () async {
    await importer.apply(
        await importer.plan(CatalogParser.parseCsv(csv1), sourceLabel: 'Catálogo da loja'));
    const partial = 'id_externo;nome;marca\nloja:1;Kaiak Clássico Desodorante Colônia;Natura\n';
    final plan = await importer.plan(CatalogParser.parseCsv(partial), sourceLabel: 'Catálogo da loja');
    expect(plan.missingFromSource, hasLength(2));
    await importer.apply(plan, markMissingAsDiscontinued: true);
    final disc = await repo.search(const CatalogQuery(status: CommercialStatus.descontinuado));
    expect(disc, hasLength(2));
  });

  test('produtos cadastrados pelo proprietário são protegidos', () async {
    final id = await repo.createManualProduct(
        name: 'Body Splash Teste', brandName: 'Eudora', confirmedBarcodes: ['7891033926329']);
    const csv = 'nome;marca;ean;descricao\nOutro nome;Eudora;7891033926329;x\n';
    final plan = await importer.plan(CatalogParser.parseCsv(csv), sourceLabel: 'X');
    expect(plan.items.single.action, ImportAction.protegido);
    await importer.apply(plan);
    expect((await repo.byId(id))!.product.name, 'Body Splash Teste');
  });

  test('código de outro produto gera conflito e não é reassociado', () async {
    await repo.createManualProduct(
        name: 'A', brandName: 'Avon', confirmedBarcodes: ['7891033926329']);
    expect(
      () => repo.createManualProduct(
          name: 'B', brandName: 'Avon', confirmedBarcodes: ['7891033926329']),
      throwsA(isA<BarcodeConflictException>()),
    );
    const json = '[{"id_externo":"x:1","nome":"B","marca":"Natura","ean":"7891033926329"}]';
    final plan = await importer.plan(CatalogParser.parseJson(json), sourceLabel: 'X');
    // Casou pelo EAN com o produto manual -> protegido; nada muda.
    expect(plan.items.single.action, ImportAction.protegido);
  });

  test('imagens sem licença são ignoradas; com licença ficam pendentes', () async {
    const json = '''{"produtos":[
      {"id_externo":"a","nome":"Com licença","marca":"Avon","imagem_url":"https://exemplo/a.jpg","imagem_licenca":"Autorizada pelo fornecedor"},
      {"id_externo":"b","nome":"Sem licença","marca":"Avon","imagem_url":"https://exemplo/b.jpg"}
    ]}''';
    final parsed = CatalogParser.parseJson(json);
    expect(parsed.records[1].warnings.single, contains('licença'));
    final result = await importer.apply(await importer.plan(parsed, sourceLabel: 'X'));
    expect(result.imagesQueued, 1);
    final imgs = await db.select(db.productImages).get();
    expect(imgs.single.remoteUrl, 'https://exemplo/a.jpg');
    expect(imgs.single.localPath, isNull);
  });

  test('catálogo embarcado é válido, carrega uma única vez e não tem preços', () async {
    final text = File('assets/catalog/seed_catalog.json').readAsStringSync();
    final decoded = jsonDecode(text) as Map<String, dynamic>;
    final produtos = (decoded['produtos'] as List).cast<Map<String, dynamic>>();
    for (final p in produtos) {
      expect(p.keys.any((k) => k.contains('preco') || k.contains('custo') || k.contains('quantidade')),
          isFalse);
      expect(p['fonte'], isNotEmpty);
      expect(p['fonte_url'], startsWith('https://world.openbeautyfacts.org/product/'));
      if ((p['imagem'] as String? ?? '').isNotEmpty) {
        expect(File(p['imagem'] as String).existsSync(), isTrue, reason: p['imagem'] as String);
        expect(File(p['miniatura'] as String).existsSync(), isTrue);
        expect(p['imagem_licenca'], 'CC BY-SA 3.0');
      }
    }
    final loader = SeedLoader(db);
    final r = await loader.loadIfNeeded(text);
    expect(r, isNotNull);
    expect(r!.update.added, produtos.length);
    expect(await loader.loadIfNeeded(text), isNull);
    final byBrand = await repo.countByBrand();
    expect(byBrand.keys, containsAll(['Avon', 'Natura', 'Eudora', 'O Boticário']));
    expect(await db.select(db.storeInventory).get(), isEmpty,
        reason: 'catálogo começa sem estoque');
  });

  test('catálogo ANVISA embarcado: válido, sem preços/EAN e carrega em tempo aceitável', () async {
    final bytes = File('assets/catalog/anvisa_catalog.json.gz').readAsBytesSync();
    final parsed = await SeedLoader.parseBytes(bytes, gzipped: true);
    expect(parsed.errors, isEmpty);
    expect(parsed.records.length, greaterThan(15000));
    expect(parsed.records.map((r) => r.brand).toSet(), {'Avon', 'Natura', 'Eudora', 'O Boticário'});
    expect(parsed.meta['versao'], isNotEmpty);
    for (final r in parsed.records) {
      expect(r.externalId, startsWith('anvisa:'));
      expect(r.barcodes, isEmpty, reason: 'a base da ANVISA não traz EAN');
      expect(r.source, contains('ANVISA'));
      expect(r.hasAuthorizedImage, isFalse);
    }
    final loader = SeedLoader(db);
    // Primeiro o catálogo com EAN/imagens, depois o da ANVISA (ordem do app).
    await loader.loadIfNeeded(File('assets/catalog/seed_catalog.json').readAsStringSync());
    final sw = Stopwatch()..start();
    final r = await loader.loadParsed(parsed,
        source: SeedLoader.anvisaUpdateSource, fileName: 'anvisa_catalog.json.gz');
    sw.stop();
    expect(r, isNotNull);
    expect(r!.update.added, parsed.records.length - r.update.duplicates);
    expect(sw.elapsed, lessThan(const Duration(seconds: 90)));
    // Segunda execução: nada a fazer.
    expect(await loader.loadParsed(parsed, source: SeedLoader.anvisaUpdateSource), isNull);
    // Reaplicar o mesmo arquivo como atualização não duplica produtos.
    final importer = CatalogImporter(db);
    final plan2 = await importer.plan(parsed, sourceLabel: 'reimport');
    expect(plan2.count(ImportAction.novo), 0);
    final byBrand = await repo.countByBrand();
    for (final b in ['Avon', 'Natura', 'Eudora', 'O Boticário']) {
      expect(byBrand[b], greaterThan(1000), reason: b);
    }
    expect(byBrand.keys.toSet(), {'Avon', 'Natura', 'Eudora', 'O Boticário'},
        reason: 'somente as quatro marcas');
    // Descontinuados ficam ocultos por padrão, mas continuam pesquisáveis.
    final all = await repo.search(const CatalogQuery(text: 'kaiak', limit: 5000));
    final visible =
        await repo.search(const CatalogQuery(text: 'kaiak', hideDiscontinued: true, limit: 5000));
    expect(visible.length, lessThan(all.length));
    expect(visible.every((v) => v.product.status != CommercialStatus.descontinuado), isTrue);
    expect(await db.select(db.storeInventory).get(), isEmpty);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('nova versão do catálogo embarcado remove marcas retiradas, preservando o estoque', () async {
    CatalogRecord rec(String id, String name, String brand) => CatalogRecord(
        rowNumber: 1,
        externalId: id,
        name: name,
        brand: brand,
        source: SeedLoader.anvisaSource);
    final loader = SeedLoader(db);
    await loader.loadParsed(
        CatalogParseResult([
          rec('anvisa:1', 'VULT BASE', 'Vult'),
          rec('anvisa:2', 'VULT BATOM', 'Vult'),
          rec('anvisa:3', 'NATURA EKOS X', 'Natura'),
        ], [], meta: {'versao': 'v1'}),
        source: SeedLoader.anvisaUpdateSource,
        prune: true);
    final batom = (await repo.findByCode('anvisa:2'))!;
    await InventoryService(db).addStock(
        StockEntryInput(productId: batom.product.id, quantity: 2, costCents: 100, saleCents: 200));

    await loader.loadParsed(
        CatalogParseResult([rec('anvisa:3', 'NATURA EKOS X', 'Natura')], [],
            meta: {'versao': 'v2'}),
        source: SeedLoader.anvisaUpdateSource,
        prune: true);
    expect(await repo.findByCode('anvisa:1'), isNull, reason: 'removido');
    expect(await repo.findByCode('anvisa:2'), isNotNull, reason: 'está no estoque');
    expect(await repo.findByCode('anvisa:3'), isNotNull);
    expect((await repo.countByBrand()).keys, containsAll(['Vult', 'Natura']));
  });
}
