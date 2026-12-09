
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as s3;

import '../services/app_paths.dart';
import 'database.dart';

/// Abre o banco. Antes de uma migração de esquema, uma cópia de segurança do
/// arquivo existente é salva em `backups/` para garantir a preservação dos
/// dados.
Future<AppDatabase> openAppDatabase(AppPaths paths) async {
  await paths.ensure();
  final file = paths.databaseFile;
  if (await file.exists()) {
    try {
      final raw = s3.sqlite3.open(file.path, mode: s3.OpenMode.readOnly);
      final version = raw.userVersion;
      raw.close();
      if (version > 0 && version < AppDatabase.currentSchemaVersion) {
        await file.copy(p.join(paths.backupsDir.path, 'antes_migracao_v${version}_${DateTime.now().millisecondsSinceEpoch}.sqlite'));
      }
    } catch (_) {
      // Se não for possível ler a versão, segue sem cópia; a migração do
      // Drift é transacional.
    }
  }
  return AppDatabase(driftDatabase(
    name: 'essence_pro',
    native: DriftNativeOptions(databasePath: () async => file.path),
  ));
}

