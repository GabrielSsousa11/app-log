import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../core/money.dart';
import '../data/database.dart';
import '../services/catalog_repository.dart';
import 'bulk_entry_screen.dart';
import 'product_detail_screen.dart';
import 'product_form_screen.dart';
import 'widgets.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, this.pickMode = false});

  /// Quando true, a tela devolve o produto escolhido (associação de código).
  final bool pickMode;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _text = '';
  int? _brandId;
  int? _categoryId;
  CommercialStatus? _status;
  bool _notInStock = false;
  bool _showDiscontinued = false;
  final Set<int> _selected = {};

  bool get _selecting => _selected.isNotEmpty;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onText(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () => setState(() => _text = v));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_selecting
            ? '${_selected.length} selecionado(s)'
            : (widget.pickMode ? 'Escolha o produto' : 'Catálogo')),
        leading: _selecting
            ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_selected.clear))
            : null,
        actions: [
          if (_selecting)
            TextButton.icon(
              onPressed: () async {
                final ids = _selected.toList();
                await Navigator.push(
                    context, MaterialPageRoute(builder: (_) => BulkEntryScreen(productIds: ids)));
                if (mounted) setState(_selected.clear);
              },
              icon: const Icon(Icons.table_rows_outlined),
              label: const Text('Cadastro em massa'),
            ),
        ],
      ),
      floatingActionButton: widget.pickMode || _selecting
          ? null
          : FloatingActionButton.extended(
              backgroundColor: EssenceColors.plum,
              foregroundColor: Colors.white,
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const ProductFormScreen())),
              icon: const Icon(Icons.add),
              label: const Text('Novo produto'),
            ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: _onText,
            decoration: InputDecoration(
              hintText: 'Nome, marca, linha, categoria, EAN ou referência',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _search.clear();
                        setState(() => _text = '');
                      }),
            ),
          ),
        ),
        _Filters(
          brandId: _brandId,
          categoryId: _categoryId,
          status: _status,
          notInStock: _notInStock,
          showDiscontinued: _showDiscontinued,
          onShowDiscontinued: (v) => setState(() => _showDiscontinued = v),
          onBrand: (v) => setState(() => _brandId = v),
          onCategory: (v) => setState(() => _categoryId = v),
          onStatus: (v) => setState(() => _status = v),
          onNotInStock: (v) => setState(() => _notInStock = v),
        ),
        Expanded(
          child: DbBuilder<List<ProductView>>(
            deps: [_text, _brandId, _categoryId, _status, _notInStock, _showDiscontinued],
            load: (s) => s.catalog.search(CatalogQuery(
                text: _text,
                brandId: _brandId,
                categoryId: _categoryId,
                status: _status,
                onlyNotInInventory: _notInStock,
                hideDiscontinued: !_showDiscontinued,
                limit: 2000)),
            builder: (context, list) {
              if (list.isEmpty) {
                return EmptyState(
                  icon: Icons.search_off,
                  title: _text.isEmpty ? 'Nenhum produto cadastrado' : 'Nenhum produto encontrado',
                  message: _text.isEmpty
                      ? 'Cadastre seus produtos com nome, especificações, preço e quantidade em estoque.'
                      : 'Ajuste a pesquisa ou cadastre o produto.',
                  action: widget.pickMode
                      ? null
                      : OutlinedButton.icon(
                          onPressed: () => Navigator.push(context,
                              MaterialPageRoute(builder: (_) => ProductFormScreen(initialName: _text))),
                          icon: const Icon(Icons.add),
                          label: const Text('Cadastrar produto')),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                itemCount: list.length + 1,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Text('${list.length} produto(s)', style: Theme.of(context).textTheme.bodySmall);
                  }
                  final v = list[i - 1];
                  final selected = _selected.contains(v.id);
                  return ProductTile(
                    view: v,
                    selected: selected,
                    onTap: () {
                      if (widget.pickMode) {
                        Navigator.pop(context, v);
                      } else if (_selecting) {
                        setState(() => selected ? _selected.remove(v.id) : _selected.add(v.id));
                      } else {
                        Navigator.push(context,
                            MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: v.id)));
                      }
                    },
                    onLongPress: widget.pickMode
                        ? null
                        : () => setState(() => selected ? _selected.remove(v.id) : _selected.add(v.id)),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.brandId,
    required this.categoryId,
    required this.status,
    required this.notInStock,
    required this.showDiscontinued,
    required this.onShowDiscontinued,
    required this.onBrand,
    required this.onCategory,
    required this.onStatus,
    required this.onNotInStock,
  });
  final int? brandId;
  final int? categoryId;
  final CommercialStatus? status;
  final bool notInStock;
  final bool showDiscontinued;
  final ValueChanged<bool> onShowDiscontinued;
  final ValueChanged<int?> onBrand;
  final ValueChanged<int?> onCategory;
  final ValueChanged<CommercialStatus?> onStatus;
  final ValueChanged<bool> onNotInStock;

  @override
  Widget build(BuildContext context) {
    return DbBuilder<(List<Brand>, List<Category>)>(
      load: (s) async => (await s.catalog.brands(), await s.catalog.topCategories()),
      builder: (context, data) {
        final (brands, cats) = data;
        return SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _MenuChip<int?>(
                  label: brandId == null
                      ? 'Marca'
                      : brands.firstWhere((b) => b.id == brandId, orElse: () => brands.first).name,
                  active: brandId != null,
                  items: {null: 'Todas as marcas', for (final b in brands) b.id: b.name},
                  onSelected: onBrand,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _MenuChip<int?>(
                  label: categoryId == null
                      ? 'Categoria'
                      : cats.firstWhere((c) => c.id == categoryId, orElse: () => cats.first).name,
                  active: categoryId != null,
                  items: {null: 'Todas as categorias', for (final c in cats) c.id: c.name},
                  onSelected: onCategory,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _MenuChip<CommercialStatus?>(
                  label: status == null ? 'Situação' : statusLabel(status!),
                  active: status != null,
                  items: {null: 'Todas', for (final s in CommercialStatus.values) s: statusLabel(s)},
                  onSelected: onStatus,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: const Text('Fora do estoque'),
                  selected: notInStock,
                  onSelected: onNotInStock,
                ),
              ),
              FilterChip(
                label: const Text('Mostrar descontinuados'),
                selected: showDiscontinued,
                onSelected: onShowDiscontinued,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MenuChip<T> extends StatelessWidget {
  const _MenuChip({required this.label, required this.active, required this.items, required this.onSelected});
  final String label;
  final bool active;
  final Map<T, String> items;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final e in items.entries) PopupMenuItem<T>(value: e.key, child: Text(e.value)),
      ],
      child: Chip(
        label: Text(label),
        avatar: const Icon(Icons.arrow_drop_down, size: 18),
        backgroundColor: active ? EssenceColors.goldSoft : null,
      ),
    );
  }
}

class ProductTile extends StatelessWidget {
  const ProductTile({super.key, required this.view, this.onTap, this.onLongPress, this.selected = false, this.trailing});
  final ProductView view;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = view.product;
    final inv = view.inventory;
    final subtitle = [
      view.brand.name,
      if (view.line != null) view.line!.name,
      if (p.volume.isNotEmpty) p.volume,
    ].join(' • ');
    return Card(
      color: selected ? EssenceColors.goldSoft : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            Stack(children: [
              ProductThumb(image: view.image, size: 64, label: p.name),
              if (selected)
                const Positioned(
                    right: 2,
                    top: 2,
                    child: CircleAvatar(
                        radius: 10,
                        backgroundColor: EssenceColors.plum,
                        child: Icon(Icons.check, size: 14, color: Colors.white))),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  if (view.category != null) StatusBadge(view.category!.name, color: EssenceColors.gold),
                  if (p.status == CommercialStatus.descontinuado)
                    StatusBadge('Descontinuado', color: EssenceColors.danger),
                  if (inv != null)
                    StatusBadge('${inv.quantity} em estoque',
                        color: inv.quantity > 0 ? EssenceColors.success : EssenceColors.danger),
                ]),
              ]),
            ),
            trailing ??
                (inv == null
                    ? const SizedBox.shrink()
                    : Text(Money.format(inv.promoCents ?? inv.saleCents),
                        style: const TextStyle(fontWeight: FontWeight.w700, color: EssenceColors.plum))),
          ]),
        ),
      ),
    );
  }
}
