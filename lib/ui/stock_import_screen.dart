import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../core/money.dart';
import '../services/stock_import.dart';
import 'widgets.dart';

/// Importação de planilha de estoque: pré-visualização, validação e confirmação.
class StockImportScreen extends StatefulWidget {
  const StockImportScreen({super.key});

  @override
  State<StockImportScreen> createState() => _StockImportScreenState();
}

class _StockImportScreenState extends State<StockImportScreen> {
  StockImportPreview? _preview;
  String _fileName = '';
  bool _busy = false;

  Future<void> _pick() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['csv', 'txt']);
    if (f == null || !mounted) return;
    final bytes = await f.readAsBytes();
    String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      text = latin1.decode(bytes);
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final preview = await AppScope.of(context).stockImporter.preview(text);
    if (mounted) {
      setState(() {
        _preview = preview;
        _fileName = f.name;
        _busy = false;
      });
    }
  }

  Future<void> _apply() async {
    final p = _preview!;
    final ok = await confirmDialog(context,
        title: 'Confirmar importação',
        message: '${p.valid.length} linha(s) válida(s) serão lançadas como entradas de estoque. '
            '${p.invalid.length} linha(s) com erro serão ignoradas.');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final n = await AppScope.of(context).stockImporter.apply(p);
      if (mounted) {
        showSnack(context, '$n entrada(s) lançada(s)');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Nada foi gravado: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    return Scaffold(
      appBar: AppBar(title: const Text('Importar planilha de estoque')),
      bottomNavigationBar: p == null || p.valid.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                    onPressed: _busy ? null : _apply,
                    child: Text('Confirmar ${p.valid.length} linha(s) válida(s)')),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          SectionCard(
            title: 'Formato',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('CSV (separado por ; ou ,) com cabeçalho. Identifique o produto por ean, referencia ou id_externo. '
                  'Colunas: quantidade (obrigatória), custo, venda, promocional, minimo, lote, validade (dd/mm/aaaa ou mm/aaaa), '
                  'aquisicao, fornecedor, localizacao, observacoes. Valores no formato 12,50.'),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => FilePicker.saveFile(
                    fileName: 'modelo_estoque_essence_pro.csv',
                    bytes: utf8.encode('﻿${StockImporter.template}\r\n'),
                    mimeType: 'text/csv'),
                icon: const Icon(Icons.description_outlined),
                label: const Text('Salvar modelo'),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : _pick,
                icon: const Icon(Icons.upload_file),
                label: const Text('Escolher planilha'),
              ),
            ]),
          ),
          if (p != null) ...[
            const SizedBox(height: 12),
            Text('$_fileName • ${p.valid.length} válida(s) • ${p.invalid.length} com erro'),
            for (final e in p.fileErrors) Text(e, style: const TextStyle(color: EssenceColors.danger)),
            const SizedBox(height: 8),
            for (final r in p.rows)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(r.isValid ? Icons.check_circle : Icons.error,
                      color: r.isValid ? EssenceColors.success : EssenceColors.danger),
                  title: Text(r.product?.product.name ?? 'Linha ${r.rowNumber}'),
                  subtitle: Text([
                    'Linha ${r.rowNumber}',
                    if (r.input != null)
                      '${r.input!.quantity} un. • custo ${Money.format(r.input!.costCents)} • venda ${Money.format(r.input!.saleCents)}'
                          '${r.input!.lot.isEmpty ? '' : ' • lote ${r.input!.lot}'}',
                    ...r.errors,
                    ...r.warnings.map((w) => '⚠ $w'),
                  ].join('\n')),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
