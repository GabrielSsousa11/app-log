import 'dart:io';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../data/database.dart';
import 'app_paths.dart';
import 'catalog_repository.dart';

/// Codificador de imagens. A implementação Android usa WebP nativo
/// (flutter_image_compress); os testes usam uma implementação simples.
abstract class ImageEncoder {
  /// Redimensiona mantendo a proporção (lado maior <= [maxSide]) e
  /// codifica em WebP.
  Future<Uint8List> toWebp(Uint8List input, {required int maxSide, required int quality});
}

class ImageService {
  ImageService(this.db, this.paths, this.encoder, {http.Client? client})
      : repo = CatalogRepository(db),
        _client = client; // ignore: prefer_initializing_formals

  final AppDatabase db;
  final AppPaths paths;
  final ImageEncoder encoder;
  final CatalogRepository repo;
  final http.Client? _client;

  static const fullSide = 900;
  static const thumbSide = 220;

  /// Salva uma imagem (câmera, galeria ou importação) como imagem principal.
  Future<void> saveForProduct(
    int productId,
    Uint8List bytes, {
    required ImageOrigin origin,
    String license = '',
    String attribution = '',
  }) async {
    await paths.ensure();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final full = File(p.join(paths.imagesDir.path, 'p${productId}_$stamp.webp'));
    final thumb = File(p.join(paths.thumbsDir.path, 'p${productId}_$stamp.webp'));
    await full.writeAsBytes(await encoder.toWebp(bytes, maxSide: fullSide, quality: 80), flush: true);
    await thumb.writeAsBytes(await encoder.toWebp(bytes, maxSide: thumbSide, quality: 70), flush: true);
    await repo.setPrimaryImage(
      productId,
      localPath: full.path,
      thumbPath: thumb.path,
      origin: origin,
      license: license,
      attribution: attribution,
    );
  }

  /// Imagens autorizadas registradas por URL e ainda não baixadas.
  Future<List<ProductImage>> pending() => (db.select(db.productImages)
        ..where((i) =>
            i.localPath.isNull() & i.remoteUrl.equals('').not() & i.license.equals('').not()))
      .get();

  /// Baixa uma imagem pendente (carregamento sob demanda) e grava WebP +
  /// miniatura em cache persistente.
  Future<bool> download(ProductImage img) async {
    if (img.remoteUrl.isEmpty || img.license.isEmpty) return false;
    final client = _client ?? http.Client();
    try {
      final resp = await client.get(Uri.parse(img.remoteUrl)).timeout(const Duration(seconds: 30));
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) return false;
      await paths.ensure();
      final full = File(p.join(paths.imagesDir.path, 'r${img.id}.webp'));
      final thumb = File(p.join(paths.thumbsDir.path, 'r${img.id}.webp'));
      await full.writeAsBytes(
          await encoder.toWebp(resp.bodyBytes, maxSide: fullSide, quality: 80), flush: true);
      await thumb.writeAsBytes(
          await encoder.toWebp(resp.bodyBytes, maxSide: thumbSide, quality: 70), flush: true);
      await (db.update(db.productImages)..where((i) => i.id.equals(img.id))).write(
          ProductImagesCompanion(localPath: Value(full.path), thumbPath: Value(thumb.path)));
      return true;
    } catch (_) {
      return false;
    } finally {
      if (_client == null) client.close();
    }
  }

  Future<int> downloadAllPending({void Function(int done, int total)? onProgress}) async {
    final list = await pending();
    var ok = 0;
    for (var i = 0; i < list.length; i++) {
      if (await download(list[i])) ok++;
      onProgress?.call(i + 1, list.length);
    }
    return ok;
  }

  Future<int> countAvailable() async {
    final c = db.productImages.id.count();
    final q = db.selectOnly(db.productImages)
      ..addColumns([c])
      ..where(db.productImages.localPath.isNotNull() & db.productImages.isPrimary.equals(true));
    return (await q.getSingle()).read(c) ?? 0;
  }
}
