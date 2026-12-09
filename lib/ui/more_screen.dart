import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../core/dates.dart';
import 'package:drift/drift.dart' show Value;

import '../data/database.dart';
import '../services/backup_service.dart';
import 'catalog_screen.dart';
import 'stock_import_screen.dart';
import 'update_center_screen.dart';
import 'widgets.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String title, String subtitle, Widget page) => Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Icon(icon, color: EssenceColors.plum),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Mais')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          tile(Icons.system_update_alt, 'Central de atualização', 'Importar catálogos CSV/JSON e imagens autorizadas', const UpdateCenterScreen()),
          tile(Icons.table_view, 'Importar planilha de estoque', 'Pré-visualização, validação e confirmação', const StockImportScreen()),
          tile(Icons.checklist, 'Cadastro em massa', 'Selecione vários produtos (toque longo no catálogo)', const CatalogScreen()),
          tile(Icons.local_shipping_outlined, 'Fornecedores', 'Cadastro de fornecedores', const SuppliersScreen()),
          tile(Icons.backup_outlined, 'Backup e restauração', 'Banco de dados e imagens em um arquivo .zip', const BackupScreen()),
          tile(Icons.info_outline, 'Fontes, licenças e limitações', 'Origem dos dados do catálogo', const SourcesScreen()),
        ],
      ),
    );
  }
}

class SuppliersScreen extends StatelessWidget {
  const SuppliersScreen({super.key});

  Future<void> _edit(BuildContext context, [Supplier? s]) async {
    final name = TextEditingController(text: s?.name ?? '');
    final contact = TextEditingController(text: s?.contact ?? '');
    final notes = TextEditingController(text: s?.notes ?? '');
    final db = AppScope.of(context).db;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s == null ? 'Novo fornecedor' : 'Editar fornecedor'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Nome')),
          const SizedBox(height: 8),
          TextField(controller: contact, decoration: const InputDecoration(labelText: 'Contato')),
          const SizedBox(height: 8),
          TextField(controller: notes, decoration: const InputDecoration(labelText: 'Observações')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      if (s == null) {
        await db.into(db.suppliers).insert(SuppliersCompanion.insert(
            name: name.text.trim(), contact: Value(contact.text.trim()), notes: Value(notes.text.trim())));
      } else {
        await (db.update(db.suppliers)..where((x) => x.id.equals(s.id))).write(SuppliersCompanion(
            name: Value(name.text.trim()), contact: Value(contact.text.trim()), notes: Value(notes.text.trim())));
      }
    } catch (e) {
      if (context.mounted) showSnack(context, 'Não foi possível salvar (nome duplicado?)', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fornecedores')),
      floatingActionButton: FloatingActionButton(
          backgroundColor: EssenceColors.plum,
          foregroundColor: Colors.white,
          onPressed: () => _edit(context),
          child: const Icon(Icons.add)),
      body: DbBuilder<List<Supplier>>(
        load: (s) => s.catalog.suppliers(),
        builder: (context, list) => list.isEmpty
            ? const EmptyState(icon: Icons.local_shipping_outlined, title: 'Nenhum fornecedor',
                message: 'Fornecedores também são criados automaticamente nas entradas de estoque.')
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final s in list)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(s.name),
                        subtitle: Text([s.contact, s.notes].where((x) => x.isNotEmpty).join(' • ')),
                        onTap: () => _edit(context, s),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _busy = false;

  Future<void> _create() async {
    final s = AppScope.of(context);
    setState(() => _busy = true);
    try {
      final file = await s.backup.create(s.db);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(title: Text('Backup criado: ${p.basename(file.path)}')),
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: const Text('Salvar em…'),
              onTap: () async {
                await FilePicker.saveFile(
                    fileName: p.basename(file.path), bytes: await file.readAsBytes(), mimeType: 'application/zip');
                if (c.mounted) Navigator.pop(c);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('Compartilhar (Drive, e-mail, WhatsApp…)'),
              onTap: () async {
                await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'Backup ESSENCE PRO'));
                if (c.mounted) Navigator.pop(c);
              },
            ),
          ]),
        ),
      );
    } catch (e) {
      if (mounted) showSnack(context, 'Falha no backup: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final scope = AppScope.scope(context);
    final s = scope.services;
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['zip']);
    if (picked == null || !mounted) return;
    await s.paths.ensure();
    final local = File(p.join(s.paths.tempDir.path, 'restaurar.zip'));
    await local.writeAsBytes(await picked.readAsBytes(), flush: true);
    BackupManifest manifest;
    try {
      manifest = await s.backup.inspect(local);
    } on BackupException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
      return;
    }
    if (!mounted) return;
    final ok = await confirmDialog(context,
        title: 'Restaurar backup?',
        message: 'Backup de ${Dates.formatTime(manifest.createdAt)}\n'
            '${manifest.counts.entries.map((e) => '${e.key}: ${e.value}').join('\n')}\n\n'
            'Os dados atuais serão substituídos. Uma cópia de segurança dos dados atuais será guardada no aparelho.',
        confirm: 'Restaurar');
    if (!ok || !mounted) return;
    final nav = Navigator.of(context);
    try {
      await scope.reopen(() => s.backup.restore(local, currentSchemaVersion: AppDatabase.currentSchemaVersion));
      nav.popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) showSnack(context, 'Falha na restauração: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backup e restauração')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionCard(
            title: 'Backup',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Gera um arquivo .zip com o banco de dados completo (catálogo, estoque, lotes, movimentações, '
                  'histórico de preços, fornecedores) e as imagens salvas no aparelho.'),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: _busy ? null : _create, icon: const Icon(Icons.backup), label: const Text('Criar backup')),
            ]),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Restauração',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('O arquivo é validado antes de qualquer alteração. Os dados atuais ficam guardados em uma cópia de segurança.'),
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: _busy ? null : _restore, icon: const Icon(Icons.restore), label: const Text('Restaurar de arquivo')),
            ]),
          ),
        ],
      ),
    );
  }
}

class SourcesScreen extends StatelessWidget {
  const SourcesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('Fontes e licenças')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionCard(
            title: 'Catálogo embarcado',
            child: Text(
              '1) ANVISA — Dados Abertos (dados.anvisa.gov.br): todos os cosméticos regularizados pelas empresas '
              'do Grupo Boticário, Natura e Avon — 21.116 produtos das marcas O Boticário, Eudora, Natura, Avon, '
              'quem disse, berenice?, Vult, O.U.i, Truss, Aesop, The Body Shop, Korres e outras distribuídas. '
              'Dados abertos do Governo Federal.\n\n'
              '2) Open Beauty Facts (world.openbeautyfacts.org): 115 produtos com código de barras e foto.\n'
              '• Dados: Open Database License (ODbL) 1.0.\n'
              '• Imagens: CC BY-SA 3.0, crédito: colaboradores do Open Beauty Facts.\n\n'
              'As imagens são fotos enviadas por colaboradores, não fotografias oficiais das marcas. '
              'Nenhum preço, código ou imagem foi inventado.',
              style: style,
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Limitações',
            child: Text(
              '• A base da ANVISA não traz código de barras, volume, preço nem imagem. Ao escanear um código '
              'desconhecido, localize o produto e associe o código (sempre com a sua confirmação).\n'
              '• "Ativo" significa regularização vigente na ANVISA, não garantia de que a marca ainda vende o item. '
              'Itens com regularização vencida/cancelada ficam como descontinuados e ocultos por padrão.\n'
              '• Marca e categoria são deduzidas do nome oficial. Quando não há segurança, o item fica em '
              '"marca a confirmar" ou "Não classificado" — edite para corrigir.\n'
              '• Não é possível comprovar 100% de cobertura: itens que não são cosméticos para a ANVISA ou '
              'regularizados por outras empresas podem faltar. Complete importando planilhas CSV/JSON.\n'
              '• Os sites oficiais das marcas não oferecem API gratuita e recusam acesso automatizado.\n'
              '• Confira sempre o código de barras na embalagem antes de associá-lo.',
              style: style,
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Privacidade',
            child: Text('Todo o processamento é local. Não há anúncios, mensalidades nem APIs pagas. '
                'A internet só é usada quando você pede para baixar imagens autorizadas.', style: style),
          ),
        ],
      ),
    );
  }
}
