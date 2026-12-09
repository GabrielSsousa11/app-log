import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:essence_pro/data/database.dart';
import 'package:essence_pro/services/app_paths.dart';
import 'package:essence_pro/services/backup_service.dart';
import 'package:essence_pro/services/catalog_import.dart';
import 'package:essence_pro/services/catalog_repository.dart';
import 'package:essence_pro/services/image_service.dart';
import 'package:essence_pro/services/inventory_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Codificador de teste: devolve bytes marcados com o tamanho pedido.
class FakeEncoder implements ImageEncoder {
  @override
  Future<Uint8List> toWebp(Uint8List input, {required int maxSide, required int quality}) async =>
      Uint8List.fromList([...'RIFF'.codeUnits, maxSide ~/ 10, ...input.take(4)]);
}

void main() {
  late Directory tmp;
  late AppPaths paths;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('essence_test');
    paths = AppPaths(tmp);
    await paths.ensure();
  });
  tearDown(() async => tmp.delete(recursive: true));

  test('backup e restauração preservam estoque, histórico e imagens', () async {
    var db = AppDatabase(NativeDatabase(paths.databaseFile));
    final repo = CatalogRepository(db);
    final id = await repo.createManualProduct(name: 'Floratta', brandName: 'O Boticário');
    final images = ImageService(db, paths, FakeEncoder());
    await images.saveForProduct(id, Uint8List.fromList([1, 2, 3, 4, 5]), origin: ImageOrigin.camera);
    final inv = InventoryService(db);
    final item = await inv.addStock(
        StockEntryInput(productId: id, quantity: 4, costCents: 3000, saleCents: 6000, lot: 'Z'));
    await inv.registerSale(item.id, 1);

    final backup = BackupService(paths);
    final zip = await backup.create(db);
    final manifest = await backup.inspect(zip);
    expect(manifest.counts['estoque'], 1);
    expect(manifest.counts['movimentacoes'], 2);

    // Altera os dados depois do backup.
    await inv.registerSale(item.id, 3);
    await db.close();
    await paths.imagesDir.delete(recursive: true);

    await backup.restore(zip, currentSchemaVersion: AppDatabase.currentSchemaVersion);
    db = AppDatabase(NativeDatabase(paths.databaseFile));
    final restored = (await InventoryService(db).itemForProduct(id))!;
    expect(restored.quantity, 3);
    expect(await InventoryService(db).priceHistory(restored.id), hasLength(1));
    final img = (await CatalogRepository(db).byId(id))!.image!;
    expect(File(img.localPath!).existsSync(), isTrue);
    expect(File(img.thumbPath!).existsSync(), isTrue);
    expect(paths.backupsDir.listSync().whereType<File>().any((f) => f.path.contains('antes_restauracao')),
        isTrue, reason: 'dados anteriores preservados');
    await db.close();
  });

  test('backup inválido é recusado sem alterar dados', () async {
    final bad = File('${tmp.path}/x.zip')..writeAsStringSync('não é zip');
    expect(() => BackupService(paths).inspect(bad), throwsA(isA<BackupException>()));
  });

  test('download sob demanda de imagens autorizadas', () async {
    final db = AppDatabase(NativeDatabase.memory());
    const json = '[{"id_externo":"a","nome":"P","marca":"Avon","imagem_url":"https://img/a.jpg","imagem_licenca":"CC BY-SA 3.0"}]';
    final importer = CatalogImporter(db);
    await importer.apply(await importer.plan(CatalogParser.parseJson(json), sourceLabel: 'X'));
    final client = MockClient((req) async => http.Response.bytes([9, 9, 9, 9], 200));
    final service = ImageService(db, paths, FakeEncoder(), client: client);
    expect(await service.pending(), hasLength(1));
    expect(await service.downloadAllPending(), 1);
    expect(await service.pending(), isEmpty);
    final img = (await db.select(db.productImages).get()).single;
    expect(File(img.localPath!).existsSync(), isTrue);
    expect(await service.countAvailable(), 1);
    await db.close();
  });
}
