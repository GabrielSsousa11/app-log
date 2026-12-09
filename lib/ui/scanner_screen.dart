import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../app/app_scope.dart';
import '../app/theme.dart';
import '../core/gtin.dart';
import '../core/money.dart';
import '../services/catalog_repository.dart';
import 'catalog_screen.dart';
import 'product_detail_screen.dart';
import 'product_form_screen.dart';
import 'stock_dialogs.dart';
import 'stock_entry_screen.dart';
import 'widgets.dart';

/// Leitor de código de barras pela câmera (processamento local no aparelho).
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
      BarcodeFormat.itf14,
    ],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handle(String code) async {
    if (_busy) return;
    _busy = true;
    await _controller.stop();
    if (!mounted) return;
    final s = AppScope.of(context);
    final view = await s.catalog.findByCode(code);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => view == null ? _NotFoundSheet(code: code) : _FoundSheet(view: view),
    );
    _busy = false;
    if (mounted) await _controller.start();
  }

  Future<void> _manual() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Digitar código'),
        content: TextField(controller: ctrl, autofocus: true, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'EAN, referência ou identificador')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Buscar')),
        ],
      ),
    );
    if (code != null && code.isNotEmpty) await _handle(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Escanear produto', style: TextStyle(color: Colors.white)),
        actions: [
          IconButton(onPressed: () => _controller.toggleTorch(), icon: const Icon(Icons.flash_on)),
          IconButton(onPressed: _manual, icon: const Icon(Icons.keyboard)),
        ],
      ),
      body: Stack(children: [
        MobileScanner(
          controller: _controller,
          onDetect: (capture) {
            final code = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
            if (code != null) _handle(code.trim());
          },
          errorBuilder: (context, error) => EmptyState(
            icon: Icons.no_photography_outlined,
            title: 'Câmera indisponível',
            message: 'Permita o acesso à câmera nas configurações do Android ou digite o código.\n(${error.errorCode.name})',
            action: FilledButton(onPressed: _manual, child: const Text('Digitar código')),
          ),
        ),
        Center(
          child: Container(
            width: 280,
            height: 160,
            decoration: BoxDecoration(
              border: Border.all(color: EssenceColors.gold, width: 3),
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
        const Positioned(
          left: 0,
          right: 0,
          bottom: 40,
          child: Text('Aponte para o código de barras da embalagem',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
        ),
      ]),
    );
  }
}

class _FoundSheet extends StatelessWidget {
  const _FoundSheet({required this.view});
  final ProductView view;

  @override
  Widget build(BuildContext context) {
    final inv = view.inventory;
    final m = inv == null
        ? null
        : PriceMetrics(costCents: inv.costCents, saleCents: inv.saleCents, promoCents: inv.promoCents, quantity: inv.quantity);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ProductThumb(image: view.image, size: 96, full: true, label: view.product.name),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(view.product.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text('${view.brand.name} ${view.product.volume}'),
                const SizedBox(height: 6),
                if (m == null)
                  const StatusBadge('Fora do estoque', color: Colors.black54)
                else ...[
                  Text(m.hasPromo
                          ? '${Money.format(m.effectivePriceCents)} (de ${Money.format(inv!.saleCents)})'
                          : Money.format(m.effectivePriceCents),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: EssenceColors.plum)),
                  Text('${inv!.quantity} em estoque • margem ${PriceMetrics.formatBasisPoints(m.marginBasisPoints)}'),
                ],
              ]),
            ),
          ]),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => StockEntryScreen(productId: view.id)));
            },
            icon: const Icon(Icons.add),
            label: const Text('Adicionar unidades'),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: softButtonStyle,
            onPressed: inv != null && inv.quantity > 0
                ? () async {
                    Navigator.pop(context);
                    await showSaleSheet(context, view);
                  }
                : null,
            icon: const Icon(Icons.point_of_sale),
            label: const Text('Registrar venda'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: view.id)));
            },
            icon: const Icon(Icons.info_outline),
            label: const Text('Detalhes, preços e histórico'),
          ),
        ]),
      ),
    );
  }
}

class _NotFoundSheet extends StatelessWidget {
  const _NotFoundSheet({required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    final valid = Gtin.isValid(code);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Icon(Icons.help_outline, size: 40, color: EssenceColors.gold),
          const SizedBox(height: 8),
          Text('Código $code não encontrado', textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          Text(valid ? 'GTIN válido, ainda não cadastrado no catálogo local.' : 'O código não é um EAN/GTIN válido.',
              textAlign: TextAlign.center),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => ProductFormScreen(initialBarcode: code)));
            },
            icon: const Icon(Icons.add),
            label: const Text('Cadastrar produto manualmente'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final nav = Navigator.of(context);
              final picked = await nav.push<ProductView>(
                  MaterialPageRoute(builder: (_) => const CatalogScreen(pickMode: true)));
              if (picked == null || !context.mounted) return;
              final ok = await confirmAndAssociate(context, picked, code);
              if (ok && context.mounted) nav.pop();
            },
            icon: const Icon(Icons.link),
            label: const Text('Associar a um produto do catálogo'),
          ),
        ]),
      ),
    );
  }
}
