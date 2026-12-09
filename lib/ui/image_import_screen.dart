import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../app/app_scope.dart';
import '../data/database.dart';
import '../services/catalog_repository.dart';
import 'widgets.dart';

class _Match {
  _Match(this.file, this.product);
  final PlatformFile file;
  final ProductView? product;
}

/// Importação de imagens autorizadas: o nome de cada arquivo deve ser o EAN,
/// a referência ou o identificador do produto (ex.: 7891033491391.jpg).
class ImageImportScreen extends StatefulWidget {
  const ImageImportScreen({super.key});

  @override
  State<ImageImportScreen> createState() => _ImageImportScreenState();
}

class _ImageImportScreenState extends State<ImageImportScreen> {
  List<_Match> _matches = [];
  final _license = TextEditingController();
  final _author = TextEditingController();
  bool _authorized = false;
  bool _busy = false;
  int _done = 0;

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty || !mounted) return;
    final s = AppScope.of(context);
    final result = <_Match>[];
    for (final f in files) {
      final stem = p.basenameWithoutExtension(f.name).trim();
      result.add(_Match(f, await s.catalog.findByCode(stem)));
    }
    setState(() => _matches = result);
  }

  Future<void> _apply() async {
    final s = AppScope.of(context);
    setState(() {
      _busy = true;
      _done = 0;
    });
    var ok = 0;
    for (final m in _matches.where((m) => m.product != null)) {
      try {
        await s.images.saveForProduct(m.product!.id, await m.file.readAsBytes(),
            origin: ImageOrigin.importada, license: _license.text.trim(), attribution: _author.text.trim());
        ok++;
      } catch (_) {}
      if (mounted) setState(() => _done++);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    showSnack(context, '$ok imagem(ns) importada(s) em WebP');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final matched = _matches.where((m) => m.product != null).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Importar imagens')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          const Text('Nomeie cada arquivo com o EAN, a referência ou o identificador do produto '
              '(ex.: 7891033491391.jpg). As imagens são convertidas para WebP com miniatura e ficam disponíveis offline.'),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: _busy ? null : _pick, icon: const Icon(Icons.folder_open), label: const Text('Escolher imagens')),
          if (_matches.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('$matched de ${_matches.length} arquivo(s) correspondem a produtos.'),
            for (final m in _matches)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(m.product == null ? Icons.close : Icons.check,
                    color: m.product == null ? Colors.red : Colors.green),
                title: Text(m.file.name),
                subtitle: Text(m.product == null ? 'Nenhum produto com este código' : '${m.product!.brand.name} — ${m.product!.product.name}'),
              ),
            const SizedBox(height: 12),
            TextField(controller: _license, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Licença/autorização (ex.: autorizada pelo fornecedor, CC BY-SA)')),
            const SizedBox(height: 10),
            TextField(controller: _author, decoration: const InputDecoration(labelText: 'Autoria/crédito')),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _authorized,
              onChanged: (v) => setState(() => _authorized = v ?? false),
              title: const Text('Declaro que tenho autorização para usar estas imagens'),
            ),
            FilledButton(
              onPressed: _busy || !_authorized || matched == 0 || _license.text.trim().isEmpty ? null : _apply,
              child: Text(_busy ? 'Processando $_done/$matched…' : 'Importar $matched imagem(ns)'),
            ),
          ],
        ],
      ),
    );
  }
}
