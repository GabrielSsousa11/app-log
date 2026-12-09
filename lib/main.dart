import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app_scope.dart';
import 'app/flutter_image_encoder.dart';
import 'app/theme.dart';
import 'data/connection.dart';
import 'services/app_paths.dart';
import 'services/seed_loader.dart';
import 'ui/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'pt_BR';
  await initializeDateFormatting('pt_BR');
  runApp(const EssenceProApp());
}

class EssenceProApp extends StatefulWidget {
  const EssenceProApp({super.key});

  @override
  State<EssenceProApp> createState() => _EssenceProAppState();
}

class _EssenceProAppState extends State<EssenceProApp> {
  AppServices? _services;
  String? _error;
  String _status = 'Preparando banco de dados…';

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final paths = AppPaths(await getApplicationDocumentsDirectory());
      final db = await openAppDatabase(paths);
      final loader = SeedLoader(db);
      for (var i = 0; i < embeddedSeeds.length; i++) {
        final seed = embeddedSeeds[i];
        setState(() => _status =
            'Carregando catálogo (${i + 1}/${embeddedSeeds.length})…\n'
            'Na primeira abertura isso pode levar alguns segundos.');
        final data = await rootBundle.load(seed.asset);
        final parsed = await SeedLoader.parseBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            gzipped: seed.gzipped);
        await loader.loadParsed(parsed,
            source: seed.updateSource, fileName: seed.fileName, prune: seed.prune);
      }
      setState(() => _services = AppServices(db, paths, FlutterImageEncoder()));
    } catch (e) {
      setState(() => _error = '$e');
    }
  }

  Future<void> _reopen(Future<void> Function() whileClosed) async {
    final old = _services!;
    setState(() => _services = null);
    await old.db.close();
    try {
      await whileClosed();
    } finally {
      final db = await openAppDatabase(old.paths);
      setState(() => _services = AppServices(db, old.paths, FlutterImageEncoder()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _services;
    return MaterialApp(
      title: 'ESSENCE PRO',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // O escopo fica acima do Navigator para que todas as rotas o enxerguem.
      builder: (context, child) =>
          s == null ? child! : AppScope(services: s, reopen: _reopen, child: child!),
      home: s == null
          ? _Splash(status: _error ?? _status, isError: _error != null)
          : const HomeShell(),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({required this.status, this.isError = false});
  final String status;
  final bool isError;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: EssenceColors.ink,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('ESSENCE',
                style: TextStyle(color: EssenceColors.gold, fontSize: 34, letterSpacing: 10, fontWeight: FontWeight.w300)),
            const Text('PRO', style: TextStyle(color: Colors.white70, letterSpacing: 8)),
            const SizedBox(height: 28),
            if (!isError) const CircularProgressIndicator(color: EssenceColors.gold),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(status, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
            ),
          ]),
        ),
      );
}
