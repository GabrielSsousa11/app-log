import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';

import '../services/image_service.dart';

/// Compressão WebP nativa do Android.
class FlutterImageEncoder implements ImageEncoder {
  @override
  Future<Uint8List> toWebp(Uint8List input, {required int maxSide, required int quality}) {
    return FlutterImageCompress.compressWithList(
      input,
      minWidth: maxSide,
      minHeight: maxSide,
      quality: quality,
      format: CompressFormat.webp,
    );
  }
}
