import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../services/inventory_service.dart';
import 'product_detail_screen.dart';
import 'widgets.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key, this.initialFilter = InventoryFilter.todos, this.standalone = false});
  final InventoryFilter initialFilter;
  final bool standalone;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  late InventoryFilter _filter = widget.initialFilter;
  String _text = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Estoque'), automaticallyImplyLeading: widget.standalone),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 180), () => setState(() => _text = v));
            },
            decoration: const InputDecoration(hintText: 'Pesquisar no estoque', prefixIcon: Icon(Icons.search)),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final f in InventoryFilter.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: DbBuilder<List<InventoryView>>(
            deps: [_filter, _text],
            load: (s) => s.inventory.list(filter: _filter, text: _text),
            builder: (context, list) {
              if (list.isEmpty) {
                return EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: _filter == InventoryFilter.todos ? 'Estoque vazio' : 'Nada neste filtro',
                  message: _filter == InventoryFilter.todos
                      ? 'Escolha produtos no Catálogo ou escaneie um código para adicionar ao estoque.'
                      : '',
                );
              }
              final invested = list.fold<int>(0, (s, v) => s + v.metrics.investedCents);
              final potential = list.fold<int>(0, (s, v) => s + v.metrics.potentialRevenueCents);
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                itemCount: list.length + 1,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Text(
                        '${list.length} item(ns) • Investido ${Money.format(invested)} • Potencial ${Money.format(potential)}',
                        style: Theme.of(context).textTheme.bodySmall);
                  }
                  final v = list[i - 1];
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: v.product.id))),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(children: [
                          ProductThumb(image: v.product.image, size: 60, label: v.product.product.name),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(v.product.product.name,
                                  maxLines: 2, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text('${v.product.brand.name} • margem ${PriceMetrics.formatBasisPoints(v.metrics.marginBasisPoints)}',
                                  style: Theme.of(context).textTheme.bodySmall),
                              const SizedBox(height: 4),
                              Wrap(spacing: 6, runSpacing: 4, children: [
                                StatusBadge('${v.item.quantity} un.',
                                    color: v.isOut ? EssenceColors.danger : (v.isLow ? EssenceColors.warning : EssenceColors.success)),
                                if (v.metrics.hasPromo) const StatusBadge('Promoção', color: EssenceColors.gold),
                                if (v.expiredUnits > 0) StatusBadge('${v.expiredUnits} vencida(s)', color: EssenceColors.danger),
                                if (v.nextExpiry != null)
                                  StatusBadge('Validade ${Dates.format(v.nextExpiry)}',
                                      color: v.expiringUnits > 0 ? EssenceColors.warning : Colors.black54),
                                if (v.soldUnits > 0) StatusBadge('${v.soldUnits} vendida(s)'),
                              ]),
                            ]),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(Money.format(v.metrics.effectivePriceCents),
                                style: const TextStyle(fontWeight: FontWeight.w800, color: EssenceColors.plum)),
                            Text('lucro ${Money.format(v.metrics.unitProfitCents)}',
                                style: Theme.of(context).textTheme.bodySmall),
                          ]),
                        ]),
                      ),
                    ),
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
