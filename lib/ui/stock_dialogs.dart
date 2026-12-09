import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../core/money.dart';
import '../data/database.dart';
import '../services/catalog_repository.dart';
import '../services/inventory_service.dart';
import 'widgets.dart';

/// Registro de venda.
Future<void> showSaleSheet(BuildContext context, ProductView v) async {
  final inv = v.inventory!;
  final metrics = PriceMetrics(costCents: inv.costCents, saleCents: inv.saleCents, promoCents: inv.promoCents);
  final qty = TextEditingController(text: '1');
  final price = TextEditingController(text: Money.toInput(metrics.effectivePriceCents));
  final key = GlobalKey<FormState>();
  final services = AppScope.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
      child: Form(
        key: key,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Registrar venda', style: Theme.of(c).textTheme.titleLarge),
          Text('${v.product.name} • ${inv.quantity} em estoque'),
          const SizedBox(height: 14),
          TextFormField(
            controller: qty,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Quantidade'),
            validator: (s) {
              final n = int.tryParse(s ?? '');
              if (n == null || n <= 0) return 'Quantidade inválida';
              if (n > inv.quantity) return 'Máximo ${inv.quantity}';
              return null;
            },
          ),
          const SizedBox(height: 10),
          MoneyField(controller: price, label: 'Preço unitário', required: true),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              if (!key.currentState!.validate()) return;
              try {
                await services.inventory.registerSale(inv.id, int.parse(qty.text),
                    unitPriceCents: Money.parse(price.text));
                if (c.mounted) Navigator.pop(c);
                if (context.mounted) showSnack(context, 'Venda registrada');
              } catch (e) {
                if (c.mounted) showSnack(c, '$e', error: true);
              }
            },
            child: const Text('Confirmar venda'),
          ),
        ]),
      ),
    ),
  );
}

/// Baixa por perda, avaria ou vencimento.
Future<void> showLossSheet(BuildContext context, InventoryItem inv) async {
  final qty = TextEditingController(text: '1');
  final note = TextEditingController();
  final services = AppScope.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Baixa de estoque', style: Theme.of(c).textTheme.titleLarge),
        const SizedBox(height: 14),
        TextField(controller: qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantidade')),
        const SizedBox(height: 10),
        TextField(controller: note, decoration: const InputDecoration(labelText: 'Motivo', hintText: 'avaria, vencimento, uso interno…')),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () async {
            final n = int.tryParse(qty.text) ?? 0;
            try {
              await services.inventory.registerLoss(inv.id, n, note: note.text.trim());
              if (c.mounted) Navigator.pop(c);
            } catch (e) {
              if (c.mounted) showSnack(c, '$e', error: true);
            }
          },
          child: const Text('Confirmar baixa'),
        ),
      ]),
    ),
  );
}

/// Edição de preços e dados comerciais (com histórico).
Future<void> showCommercialSheet(BuildContext context, InventoryItem inv) async {
  final cost = TextEditingController(text: Money.toInput(inv.costCents));
  final sale = TextEditingController(text: Money.toInput(inv.saleCents));
  final promo = TextEditingController(text: Money.toInput(inv.promoCents));
  final min = TextEditingController(text: '${inv.minQuantity}');
  final location = TextEditingController(text: inv.location);
  final notes = TextEditingController(text: inv.notes);
  final key = GlobalKey<FormState>();
  final services = AppScope.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (c) => Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
      child: Form(
        key: key,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Preços e dados comerciais', style: Theme.of(c).textTheme.titleLarge),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: MoneyField(controller: cost, label: 'Custo', required: true)),
              const SizedBox(width: 10),
              Expanded(child: MoneyField(controller: sale, label: 'Venda', required: true)),
            ]),
            const SizedBox(height: 10),
            MoneyField(controller: promo, label: 'Promocional (opcional)'),
            const SizedBox(height: 10),
            TextFormField(controller: min, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantidade mínima')),
            const SizedBox(height: 10),
            TextFormField(controller: location, decoration: const InputDecoration(labelText: 'Localização na loja')),
            const SizedBox(height: 10),
            TextFormField(controller: notes, decoration: const InputDecoration(labelText: 'Observações')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                if (!key.currentState!.validate()) return;
                try {
                  await services.inventory.updateCommercial(inv.id,
                      costCents: Money.parse(cost.text)!,
                      saleCents: Money.parse(sale.text)!,
                      promoCents: Money.parse(promo.text),
                      minQuantity: int.tryParse(min.text) ?? 0,
                      location: location.text.trim(),
                      notes: notes.text.trim());
                  if (c.mounted) Navigator.pop(c);
                } on StockValidationException catch (e) {
                  if (c.mounted) showSnack(c, '$e', error: true);
                }
              },
              child: const Text('Salvar'),
            ),
          ]),
        ),
      ),
    ),
  );
}
