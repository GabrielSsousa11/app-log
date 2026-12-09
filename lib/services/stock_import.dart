import '../core/csv.dart';
import '../core/dates.dart';
import '../core/money.dart';
import '../data/database.dart';
import 'catalog_repository.dart';
import 'inventory_service.dart';

/// Linha da planilha de estoque após validação.
class StockImportRow {
  StockImportRow(this.rowNumber, this.raw);
  final int rowNumber;
  final Map<String, String> raw;
  ProductView? product;
  StockEntryInput? input;
  final List<String> errors = [];
  final List<String> warnings = [];
  bool get isValid => errors.isEmpty && input != null;
}

class StockImportPreview {
  StockImportPreview(this.rows, this.fileErrors);
  final List<StockImportRow> rows;
  final List<String> fileErrors;
  List<StockImportRow> get valid => rows.where((r) => r.isValid).toList();
  List<StockImportRow> get invalid => rows.where((r) => !r.isValid).toList();
}

/// Importação de planilhas de estoque (CSV exportado do Excel/Planilhas).
///
/// Colunas: ean | referencia | id_externo (ao menos uma), quantidade, custo,
/// venda, promocional, minimo, lote, validade, aquisicao, fornecedor,
/// localizacao, observacoes.
class StockImporter {
  StockImporter(this.db)
      : catalog = CatalogRepository(db),
        inventory = InventoryService(db);

  final AppDatabase db;
  final CatalogRepository catalog;
  final InventoryService inventory;

  static const template =
      'ean;referencia;id_externo;nome;quantidade;custo;venda;promocional;minimo;lote;validade;aquisicao;fornecedor;localizacao;observacoes';

  static String _pick(Map<String, String> m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v != null && v.trim().isNotEmpty) return v.trim();
    }
    return '';
  }

  Future<StockImportPreview> preview(String csvText) async {
    final maps = CsvCodec.decodeWithHeader(csvText);
    if (maps.isEmpty) {
      return StockImportPreview([], ['Planilha vazia ou sem cabeçalho.']);
    }
    final header = maps.first.keys.toSet();
    if (!header.contains('quantidade')) {
      return StockImportPreview([], ['Coluna obrigatória ausente: quantidade.']);
    }
    final rows = <StockImportRow>[];
    final seen = <int, int>{};
    for (var i = 0; i < maps.length; i++) {
      final m = maps[i];
      final row = StockImportRow(i + 2, m);
      rows.add(row);
      final ean = _pick(m, ['ean', 'codigo_barras', 'gtin']);
      final ref = _pick(m, ['referencia', 'sku']);
      final ext = _pick(m, ['id_externo', 'id']);
      ProductView? p;
      for (final code in [ean, ext, ref]) {
        if (code.isEmpty) continue;
        p = await catalog.findByCode(code);
        if (p != null) break;
      }
      if (p == null) {
        row.errors.add(ean.isEmpty && ref.isEmpty && ext.isEmpty
            ? 'Informe ean, referencia ou id_externo.'
            : 'Produto não encontrado no catálogo (${[ean, ref, ext].where((s) => s.isNotEmpty).join(' / ')}).');
        continue;
      }
      row.product = p;
      if (seen.containsKey(p.id)) {
        row.warnings.add('Mesmo produto da linha ${seen[p.id]}: será lançado como outro lote.');
      }
      seen[p.id] = row.rowNumber;

      final qtyText = _pick(m, ['quantidade', 'qtd']);
      final qty = int.tryParse(qtyText);
      if (qty == null || qty <= 0) row.errors.add('Quantidade inválida: "$qtyText".');

      final existing = p.inventory;
      int? parseMoney(String key, {int? fallback, bool required = false}) {
        final t = _pick(m, [key]);
        if (t.isEmpty) {
          if (fallback == null && required) row.errors.add('Informe "$key".');
          return fallback;
        }
        final v = Money.parse(t);
        if (v == null) row.errors.add('Valor inválido em "$key": "$t".');
        return v;
      }

      final cost = parseMoney('custo', fallback: existing?.costCents, required: true);
      final sale = parseMoney('venda', fallback: existing?.saleCents, required: true);
      final promoText = _pick(m, ['promocional']);
      final promo = promoText.isEmpty ? existing?.promoCents : Money.parse(promoText);
      if (promoText.isNotEmpty && promo == null) {
        row.errors.add('Valor inválido em "promocional": "$promoText".');
      }
      final minText = _pick(m, ['minimo', 'quantidade_minima']);
      final min = minText.isEmpty ? null : int.tryParse(minText);
      if (minText.isNotEmpty && min == null) row.errors.add('Mínimo inválido: "$minText".');
      final valText = _pick(m, ['validade']);
      final validade = Dates.parse(valText);
      if (valText.isNotEmpty && validade == null) row.errors.add('Validade inválida: "$valText".');
      final aqText = _pick(m, ['aquisicao', 'data_aquisicao']);
      final aquisicao = Dates.parse(aqText);
      if (aqText.isNotEmpty && aquisicao == null) row.errors.add('Data de aquisição inválida: "$aqText".');
      if (validade != null && validade.isBefore(Dates.today())) {
        row.warnings.add('Lote já vencido.');
      }
      if (row.errors.isNotEmpty) continue;
      final input = StockEntryInput(
        productId: p.id,
        quantity: qty!,
        costCents: cost!,
        saleCents: sale!,
        promoCents: promo,
        minQuantity: min,
        acquiredAt: aquisicao,
        expiresAt: validade,
        lot: _pick(m, ['lote']),
        supplierName: _pick(m, ['fornecedor']),
        location: _pick(m, ['localizacao', 'local']).isEmpty ? null : _pick(m, ['localizacao', 'local']),
        notes: _pick(m, ['observacoes', 'obs']),
      );
      row.errors.addAll(input.validate());
      if (row.errors.isEmpty) row.input = input;
    }
    return StockImportPreview(rows, []);
  }

  /// Aplica somente as linhas válidas, em uma única transação.
  Future<int> apply(StockImportPreview preview) =>
      inventory.bulkAddStock(preview.valid.map((r) => r.input!).toList());
}
