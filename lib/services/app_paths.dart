import 'dart:io';

import 'package:path/path.dart' as p;

/// Diretórios de dados do aplicativo.
class AppPaths {
  AppPaths(this.root);

  final Directory root;

  File get databaseFile => File(p.join(root.path, 'essence_pro.sqlite'));
  Directory get imagesDir => Directory(p.join(root.path, 'images'));
  Directory get thumbsDir => Directory(p.join(root.path, 'images', 'thumbs'));
  Directory get backupsDir => Directory(p.join(root.path, 'backups'));
  Directory get tempDir => Directory(p.join(root.path, 'tmp'));

  Future<void> ensure() async {
    for (final d in [imagesDir, thumbsDir, backupsDir, tempDir]) {
      if (!await d.exists()) await d.create(recursive: true);
    }
  }
}
