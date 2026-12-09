import 'dart:convert';
import 'dart:io';

import 'package:essence_pro/data/database.dart';
import 'package:essence_pro/services/catalog_import.dart';
import 'package:essence_pro/services/catalog_repository.dart';
import 'package:essence_pro/services/inventory_service.dart';
import 'package:essence_pro/services/catalog_cleanup.dart';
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

  test('remoção única do catálogo pré-cadastrado preserva estoque e cadastros manuais', () async {
    final parsed = CatalogParser.parseJson('''{"produtos":[
      {"id_externo":"obf:7891033000001","nome":"Produto OBF","marca":"Natura"},
      {"id_externo":"anvisa:1","nome":"PRODUTO ANVISA","marca":"Vult"},
      {"id_externo":"anvisa:2","nome":"PRODUTO EM ESTOQUE","marca":"Avon"}
    ]}''');
    final importer = CatalogImporter(db);
    await importer.apply(await importer.plan(parsed, sourceLabel: 'Catálogo embarcado'));
    final emEstoque = (await repo.findByCode('anvisa:2'))!;
    await InventoryService(db).addStock(StockEntryInput(
        productId: emEstoque.product.id, quantity: 1, costCents: 100, saleCents: 200));
    final manual = await repo.createManualProduct(name: 'Meu produto', brandName: 'Natura');

    expect(await CatalogCleanup(db).runOnce(), 2);
    expect(await repo.findByCode('anvisa:1'), isNull);
    expect(await repo.findByCode('obf:7891033000001'), isNull);
    expect(await repo.findByCode('anvisa:2'), isNotNull, reason: 'está no estoque');
    expect(await repo.byId(manual), isNotNull);
    expect((await repo.countByBrand()).keys.toSet(), {'Avon', 'Natura'},
        reason: 'marca sem produtos removida');
    // Executa uma única vez: importações futuras do proprietário não são apagadas.
    await importer.apply(await importer.plan(parsed, sourceLabel: 'Planilha'));
    expect(await CatalogCleanup(db).runOnce(), isNull);
    expect(await repo.findByCode('anvisa:1'), isNotNull);
  });
}
