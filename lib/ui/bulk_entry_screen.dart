import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../core/money.dart';
import '../services/catalog_repository.dart';
import '../services/inventory_service.dart';
import 'widgets.dart';

class _Row {
  _Row(this.view)
      : qty = TextEditingController(),
        cost = TextEditingController(text: Money.toInput(view.inventory?.costCents)),
        sale = TextEditingController(text: Money.toInput(view.inventory?.saleCents));
  final ProductView view;
  final TextEditingController qty;
  final TextEditingController cost;
  final TextEditingController sale;
  String? error;
}

/// Tabela editável para lançar quantidade, custo e venda de vários produtos.
class BulkEntryScreen extends StatefulWidget {
  const BulkEntryScreen({super.key, required this.productIds});
  final List<int> productIds;

  @override
  State<BulkEntryScreen> createState() => _BulkEntryScreenState();
}

class _BulkEntryScreenState extends State<BulkEntryScreen> {
  List<_Row>? _rows;
  bool _saving = false;
  final _supplier = TextEditingController();
  final _lot = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_rows == null) _load();
  }

  Future<void> _load() async {
    final views = await AppScope.of(context)
        .catalog
        .search(CatalogQuery(ids: widget.productIds, limit: widget.productIds.length));
    if (mounted) setState(() => _rows = views.map(_Row.new).toList());
  }

  Future<void> _save() async {
    final rows = _rows!;
    final inputs = <StockEntryInput>[];
    var hasError = false;
    for (final r in rows) {
      r.error = null;
      if (r.qty.text.trim().isEmpty) continue; // linha sem quantidade é ignorada
      final q = int.tryParse(r.qty.text.trim());
      final c = Money.parse(r.cost.text);
      final s = Money.parse(r.sale.text);
      if (q == null || q <= 0) {
        r.error = 'Quantidade inválida';
      } else if (c == null) {
        r.error = 'Custo inválido';
      } else if (s == null || s <= 0) {
        r.error = 'Venda inválida';
      } else {
        final input = StockEntryInput(
          productId: r.view.id,
          quantity: q,
          costCents: c,
          saleCents: s,
          promoCents: r.view.inventory?.promoCents != null && r.view.inventory!.promoCents! < s
              ? r.view.inventory!.promoCents
              : null,
          lot: _lot.text.trim(),
          supplierName: _supplier.text.trim(),
        );
        final errs = input.validate();
        if (errs.isNotEmpty) {
          r.error = errs.first;
        } else {
          inputs.add(input);
        }
      }
      if (r.error != null) hasError = true;
    }
    setState(() {});
    if (hasError) {
      showSnack(context, 'Corrija as linhas destacadas. Nada foi salvo.', error: true);
      return;
    }
    if (inputs.isEmpty) {
      showSnack(context, 'Informe a quantidade de pelo menos um produto.', error: true);
      return;
    }
    final ok = await confirmDialog(context,
        title: 'Confirmar cadastro em massa',
        message: '${inputs.length} produto(s), ${inputs.fold<int>(0, (s, i) => s + i.quantity)} unidade(s). '
            'Capital investido: ${Money.format(inputs.fold<int>(0, (s, i) => s + i.quantity * i.costCents))}.');
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    try {
      await AppScope.of(context).inventory.bulkAddStock(inputs);
      if (mounted) {
        showSnack(context, 'Estoque atualizado (${inputs.length} produtos)');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _cell(TextEditingController c, {bool money = false, double width = 96}) => SizedBox(
        width: width,
        child: TextField(
          controller: c,
          keyboardType: money ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.number,
          decoration: InputDecoration(isDense: true, prefixText: money ? r'R$ ' : null),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: const Text('Cadastro em massa')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: _saving || rows == null ? null : _save,
            icon: const Icon(Icons.save),
            label: const Text('Salvar tudo (transação única)'),
          ),
        ),
      ),
      body: rows == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Row(children: [
                  Expanded(child: TextField(controller: _supplier, decoration: const InputDecoration(labelText: 'Fornecedor (todos)'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: _lot, decoration: const InputDecoration(labelText: 'Lote (todos)'))),
                ]),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: 12,
                    headingRowHeight: 40,
                    dataRowMinHeight: 56,
                    dataRowMaxHeight: 72,
                    columns: const [
                      DataColumn(label: Text('Produto')),
                      DataColumn(label: Text('Qtd.')),
                      DataColumn(label: Text('Custo')),
                      DataColumn(label: Text('Venda')),
                      DataColumn(label: Text('Margem')),
                    ],
                    rows: [
                      for (final r in rows)
                        DataRow(
                          color: WidgetStatePropertyAll(r.error == null ? null : Colors.red.withValues(alpha: 0.08)),
                          cells: [
                            DataCell(SizedBox(
                              width: 170,
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(r.view.product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                                Text(r.error ?? r.view.brand.name,
                                    style: TextStyle(fontSize: 11, color: r.error == null ? Colors.black54 : Colors.red)),
                              ]),
                            )),
                            DataCell(_cell(r.qty, width: 56)),
                            DataCell(_cell(r.cost, money: true)),
                            DataCell(_cell(r.sale, money: true)),
                            DataCell(ListenableBuilder(
                              listenable: Listenable.merge([r.cost, r.sale]),
                              builder: (_, _) => Text(PriceMetrics.formatBasisPoints(PriceMetrics(
                                      costCents: Money.parse(r.cost.text) ?? 0,
                                      saleCents: Money.parse(r.sale.text) ?? 0)
                                  .marginBasisPoints)),
                            )),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text('Linhas sem quantidade são ignoradas. Todos os itens são gravados juntos ou nenhum é gravado.',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
    );
  }
}
