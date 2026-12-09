import 'dart:io';

import 'package:drift/native.dart';
import 'package:essence_pro/data/database.dart';
import 'package:essence_pro/services/catalog_repository.dart';
import 'package:essence_pro/services/inventory_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dados persistem ao reabrir o banco; esquema e índices criados', () async {
    final dir = await Directory.systemTemp.createTemp('essence_db');
    final file = File('${dir.path}/db.sqlite');
    var db = AppDatabase(NativeDatabase(file));
    final id = await CatalogRepository(db).createManualProduct(name: 'Lily', brandName: 'O Boticário');
    await InventoryService(db)
        .addStock(StockEntryInput(productId: id, quantity: 2, costCents: 100, saleCents: 300));
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    expect((await InventoryService(db).itemForProduct(id))!.quantity, 2);
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), AppDatabase.currentSchemaVersion);
    final indexes = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%'")
        .get();
    expect(indexes.length, greaterThanOrEqualTo(15));
    final tables = (await db.customSelect("SELECT name FROM sqlite_master WHERE type = 'table'").get())
        .map((r) => r.read<String>('name'))
        .toSet();
    expect(tables, containsAll([
      'brands', 'product_lines', 'categories', 'catalog_products', 'product_images',
      'product_barcodes', 'store_inventory', 'inventory_batches', 'inventory_movements',
      'price_history', 'catalog_updates', 'suppliers',
    ]));
    await db.close();
    await dir.delete(recursive: true);
  });

  test('chaves estrangeiras ativas: movimentação sem estoque é recusada', () async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.customSelect('SELECT 1').get();
    expect(
      () => db.into(db.inventoryMovements).insert(InventoryMovementsCompanion.insert(
          inventoryId: 999, type: MovementType.entrada, quantity: 1)),
      throwsA(isA<SqliteException>()),
    );
    await db.close();
  });
}
