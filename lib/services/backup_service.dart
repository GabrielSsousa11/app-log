import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import '../data/database.dart';
import 'app_paths.dart';

class BackupManifest {
  BackupManifest({
    required this.app,
    required this.schemaVersion,
    required this.createdAt,
    required this.counts,
  });

  final String app;
  final int schemaVersion;
  final DateTime createdAt;
  final Map<String, int> counts;

  Map<String, dynamic> toJson() => {
        'app': app,
        'schemaVersion': schemaVersion,
        'createdAt': createdAt.toIso8601String(),
        'counts': counts,
      };

  static BackupManifest fromJson(Map<String, dynamic> j) => BackupManifest(
        app: j['app'] as String? ?? '',
        schemaVersion: j['schemaVersion'] as int? ?? 0,
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime(1970),
        counts: (j['counts'] as Map?)?.map((k, v) => MapEntry(k as String, v as int)) ?? {},
      );
}

class BackupException implements Exception {
  BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Backup completo (banco + imagens próprias) em um arquivo .zip.
class BackupService {
  BackupService(this.paths);

  final AppPaths paths;
  static const appId = 'essence_pro';
  static const dbEntry = 'essence_pro.sqlite';
  static const manifestEntry = 'manifest.json';

  Future<Map<String, int>> _counts(AppDatabase db) async {
    Future<int> count(String table) async =>
        (await db.customSelect('SELECT COUNT(*) AS c FROM $table').getSingle()).read<int>('c');
    return {
      'produtos': await count('catalog_products'),
      'estoque': await count('store_inventory'),
      'lotes': await count('inventory_batches'),
      'movimentacoes': await count('inventory_movements'),
      'historico_precos': await count('price_history'),
      'imagens': await count('product_images'),
    };
  }

  /// Gera o backup. O banco é copiado com `VACUUM INTO`, que produz uma
  /// cópia consistente mesmo com o aplicativo aberto.
  Future<File> create(AppDatabase db, {DateTime? now}) async {
    await paths.ensure();
    final stamp = (now ?? DateTime.now()).toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    final snapshot = File(p.join(paths.tempDir.path, 'snapshot_$stamp.sqlite'));
    if (await snapshot.exists()) await snapshot.delete();
    await db.customStatement("VACUUM INTO '${snapshot.path.replaceAll("'", "''")}'");
    final manifest = BackupManifest(
      app: appId,
      schemaVersion: db.schemaVersion,
      createdAt: now ?? DateTime.now(),
      counts: await _counts(db),
    );
    final archive = Archive();
    archive.addFile(ArchiveFile.bytes(manifestEntry, utf8.encode(jsonEncode(manifest.toJson()))));
    archive.addFile(ArchiveFile.bytes(dbEntry, await snapshot.readAsBytes()));
    if (await paths.imagesDir.exists()) {
      await for (final f in paths.imagesDir.list(recursive: true)) {
        if (f is File) {
          final rel = p.relative(f.path, from: paths.root.path).replaceAll('\\', '/');
          archive.addFile(ArchiveFile.bytes(rel, await f.readAsBytes()));
        }
      }
    }
    final out = File(p.join(paths.backupsDir.path, 'essence_pro_backup_$stamp.zip'));
    await out.writeAsBytes(ZipEncoder().encode(archive), flush: true);
    await snapshot.delete();
    return out;
  }

  /// Lê e valida o manifesto de um backup sem alterar nada.
  Future<BackupManifest> inspect(File zip) async {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(await zip.readAsBytes());
    } catch (_) {
      throw BackupException('Arquivo não é um backup válido (.zip).');
    }
    final m = archive.findFile(manifestEntry);
    final d = archive.findFile(dbEntry);
    if (m == null || d == null) throw BackupException('Backup incompleto: manifesto ou banco ausente.');
    final manifest = BackupManifest.fromJson(
        jsonDecode(utf8.decode(m.content as List<int>)) as Map<String, dynamic>);
    if (manifest.app != appId) throw BackupException('Backup de outro aplicativo.');
    final header = (d.content as List<int>).take(16).toList();
    if (utf8.decode(header, allowMalformed: true) != 'SQLite format 3\u0000') {
      throw BackupException('Banco de dados do backup está corrompido.');
    }
    return manifest;
  }

  /// Restaura o backup. O banco deve estar FECHADO. Os dados atuais são
  /// preservados em `backups/antes_restauracao_*.sqlite` antes da troca.
  Future<BackupManifest> restore(File zip, {required int currentSchemaVersion}) async {
    final manifest = await inspect(zip);
    if (manifest.schemaVersion > currentSchemaVersion) {
      throw BackupException(
          'Backup criado por uma versão mais nova do aplicativo (esquema ${manifest.schemaVersion}). Atualize o app.');
    }
    final archive = ZipDecoder().decodeBytes(await zip.readAsBytes());
    await paths.ensure();
    if (await paths.databaseFile.exists()) {
      final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
      await paths.databaseFile
          .copy(p.join(paths.backupsDir.path, 'antes_restauracao_$stamp.sqlite'));
    }
    for (final suffix in ['-wal', '-shm', '-journal']) {
      final f = File('${paths.databaseFile.path}$suffix');
      if (await f.exists()) await f.delete();
    }
    if (await paths.imagesDir.exists()) await paths.imagesDir.delete(recursive: true);
    for (final entry in archive) {
      if (!entry.isFile || entry.name == manifestEntry) continue;
      final normalized = p.normalize(entry.name);
      if (normalized.startsWith('..') || p.isAbsolute(normalized)) continue;
      final target = entry.name == dbEntry
          ? paths.databaseFile
          : File(p.join(paths.root.path, normalized));
      if (entry.name != dbEntry && !normalized.startsWith('images')) continue;
      await target.parent.create(recursive: true);
      await target.writeAsBytes(entry.content as List<int>, flush: true);
    }
    await paths.ensure();
    return manifest;
  }
}
