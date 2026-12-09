import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../core/dates.dart';
import '../data/database.dart';
import '../services/catalog_import.dart';
import 'image_import_screen.dart';
import 'widgets.dart';

class _CenterData {
  _CenterData(this.updates, this.byBrand, this.images, this.pending, this.products);
  final List<CatalogUpdate> updates;
  final Map<String, int> byBrand;
  final int images;
  final int pending;
  final int products;
}

/// Central de atualização do catálogo (gratuita e local).
class UpdateCenterScreen extends StatelessWidget {
  const UpdateCenterScreen({super.key});

  static const csvTemplate =
      'id_externo;nome;marca;linha;categoria;subcategoria;volume;descricao;ean;referencia;variante;situacao;fonte;fonte_url;atualizado_em;imagem_url;imagem_licenca;imagem_autoria';

  Future<void> _import(BuildContext context) async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['csv', 'json', 'txt']);
    if (file == null || !context.mounted) return;
    final bytes = await file.readAsBytes();
    String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      text = latin1.decode(bytes); // Planilhas antigas do Excel (Windows-1252).
    }
    final parsed = CatalogParser.parse(file.name, text);
    if (!context.mounted) return;
    final label = await _askSource(context, parsed);
    if (label == null || !context.mounted) return;
    final s = AppScope.of(context);
    final plan = await s.importer.plan(parsed,
        sourceLabel: label, fileName: file.name, version: parsed.meta['versao']?.toString() ?? '');
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ImportPreviewScreen(plan: plan)));
  }

  Future<String?> _askSource(BuildContext context, CatalogParseResult parsed) {
    final fromFile = parsed.records.map((r) => r.source).firstWhere((s) => s.isNotEmpty, orElse: () => '');
    final ctrl = TextEditingController(text: fromFile.isEmpty ? 'Catálogo do proprietário' : fromFile);
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Fonte das informações'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${parsed.records.length} registro(s) lido(s); ${parsed.errors.length} com erro.'),
          const SizedBox(height: 10),
          TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Nome da fonte')),
          const SizedBox(height: 6),
          const Text('Usado para identificar produtos desta fonte em atualizações futuras.', style: TextStyle(fontSize: 12)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Pré-visualizar')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Central de atualização')),
      body: DbBuilder<_CenterData>(
        load: (s) async => _CenterData(await s.catalog.updates(), await s.catalog.countByBrand(),
            await s.images.countAvailable(), (await s.images.pending()).length, await s.catalog.countProducts()),
        builder: (context, d) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            SectionCard(
              title: 'Situação do catálogo',
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${d.products} produtos • ${d.images} com imagem disponível offline'),
                const SizedBox(height: 4),
                Text('Última atualização: ${d.updates.isEmpty ? '—' : '${Dates.formatTime(d.updates.first.appliedAt)} (${d.updates.first.source})'}'),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final e in d.byBrand.entries) Chip(label: Text('${e.key}: ${e.value}')),
                ]),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Importar',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                FilledButton.icon(
                  onPressed: () => _import(context),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Importar catálogo (CSV ou JSON)'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ImageImportScreen())),
                  icon: const Icon(Icons.collections_outlined),
                  label: const Text('Importar imagens autorizadas'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: d.pending == 0
                      ? null
                      : () async {
                          final ok = await AppScope.of(context).images.downloadAllPending();
                          if (context.mounted) showSnack(context, '$ok imagem(ns) baixada(s) e salvas offline');
                        },
                  icon: const Icon(Icons.download),
                  label: Text('Baixar imagens autorizadas pendentes (${d.pending})'),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    await FilePicker.saveFile(
                        fileName: 'modelo_catalogo_essence_pro.csv',
                        bytes: utf8.encode('﻿$csvTemplate\r\n'),
                        mimeType: 'text/csv');
                  },
                  icon: const Icon(Icons.description_outlined),
                  label: const Text('Salvar modelo de planilha (CSV)'),
                ),
                const SizedBox(height: 4),
                Text(
                  'Atualizações alteram apenas informações de catálogo. Preços, quantidades, lotes e dados comerciais '
                  'cadastrados por você nunca são sobrescritos. Produtos que você cadastrou ou editou ficam protegidos.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ]),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Histórico de atualizações',
              child: d.updates.isEmpty
                  ? const Text('Nenhuma atualização aplicada.')
                  : Column(children: [
                      for (final u in d.updates)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: const Icon(Icons.update, color: EssenceColors.gold),
                          title: Text('${u.source}${u.version.isEmpty ? '' : ' • ${u.version}'}'),
                          subtitle: Text('${Dates.formatTime(u.appliedAt)} • +${u.added} novos • ${u.updated} atualizados • '
                              '${u.unchanged} sem alteração • ${u.discontinued} descontinuados • ${u.duplicates} duplicados • ${u.skipped} ignorados'
                              '${u.fileName.isEmpty ? '' : '\n${u.fileName}'}'),
                        ),
                    ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pré-visualização das alterações antes de confirmar.
class ImportPreviewScreen extends StatefulWidget {
  const ImportPreviewScreen({super.key, required this.plan});
  final ImportPlan plan;

  @override
  State<ImportPreviewScreen> createState() => _ImportPreviewScreenState();
}

class _ImportPreviewScreenState extends State<ImportPreviewScreen> {
  final Set<int> _approved = {};
  bool _markMissing = false;
  bool _applying = false;
  ImportAction? _show;

  ImportPlan get plan => widget.plan;

  Future<void> _apply() async {
    setState(() => _applying = true);
    try {
      final r = await AppScope.of(context)
          .importer
          .apply(plan, approvedBarcodeRows: _approved, markMissingAsDiscontinued: _markMissing);
      if (!mounted) return;
      showSnack(context,
          'Catálogo atualizado: ${r.update.added} novos, ${r.update.updated} atualizados${r.imagesQueued > 0 ? ', ${r.imagesQueued} imagens para baixar' : ''}.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showSnack(context, 'Falha (nada foi alterado): $e', error: true);
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  String _actionLabel(ImportAction a) => switch (a) {
        ImportAction.novo => 'Novos',
        ImportAction.atualizar => 'Atualizados',
        ImportAction.semAlteracao => 'Sem alteração',
        ImportAction.duplicadoNoArquivo => 'Duplicados',
        ImportAction.protegido => 'Protegidos',
        ImportAction.conflito => 'Conflitos',
      };

  @override
  Widget build(BuildContext context) {
    final items = _show == null ? plan.items : plan.items.where((i) => i.action == _show).toList();
    final pendingCodes = plan.items.where((i) => i.newBarcodesForExisting.isNotEmpty).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Pré-visualização')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: _applying ? null : _apply,
            icon: const Icon(Icons.check),
            label: Text(_applying ? 'Aplicando…' : 'Confirmar atualização'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Text('${plan.fileName} • fonte: ${plan.sourceLabel}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ChoiceChip(label: Text('Todos (${plan.items.length})'), selected: _show == null, onSelected: (_) => setState(() => _show = null)),
            for (final a in ImportAction.values)
              if (plan.count(a) > 0)
                ChoiceChip(
                    label: Text('${_actionLabel(a)} (${plan.count(a)})'),
                    selected: _show == a,
                    onSelected: (_) => setState(() => _show = a)),
          ]),
          if (plan.discontinuedInFile > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('${plan.discontinuedInFile} registro(s) marcados como descontinuados no arquivo.'),
            ),
          if (plan.parseErrors.isNotEmpty) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Linhas com erro (${plan.parseErrors.length}) — serão ignoradas',
              child: Text(plan.parseErrors.take(30).join('\n')),
            ),
          ],
          if (pendingCodes.isNotEmpty) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Novos códigos para produtos existentes',
              child: Column(children: [
                const Text('Marque somente os códigos que você conferiu. Sem confirmação, nada é associado.'),
                for (final i in pendingCodes)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _approved.contains(i.record.rowNumber),
                    onChanged: (v) => setState(() => v == true ? _approved.add(i.record.rowNumber) : _approved.remove(i.record.rowNumber)),
                    title: Text(i.existingName ?? i.record.name),
                    subtitle: Text(i.newBarcodesForExisting.join(', ')),
                  ),
              ]),
            ),
          ],
          if (plan.missingFromSource.isNotEmpty) ...[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Ausentes no arquivo (${plan.missingFromSource.length})',
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Produtos desta fonte que não aparecem no arquivo. Se o arquivo for o catálogo COMPLETO da fonte, eles podem ter sido descontinuados.'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _markMissing,
                  onChanged: (v) => setState(() => _markMissing = v),
                  title: const Text('Marcar como descontinuados'),
                ),
                Text(plan.missingFromSource.take(20).map((p) => '• ${p.name}').join('\n'),
                    style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ],
          const SizedBox(height: 12),
          for (final i in items.take(500))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    StatusBadge(_actionLabel(i.action),
                        color: switch (i.action) {
                          ImportAction.novo => EssenceColors.success,
                          ImportAction.atualizar => EssenceColors.plum,
                          ImportAction.duplicadoNoArquivo || ImportAction.conflito => EssenceColors.danger,
                          ImportAction.protegido => EssenceColors.gold,
                          _ => Colors.black54,
                        }),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Linha ${i.record.rowNumber}', style: Theme.of(context).textTheme.bodySmall)),
                  ]),
                  const SizedBox(height: 4),
                  Text('${i.record.brand} — ${i.record.name}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  for (final c in i.changes)
                    Text('${c.field}: "${c.before}" → "${c.after}"', style: Theme.of(context).textTheme.bodySmall),
                  for (final n in [...i.notes, ...i.record.warnings])
                    Text('⚠ $n', style: const TextStyle(fontSize: 12, color: EssenceColors.warning)),
                  if (i.barcodeConflicts.isNotEmpty)
                    Text('Códigos em conflito (não associados): ${i.barcodeConflicts.join(', ')}',
                        style: const TextStyle(fontSize: 12, color: EssenceColors.danger)),
                ]),
              ),
            ),
          if (items.length > 500) Text('… e mais ${items.length - 500} registros.'),
        ],
      ),
    );
  }
}

