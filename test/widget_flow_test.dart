import 'dart:io';

import 'package:drift/native.dart';
import 'package:essence_pro/app/app_scope.dart';
import 'package:essence_pro/app/theme.dart';
import 'package:essence_pro/data/database.dart';
import 'package:essence_pro/services/app_paths.dart';
import 'package:essence_pro/services/inventory_service.dart';
import 'package:essence_pro/services/catalog_repository.dart';
import 'package:essence_pro/ui/home_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'backup_image_test.dart' show FakeEncoder;

void main() {
  late AppDatabase db;
  late AppServices services;
  late Directory tmp;

  setUpAll(() async {
    Intl.defaultLocale = 'pt_BR';
    await initializeDateFormatting('pt_BR');
  });

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('essence_widget');
    db = AppDatabase(NativeDatabase.memory());
    services = AppServices(db, AppPaths(tmp), FakeEncoder());
  });

  tearDown(() async {
    await db.close();
    tmp.deleteSync(recursive: true);
  });

  Widget app() => MaterialApp(
        theme: buildTheme(),
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => AppScope(services: services, reopen: (f) => f(), child: child!),
        home: const HomeShell(),
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('app começa sem produtos e com estoque vazio', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await settle(tester);
    expect(find.text('ESSENCE PRO'), findsOneWidget);
    expect(find.text('Nenhum produto cadastrado ainda'), findsOneWidget);
    expect(find.text('Cadastrar produto'), findsOneWidget);
    expect(find.text('0 • 0 un.'), findsOneWidget);
  });

  testWidgets('pesquisa no catálogo, abre produto e adiciona ao estoque', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => CatalogRepository(db)
        .createManualProduct(name: 'KAIAK Urbe', brandName: 'Natura', volume: '100 ml'));

    await tester.pumpWidget(app());
    await settle(tester);
    await tester.tap(find.text('Catálogo').last);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'kaiak urbe');
    await settle(tester);
    expect(find.text('KAIAK Urbe'), findsOneWidget);
    await tester.tap(find.text('KAIAK Urbe'));
    await settle(tester);
    expect(find.text('Adicionar ao estoque'), findsOneWidget);
    expect(find.text('Informações do produto'), findsOneWidget);

    await tester.tap(find.text('Adicionar ao estoque'));
    await settle(tester);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '4'); // quantidade
    await tester.enterText(fields.at(1), '1'); // mínimo
    await tester.enterText(fields.at(2), '45,00'); // custo
    await tester.enterText(fields.at(3), '89,90'); // venda
    await settle(tester);
    expect(find.text('Lucro unitário'), findsOneWidget);
    expect(find.textContaining('49,9'), findsOneWidget); // margem 49,9%
    await tester.ensureVisible(find.text('Salvar entrada'));
    await tester.tap(find.text('Salvar entrada'));
    await settle(tester);

    final items = await tester.runAsync(() => InventoryService(db).list());
    expect(items!.single.item.quantity, 4);
    expect(items.single.item.costCents, 4500);
    expect(items.single.item.saleCents, 8990);
    expect(items.single.metrics.potentialProfitCents, 4 * (8990 - 4500));
  });

  testWidgets('cadastro manual com especificações, preço e quantidade', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app());
    await settle(tester);
    await tester.tap(find.text('Catálogo').last);
    await settle(tester);
    await tester.tap(find.text('Novo produto'));
    await settle(tester);

    Finder field(String label) => find.widgetWithText(TextFormField, label);
    await tester.enterText(field('Nome do produto *'), 'Malbec Desodorante Colônia');
    await tester.enterText(find.widgetWithText(TextField, 'Marca *'), 'O Boticário');
    await tester.enterText(field('Volume ou peso'), '100 ml');
    for (final (label, value) in [
      ('Quantidade em estoque', '6'),
      ('Estoque mínimo', '2'),
      ('Preço de custo', '80,00'),
      ('Preço de venda', '159,90'),
      ('Validade', '12/2028'),
      ('Lote', 'L123'),
    ]) {
      await tester.ensureVisible(field(label));
      await tester.enterText(field(label), value);
    }
    await settle(tester);
    await tester.ensureVisible(find.text('Cadastrar'));
    await tester.tap(find.text('Cadastrar'));
    await settle(tester);

    final products = await tester.runAsync(() => db.select(db.catalogProducts).get());
    expect(products!.single.name, 'Malbec Desodorante Colônia');
    expect(products.single.volume, '100 ml');
    expect(products.single.origin, ProductOrigin.manual);
    final items = await tester.runAsync(() => InventoryService(db).list());
    expect(items!.single.item.quantity, 6);
    expect(items.single.item.minQuantity, 2);
    expect(items.single.item.costCents, 8000);
    expect(items.single.item.saleCents, 15990);
    final batches = await tester.runAsync(() => InventoryService(db).batches(items.single.item.id));
    expect(batches!.single.lot, 'L123');
    expect(batches.single.expiresAt, DateTime(2028, 12, 31));
  });
}
