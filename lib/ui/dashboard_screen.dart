import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../core/money.dart';
import '../data/database.dart';
import '../services/inventory_service.dart';
import 'inventory_screen.dart';
import 'product_form_screen.dart';
import 'widgets.dart';

class _DashData {
  _DashData(this.totals, this.products, this.lastUpdate, this.byBrand);
  final InventoryTotals totals;
  final int products;
  final CatalogUpdate? lastUpdate;
  final Map<String, int> byBrand;
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onNavigate});
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: DbBuilder<_DashData>(
          load: (s) async => _DashData(await s.inventory.totals(), await s.catalog.countProducts(),
              await s.catalog.lastUpdate(), await s.catalog.countByBrand()),
          builder: (context, d) {
            final t = d.totals;
            void openFilter(InventoryFilter f) => Navigator.push(context,
                MaterialPageRoute(builder: (_) => InventoryScreen(initialFilter: f, standalone: true)));
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [EssenceColors.ink, EssenceColors.plum],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset('assets/brand/logo.png', width: 34, height: 34, cacheWidth: 120),
                      ),
                      const SizedBox(width: 10),
                      const Text('ESSENCE PRO',
                          style: TextStyle(color: EssenceColors.gold, letterSpacing: 4, fontWeight: FontWeight.w600)),
                    ]),
                    const SizedBox(height: 14),
                    const Text('Lucro potencial do estoque', style: TextStyle(color: Colors.white70)),
                    Text(Money.format(t.potentialProfitCents),
                        style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: _HeroMetric('Capital investido', Money.format(t.investedCents))),
                      Expanded(child: _HeroMetric('Valor potencial', Money.format(t.potentialRevenueCents))),
                    ]),
                  ]),
                ),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.5,
                  children: [
                    InkWell(onTap: () => onNavigate(3), child: StatTile(label: 'Itens em estoque', value: '${t.items} • ${t.units} un.', icon: Icons.inventory_2_outlined)),
                    InkWell(onTap: () => openFilter(InventoryFilter.estoqueBaixo), child: StatTile(label: 'Estoque baixo', value: '${t.low}', icon: Icons.trending_down, color: t.low > 0 ? EssenceColors.warning : null)),
                    InkWell(onTap: () => openFilter(InventoryFilter.proximosVencimento), child: StatTile(label: 'Vencendo em 30 dias', value: '${t.expiring}', icon: Icons.event_outlined, color: t.expiring > 0 ? EssenceColors.warning : null)),
                    InkWell(onTap: () => openFilter(InventoryFilter.vencidos), child: StatTile(label: 'Com lotes vencidos', value: '${t.expired}', icon: Icons.event_busy_outlined, color: t.expired > 0 ? EssenceColors.danger : null)),
                  ],
                ),
                const SizedBox(height: 14),
                SectionCard(
                  title: 'Catálogo',
                  trailing: TextButton(onPressed: () => onNavigate(1), child: const Text('Abrir')),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.products == 0
                        ? 'Nenhum produto cadastrado ainda'
                        : '${d.products} produtos cadastrados',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      style: softButtonStyle,
                      onPressed: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => const ProductFormScreen())),
                      icon: const Icon(Icons.add),
                      label: const Text('Cadastrar produto'),
                    ),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final e in d.byBrand.entries) Chip(label: Text('${e.key}: ${e.value}')),
                    ]),
                  ]),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      ]);
}
