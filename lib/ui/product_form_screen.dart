import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../core/dates.dart';
import '../core/gtin.dart';
import '../core/money.dart';
import '../data/database.dart';
import '../services/catalog_repository.dart';
import '../services/inventory_service.dart';
import 'product_detail_screen.dart';
import 'widgets.dart';

const defaultCategories = [
  'Perfumaria masculina',
  'Perfumaria feminina',
  'Perfumaria infantil',
  'Hidratantes',
  'Cremes corporais',
  'Sabonetes',
  'Desodorantes',
  'Body splash',
  'Maquiagens',
  'Produtos capilares',
  'Cuidados faciais',
  'Kits e presentes',
  'Refil de produtos',
  'Edições especiais e limitadas',
  'Outros cuidados',
];

/// Cadastro manual (ou edição) de produto.
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.existing, this.initialBarcode = '', this.initialName = ''});
  final ProductView? existing;
  final String initialBarcode;
  final String initialName;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.product.name ?? widget.initialName);
  late final _brand = TextEditingController(text: widget.existing?.brand.name ?? '');
  late final _line = TextEditingController(text: widget.existing?.line?.name ?? '');
  late final _sub = TextEditingController(text: widget.existing?.subcategory?.name ?? '');
  late final _volume = TextEditingController(text: widget.existing?.product.volume ?? '');
  late final _desc = TextEditingController(text: widget.existing?.product.description ?? '');
  late final _ref = TextEditingController(text: widget.existing?.product.referenceCode ?? '');
  late final _variant = TextEditingController(text: widget.existing?.product.variant ?? '');
  late final _barcode = TextEditingController(text: widget.initialBarcode);
  // Preço e estoque iniciais (somente no cadastro).
  final _qty = TextEditingController();
  final _cost = TextEditingController();
  final _sale = TextEditingController();
  final _promo = TextEditingController();
  final _min = TextEditingController();
  final _expires = TextEditingController();
  final _lot = TextEditingController();
  late String? _category = widget.existing?.category?.name;
  late CommercialStatus _status = widget.existing?.product.status ?? CommercialStatus.ativo;
  bool _saving = false;

  bool get _editing => widget.existing != null;

  @override
  void dispose() {
    for (final c in [_name, _brand, _line, _sub, _volume, _desc, _ref, _variant, _barcode,
        _qty, _cost, _sale, _promo, _min, _expires, _lot]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _hasStock => [_qty, _cost, _sale, _promo, _min, _expires, _lot]
      .any((c) => c.text.trim().isNotEmpty);

  /// Entrada de estoque inicial; productId é preenchido após o cadastro.
  StockEntryInput _stockInput(int productId) => StockEntryInput(
        productId: productId,
        quantity: int.tryParse(_qty.text.trim()) ?? 0,
        costCents: Money.parse(_cost.text) ?? 0,
        saleCents: Money.parse(_sale.text) ?? 0,
        promoCents: _promo.text.trim().isEmpty ? null : Money.parse(_promo.text),
        minQuantity: int.tryParse(_min.text.trim()),
        expiresAt: Dates.parse(_expires.text),
        lot: _lot.text.trim(),
      );

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    if (!_editing && _hasStock) {
      final errors = _stockInput(0).validate();
      if (_expires.text.trim().isNotEmpty && Dates.parse(_expires.text) == null) {
        errors.add('Validade inválida (use dd/mm/aaaa ou mm/aaaa).');
      }
      if (errors.isNotEmpty) {
        showSnack(context, errors.join('\n'), error: true);
        return;
      }
    }
    final s = AppScope.of(context);
    final code = _barcode.text.trim();
    if (!_editing && code.isNotEmpty) {
      final ok = await confirmDialog(context,
          title: 'Confirmar código de barras',
          message: 'O código $code será associado a "${_name.text.trim()}".\n'
              '${Gtin.isValid(code) ? 'GTIN válido.' : 'Atenção: não é um EAN/GTIN válido; será salvo como código interno.'}\n'
              'Confira na embalagem antes de confirmar.',
          confirm: 'Associar e salvar');
      if (!ok) return;
    }
    setState(() => _saving = true);
    try {
      if (_editing) {
        if (widget.existing!.product.origin == ProductOrigin.catalogo && mounted) {
          final ok = await confirmDialog(context,
              title: 'Editar produto do catálogo?',
              message: 'Após a edição, este produto ficará protegido e não será alterado por futuras atualizações do catálogo.',
              confirm: 'Editar');
          if (!ok) return;
        }
        await s.catalog.updateManualFields(widget.existing!.id,
            name: _name.text,
            brandName: _brand.text,
            lineName: _line.text,
            categoryName: _category ?? '',
            subcategoryName: _sub.text,
            volume: _volume.text,
            description: _desc.text,
            referenceCode: _ref.text,
            variant: _variant.text,
            status: _status);
        if (mounted) Navigator.pop(context);
      } else {
        final id = await s.catalog.createManualProduct(
          name: _name.text,
          brandName: _brand.text,
          lineName: _line.text,
          categoryName: _category ?? '',
          subcategoryName: _sub.text,
          volume: _volume.text,
          description: _desc.text,
          referenceCode: _ref.text,
          variant: _variant.text,
          confirmedBarcodes: code.isEmpty ? [] : [code],
          status: _status,
        );
        if (_hasStock) await s.inventory.addStock(_stockInput(id));
        if (mounted) {
          Navigator.pushReplacement(
              context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: id)));
        }
      }
    } on StockValidationException catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } on BarcodeConflictException catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Editar produto' : 'Cadastrar produto')),
      body: DbBuilder<List<Brand>>(
        load: (s) => s.catalog.brands(),
        builder: (context, brands) => Form(
          key: _key,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nome do produto *'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Obrigatório' : null,
              ),
              const SizedBox(height: 10),
              SuggestField(
                controller: _brand,
                label: 'Marca *',
                suggestions: {...brands.map((b) => b.name), 'O Boticário', 'Eudora', 'Natura', 'Avon'},
                validator: (v) => (v ?? '').trim().isEmpty ? 'Obrigatório' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(controller: _line, decoration: const InputDecoration(labelText: 'Linha')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Categoria'),
                items: [
                  for (final c in {...defaultCategories, ?_category})
                    DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (v) => setState(() => _category = v),
              ),
              const SizedBox(height: 10),
              TextFormField(controller: _sub, decoration: const InputDecoration(labelText: 'Subcategoria')),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextFormField(controller: _volume, decoration: const InputDecoration(labelText: 'Volume ou peso'))),
                const SizedBox(width: 10),
                Expanded(child: TextFormField(controller: _variant, decoration: const InputDecoration(labelText: 'Variante', hintText: 'cor ou fragrância'))),
              ]),
              const SizedBox(height: 10),
              TextFormField(controller: _ref, decoration: const InputDecoration(labelText: 'Código de referência')),
              if (!_editing) ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: _barcode,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Código de barras (EAN)', helperText: 'Será pedida confirmação antes de associar.'),
                ),
              ],
              const SizedBox(height: 10),
              TextFormField(controller: _desc, maxLines: 3, decoration: const InputDecoration(labelText: 'Descrição')),
              const SizedBox(height: 10),
              DropdownButtonFormField<CommercialStatus>(
                isExpanded: true,
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Situação comercial'),
                items: [
                  for (final s in CommercialStatus.values) DropdownMenuItem(value: s, child: Text(statusLabel(s))),
                ],
                onChanged: (v) => setState(() => _status = v ?? _status),
              ),
              if (!_editing) ...[
                const SizedBox(height: 24),
                Text('Preço e estoque', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text('Opcional. Se preencher, informe a quantidade e o preço de venda.',
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextFormField(
                      controller: _qty,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(labelText: 'Quantidade'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _min,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(labelText: 'Estoque mínimo'),
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: MoneyField(controller: _cost, label: 'Preço de custo')),
                  const SizedBox(width: 10),
                  Expanded(child: MoneyField(controller: _sale, label: 'Preço de venda')),
                ]),
                const SizedBox(height: 10),
                MoneyField(controller: _promo, label: 'Preço promocional (opcional)'),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextFormField(
                      controller: _expires,
                      keyboardType: TextInputType.datetime,
                      decoration: const InputDecoration(labelText: 'Validade', hintText: 'dd/mm/aaaa'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: TextFormField(controller: _lot, decoration: const InputDecoration(labelText: 'Lote'))),
                ]),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check),
                label: Text(_editing ? 'Salvar alterações' : 'Cadastrar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
