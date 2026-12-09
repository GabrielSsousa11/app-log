import 'dart:io';

import 'package:drift/native.dart';
import 'package:essence_pro/app/app_scope.dart';
import 'package:essence_pro/app/theme.dart';
import 'package:essence_pro/data/database.dart';
import 'package:essence_pro/services/app_paths.dart';
import 'package:essence_pro/services/inventory_service.dart';
import 'package:essence_pro/services/seed_loader.dart';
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
    await SeedLoader(db).loadIfNeeded(File('assets/catalog/seed_catalog.json').readAsStringSync());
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

  testWidgets('dashboard mostra catálogo pré-cadastrado e estoque vazio', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await settle(tester);
    expect(find.text('ESSENCE PRO'), findsOneWidget);
    expect(find.textContaining('produtos pré-cadastrados'), findsOneWidget);
    expect(find.textContaining('Natura:'), findsOneWidget);
    expect(find.text('0 • 0 un.'), findsOneWidget);
  });

  testWidgets('pesquisa no catálogo, abre produto e adiciona ao estoque', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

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
}
