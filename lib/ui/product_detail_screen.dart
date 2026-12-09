import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../core/dates.dart';
import '../core/gtin.dart';
import '../core/money.dart';
import '../data/database.dart';
import '../services/catalog_repository.dart';
import 'product_form_screen.dart';
import 'stock_dialogs.dart';
import 'stock_entry_screen.dart';
import 'widgets.dart';

class _Detail {
  _Detail(this.view, this.batches, this.movements, this.prices, this.suppliers);
  final ProductView view;
  final List<InventoryBatch> batches;
  final List<InventoryMovement> movements;
  final List<PriceHistoryEntry> prices;
  final Map<int, String> suppliers;
}

class ProductDetailScreen extends StatelessWidget {
  const ProductDetailScreen({super.key, required this.productId});
  final int productId;

  Future<_Detail?> _load(AppServices s) async {
    final v = await s.catalog.byId(productId);
    if (v == null) return null;
    final inv = v.inventory;
    final sup = {for (final x in await s.catalog.suppliers()) x.id: x.name};
    if (inv == null) return _Detail(v, const [], const [], const [], sup);
    return _Detail(v, await s.inventory.batches(inv.id), await s.inventory.movements(inv.id),
        await s.inventory.priceHistory(inv.id), sup);
  }

  @override
  Widget build(BuildContext context) {
    return DbBuilder<_Detail?>(
      deps: [productId],
      load: _load,
      builder: (context, d) {
        if (d == null) {
          return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.error_outline, title: 'Produto não encontrado'));
        }
        final v = d.view;
        final p = v.product;
        return Scaffold(
          appBar: AppBar(
            title: Text(v.brand.name),
            actions: [
              IconButton(
                tooltip: 'Editar informações',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => ProductFormScreen(existing: v))),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              Center(
                child: Stack(children: [
                  ProductThumb(image: v.image, size: 240, full: true, label: p.name),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: FloatingActionButton.small(
                      heroTag: 'img',
                      backgroundColor: Colors.white,
                      onPressed: () => _changeImage(context, p.id),
                      child: const Icon(Icons.photo_camera_outlined, color: EssenceColors.plum),
                    ),
                  ),
                ]),
              ),
              if (v.image != null && v.image!.license.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Imagem: ${v.image!.attribution.isEmpty ? '' : '${v.image!.attribution} • '}${v.image!.license}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (v.image != null && v.image!.localPath == null)
                Center(
                  child: TextButton.icon(
                    onPressed: () async {
                      final ok = await AppScope.of(context).images.download(v.image!);
                      if (context.mounted) {
                        showSnack(context, ok ? 'Imagem baixada e salva offline' : 'Não foi possível baixar (sem internet?)', error: !ok);
                      }
                    },
                    icon: const Icon(Icons.download),
                    label: const Text('Baixar imagem autorizada'),
                  ),
                ),
              const SizedBox(height: 12),
              Text(p.name, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: EssenceColors.ink)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                StatusBadge(statusLabel(p.status), color: statusColor(p.status)),
                if (p.origin == ProductOrigin.manual) const StatusBadge('Cadastro do proprietário', color: EssenceColors.gold),
              ]),
              const SizedBox(height: 14),
              _InventoryCard(detail: d),
              const SizedBox(height: 14),
              SectionCard(
                title: 'Informações do produto',
                child: Column(children: [
                  InfoRow('Marca', v.brand.name),
                  InfoRow('Linha', v.line?.name ?? ''),
                  InfoRow('Categoria', v.category?.name ?? ''),
                  InfoRow('Subcategoria', v.subcategory?.name ?? ''),
                  InfoRow('Volume/peso', p.volume),
                  InfoRow('Variante', p.variant),
                  InfoRow('Referência', p.referenceCode, copyable: true),
                  InfoRow('Descrição', p.description),
                  InfoRow('Identificador', p.uid, copyable: true),
                  InfoRow('Fonte', p.source),
                  InfoRow('URL da fonte', p.sourceUrl, copyable: true),
                  InfoRow('Atualizado na fonte', Dates.format(p.sourceUpdatedAt)),
                ]),
              ),
              const SizedBox(height: 14),
              SectionCard(
                title: 'Códigos de barras',
                trailing: IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: 'Associar código',
                  onPressed: () => _addBarcode(context, v),
                ),
                child: v.barcodes.isEmpty
                    ? const Text('Nenhum código associado.')
                    : Column(children: [
                        for (final b in v.barcodes)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: const Icon(Icons.qr_code_2),
                            title: SelectableText(b.code),
                            subtitle: Text('${b.format} • ${b.source}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.link_off),
                              tooltip: 'Desassociar',
                              onPressed: () async {
                                final ok = await confirmDialog(context,
                                    title: 'Desassociar código?',
                                    message: 'O código ${b.code} deixará de identificar este produto.',
                                    confirm: 'Desassociar');
                                if (ok && context.mounted) {
                                  await AppScope.of(context).catalog.removeBarcode(p.id, b.code);
                                }
                              },
                            ),
                          ),
                      ]),
              ),
            ],
          ),
        );
      },
    );
  }

  static Future<void> _changeImage(BuildContext context, int productId) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera), title: const Text('Fotografar produto'), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library), title: const Text('Escolher da galeria'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null || !context.mounted) return;
    final services = AppScope.of(context);
    final file = await ImagePicker().pickImage(source: source, maxWidth: 2000, maxHeight: 2000);
    if (file == null) return;
    try {
      await services.images.saveForProduct(productId, await file.readAsBytes(),
          origin: source == ImageSource.camera ? ImageOrigin.camera : ImageOrigin.galeria,
          license: 'Foto do proprietário',
          attribution: 'Proprietário da loja');
      if (context.mounted) showSnack(context, 'Imagem atualizada (WebP, disponível offline)');
    } catch (e) {
      if (context.mounted) showSnack(context, 'Falha ao salvar imagem: $e', error: true);
    }
  }

  static Future<void> _addBarcode(BuildContext context, ProductView v) async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Associar código de barras'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Código (EAN/GTIN)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Continuar')),
        ],
      ),
    );
    if (code == null || code.isEmpty || !context.mounted) return;
    await confirmAndAssociate(context, v, code);
  }
}

/// Confirma explicitamente a associação de um código a um produto.
Future<bool> confirmAndAssociate(BuildContext context, ProductView v, String code) async {
  final valid = Gtin.isValid(code);
  final ok = await confirmDialog(
    context,
    title: 'Confirmar associação',
    message: 'Associar o código $code ao produto:\n\n${v.product.name}\n${v.brand.name} ${v.product.volume}\n\n'
        '${valid ? 'Código GTIN válido.' : 'Atenção: o dígito verificador não é de um EAN/GTIN válido; será salvo como código interno.'}\n\n'
        'Confira o código na embalagem antes de confirmar.',
    confirm: 'Associar',
  );
  if (!ok || !context.mounted) return false;
  try {
    await AppScope.of(context).catalog.addConfirmedBarcode(v.id, code);
    if (context.mounted) showSnack(context, 'Código associado');
    return true;
  } on BarcodeConflictException catch (e) {
    if (context.mounted) showSnack(context, e.toString(), error: true);
    return false;
  }
}

class _InventoryCard extends StatelessWidget {
  const _InventoryCard({required this.detail});
  final _Detail detail;

  @override
  Widget build(BuildContext context) {
    final v = detail.view;
    final inv = v.inventory;
    if (inv == null) {
      return SectionCard(
        title: 'Estoque da loja',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Este produto ainda não está no seu estoque. Preços e quantidades são definidos somente por você.'),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StockEntryScreen(productId: v.id))),
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('Adicionar ao estoque'),
          ),
        ]),
      );
    }
    final invested = detail.batches.fold<int>(0, (s, b) => s + b.remaining * b.unitCostCents);
    final m = PriceMetrics(
        costCents: inv.costCents, saleCents: inv.saleCents, promoCents: inv.promoCents,
        quantity: inv.quantity, investedCents: invested);
    final today = Dates.today();
    return Column(children: [
      SectionCard(
        title: 'Estoque da loja',
        trailing: IconButton(
          icon: const Icon(Icons.tune),
          tooltip: 'Editar preços e dados',
          onPressed: () => showCommercialSheet(context, inv),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: _Metric('Quantidade', '${inv.quantity}', color: inv.quantity <= inv.minQuantity && inv.minQuantity > 0 ? EssenceColors.warning : null)),
            Expanded(child: _Metric('Venda', m.hasPromo ? '${Money.format(inv.promoCents!)} (promo)' : Money.format(inv.saleCents))),
            Expanded(child: _Metric('Custo', Money.format(inv.costCents))),
          ]),
          const Divider(height: 24),
          Row(children: [
            Expanded(child: _Metric('Lucro unitário', Money.format(m.unitProfitCents))),
            Expanded(child: _Metric('Margem', PriceMetrics.formatBasisPoints(m.marginBasisPoints))),
            Expanded(child: _Metric('Markup', PriceMetrics.formatBasisPoints(m.markupBasisPoints))),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _Metric('Capital investido', Money.format(m.investedCents))),
            Expanded(child: _Metric('Valor potencial', Money.format(m.potentialRevenueCents))),
            Expanded(child: _Metric('Lucro potencial', Money.format(m.potentialProfitCents))),
          ]),
          if (inv.location.isNotEmpty || inv.minQuantity > 0) ...[
            const SizedBox(height: 10),
            Text('Mínimo: ${inv.minQuantity}${inv.location.isEmpty ? '' : '  •  Local: ${inv.location}'}',
                style: Theme.of(context).textTheme.bodySmall),
          ],
          if (inv.notes.isNotEmpty) Text('Obs.: ${inv.notes}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StockEntryScreen(productId: v.id))),
                icon: const Icon(Icons.add),
                label: const Text('Entrada', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                style: softButtonStyle,
                onPressed: inv.quantity > 0 ? () => showSaleSheet(context, v) : null,
                icon: const Icon(Icons.point_of_sale),
                label: const Text('Venda', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: inv.quantity > 0 ? () => showLossSheet(context, inv) : null,
            icon: const Icon(Icons.remove_circle_outline),
            label: const Text('Dar baixa (perda, avaria, vencido)', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      SectionCard(
        title: 'Lotes',
        child: detail.batches.isEmpty
            ? const Text('Sem lotes.')
            : Column(children: [
                for (final b in detail.batches)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(
                      b.expiresAt != null && Dates.today(b.expiresAt).isBefore(today) && b.remaining > 0
                          ? Icons.warning_amber
                          : Icons.layers_outlined,
                      color: b.expiresAt != null && Dates.today(b.expiresAt).isBefore(today) && b.remaining > 0
                          ? EssenceColors.danger
                          : EssenceColors.gold,
                    ),
                    title: Text('${b.lot.isEmpty ? 'Sem lote' : 'Lote ${b.lot}'} • ${b.remaining}/${b.initialQuantity} un.'),
                    subtitle: Text('Aquisição ${Dates.format(b.acquiredAt)} • Validade ${Dates.format(b.expiresAt)}'
                        '${b.supplierId == null ? '' : ' • ${detail.suppliers[b.supplierId] ?? ''}'}'
                        ' • Custo ${Money.format(b.unitCostCents)}'),
                  ),
              ]),
      ),
      const SizedBox(height: 14),
      SectionCard(
        title: 'Movimentações',
        child: detail.movements.isEmpty
            ? const Text('Sem movimentações.')
            : Column(children: [
                for (final mv in detail.movements.take(30))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(mv.quantity > 0 ? Icons.south_west : Icons.north_east,
                        color: mv.quantity > 0 ? EssenceColors.success : EssenceColors.plum),
                    title: Text('${_movementLabel(mv.type)}: ${mv.quantity > 0 ? '+' : ''}${mv.quantity}'),
                    subtitle: Text('${Dates.formatTime(mv.createdAt)}'
                        '${mv.type == MovementType.venda ? ' • ${Money.format(mv.unitPriceCents)}/un.' : ''}'
                        '${mv.note.isEmpty ? '' : ' • ${mv.note}'}'),
                  ),
              ]),
      ),
      const SizedBox(height: 14),
      SectionCard(
        title: 'Histórico de preços',
        child: Column(children: [
          for (final h in detail.prices)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.history, color: EssenceColors.gold),
              title: Text('Custo ${Money.format(h.costCents)} • Venda ${Money.format(h.saleCents)}'
                  '${h.promoCents == null ? '' : ' • Promo ${Money.format(h.promoCents!)}'}'),
              subtitle: Text('${Dates.formatTime(h.changedAt)} • ${h.reason}'),
            ),
        ]),
      ),
    ]);
  }
}

String _movementLabel(MovementType t) => switch (t) {
      MovementType.entrada => 'Entrada',
      MovementType.venda => 'Venda',
      MovementType.ajuste => 'Ajuste',
      MovementType.perda => 'Baixa/perda',
      MovementType.devolucao => 'Devolução',
    };

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, {this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            maxLines: 2,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.black54, height: 1.2)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: TextStyle(fontWeight: FontWeight.w700, color: color ?? EssenceColors.ink)),
        ),
      ]));
}
