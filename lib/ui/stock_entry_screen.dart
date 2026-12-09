import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../data/database.dart';
import '../services/catalog_repository.dart';
import '../services/inventory_service.dart';
import 'widgets.dart';

/// Formulário de entrada no estoque com cálculo automático de indicadores.
class StockEntryScreen extends StatefulWidget {
  const StockEntryScreen({super.key, required this.productId});
  final int productId;

  @override
  State<StockEntryScreen> createState() => _StockEntryScreenState();
}

class _StockEntryScreenState extends State<StockEntryScreen> {
  final _key = GlobalKey<FormState>();
  final _qty = TextEditingController(text: '1');
  final _cost = TextEditingController();
  final _sale = TextEditingController();
  final _promo = TextEditingController();
  final _min = TextEditingController();
  final _lot = TextEditingController();
  final _supplier = TextEditingController();
  final _location = TextEditingController();
  final _notes = TextEditingController();
  DateTime _acquired = DateTime.now();
  DateTime? _expires;
  ProductView? _view;
  List<Supplier> _suppliers = [];
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_view == null) _load();
  }

  Future<void> _load() async {
    final s = AppScope.of(context);
    final v = await s.catalog.byId(widget.productId);
    final sup = await s.catalog.suppliers();
    if (!mounted || v == null) return;
    final inv = v.inventory;
    setState(() {
      _view = v;
      _suppliers = sup;
      if (inv != null) {
        _cost.text = Money.toInput(inv.costCents);
        _sale.text = Money.toInput(inv.saleCents);
        _promo.text = Money.toInput(inv.promoCents);
        _min.text = '${inv.minQuantity}';
        _location.text = inv.location;
      }
    });
  }

  PriceMetrics get _metrics => PriceMetrics(
        costCents: Money.parse(_cost.text) ?? 0,
        saleCents: Money.parse(_sale.text) ?? 0,
        promoCents: Money.parse(_promo.text),
        quantity: int.tryParse(_qty.text) ?? 0,
      );

  Future<void> _pickDate(bool expiry) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: expiry ? (_expires ?? now.add(const Duration(days: 365))) : _acquired,
      firstDate: DateTime(2015),
      lastDate: DateTime(now.year + 15),
      locale: const Locale('pt', 'BR'),
    );
    if (d != null) setState(() => expiry ? _expires = d : _acquired = d);
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    final input = StockEntryInput(
      productId: widget.productId,
      quantity: int.parse(_qty.text),
      costCents: Money.parse(_cost.text)!,
      saleCents: Money.parse(_sale.text)!,
      promoCents: Money.parse(_promo.text),
      minQuantity: int.tryParse(_min.text),
      acquiredAt: _acquired,
      expiresAt: _expires,
      lot: _lot.text.trim(),
      supplierName: _supplier.text.trim(),
      location: _location.text.trim(),
      notes: _notes.text.trim(),
    );
    final errors = input.validate();
    if (errors.isNotEmpty) {
      showSnack(context, errors.join('\n'), error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await AppScope.of(context).inventory.addStock(input);
      if (mounted) {
        showSnack(context, '${formatQty(input.quantity)} adicionada(s) ao estoque');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    final m = _metrics;
    return Scaffold(
      appBar: AppBar(title: const Text('Adicionar ao estoque')),
      body: v == null
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _key,
              onChanged: () => setState(() {}),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  Row(children: [
                    ProductThumb(image: v.image, size: 56, label: v.product.name),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('${v.product.name}\n${v.brand.name} ${v.product.volume}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ]),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: TextFormField(
                        controller: _qty,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Quantidade adquirida'),
                        validator: (s) => (int.tryParse(s ?? '') ?? 0) > 0 ? null : 'Inválida',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _min,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Quantidade mínima'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: MoneyField(controller: _cost, label: 'Preço de custo', required: true)),
                    const SizedBox(width: 10),
                    Expanded(child: MoneyField(controller: _sale, label: 'Preço de venda', required: true)),
                  ]),
                  const SizedBox(height: 10),
                  MoneyField(controller: _promo, label: 'Preço promocional (opcional)'),
                  const SizedBox(height: 12),
                  Card(
                    color: EssenceColors.goldSoft,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(children: [
                        _calc('Lucro unitário', Money.format(m.unitProfitCents)),
                        _calc('Margem de lucro', PriceMetrics.formatBasisPoints(m.marginBasisPoints)),
                        _calc('Capital investido', Money.format(m.investedCents)),
                        _calc('Valor potencial de venda', Money.format(m.potentialRevenueCents)),
                        _calc('Lucro potencial', Money.format(m.potentialProfitCents)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(false),
                        icon: const Icon(Icons.event),
                        label: Text('Aquisição\n${Dates.format(_acquired)}', textAlign: TextAlign.center),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(true),
                        onLongPress: () => setState(() => _expires = null),
                        icon: const Icon(Icons.event_available),
                        label: Text('Validade\n${_expires == null ? 'não informada' : Dates.format(_expires)}',
                            textAlign: TextAlign.center),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  TextFormField(controller: _lot, decoration: const InputDecoration(labelText: 'Lote')),
                  const SizedBox(height: 10),
                  SuggestField(
                    controller: _supplier,
                    label: 'Fornecedor',
                    suggestions: _suppliers.map((s) => s.name),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(controller: _location, decoration: const InputDecoration(labelText: 'Localização na loja')),
                  const SizedBox(height: 10),
                  TextFormField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Observações')),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.check),
                    label: const Text('Salvar entrada'),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _calc(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}
