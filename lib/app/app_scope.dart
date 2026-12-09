import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../services/app_paths.dart';
import '../services/backup_service.dart';
import '../services/catalog_import.dart';
import '../services/catalog_repository.dart';
import '../services/image_service.dart';
import '../services/inventory_service.dart';
import '../services/stock_import.dart';

/// Conjunto de serviços do aplicativo, recriado após uma restauração.
class AppServices {
  AppServices(this.db, this.paths, ImageEncoder encoder)
      : catalog = CatalogRepository(db),
        inventory = InventoryService(db),
        importer = CatalogImporter(db),
        stockImporter = StockImporter(db),
        images = ImageService(db, paths, encoder),
        backup = BackupService(paths);

  final AppDatabase db;
  final AppPaths paths;
  final CatalogRepository catalog;
  final InventoryService inventory;
  final CatalogImporter importer;
  final StockImporter stockImporter;
  final ImageService images;
  final BackupService backup;
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required this.reopen, required super.child});

  final AppServices services;

  /// Fecha e reabre o banco (usado após restaurar backup).
  final Future<void> Function(Future<void> Function() whileClosed) reopen;

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;

  static AppScope scope(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) => oldWidget.services != services;
}

/// Executa [load] e repete automaticamente quando o banco muda.
class DbBuilder<T> extends StatefulWidget {
  const DbBuilder({super.key, required this.load, required this.builder, this.deps = const []});

  final Future<T> Function(AppServices s) load;
  final Widget Function(BuildContext context, T data) builder;
  final List<Object?> deps;

  @override
  State<DbBuilder<T>> createState() => _DbBuilderState<T>();
}

class _DbBuilderState<T> extends State<DbBuilder<T>> {
  T? _data;
  bool _loaded = false;
  Object? _error;
  StreamSubscription<void>? _sub;
  AppServices? _services;
  Timer? _debounce;
  int _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.of(context);
    if (!identical(s, _services)) {
      _services = s;
      _sub?.cancel();
      _sub = s.db.tableUpdates().listen((_) {
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 120), _reload);
      });
      _reload();
    }
  }

  @override
  void didUpdateWidget(covariant DbBuilder<T> old) {
    super.didUpdateWidget(old);
    if (!_listEquals(old.deps, widget.deps)) _reload();
  }

  bool _listEquals(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _reload() async {
    final gen = ++_generation;
    try {
      final d = await widget.load(_services!);
      if (mounted && gen == _generation) {
        setState(() {
          _data = d;
          _loaded = true;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && gen == _generation) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text('Erro ao carregar: $_error', textAlign: TextAlign.center),
      ));
    }
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    return widget.builder(context, _data as T);
  }
}
