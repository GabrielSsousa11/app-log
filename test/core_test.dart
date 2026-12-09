import 'package:essence_pro/core/csv.dart';
import 'package:essence_pro/core/dates.dart';
import 'package:essence_pro/core/gtin.dart';
import 'package:essence_pro/core/money.dart';
import 'package:essence_pro/core/text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  group('Money', () {
    test('parse formatos brasileiros e internacionais', () {
      expect(Money.parse('12,50'), 1250);
      expect(Money.parse(r'R$ 1.234,56'), 123456);
      expect(Money.parse('10'), 1000);
      expect(Money.parse('10.5'), 1050);
      expect(Money.parse('1.234'), 123400);
      expect(Money.parse('0,1'), 10);
      expect(Money.parse('-3,00'), -300);
      expect(Money.parse(''), isNull);
      expect(Money.parse('abc'), isNull);
      expect(Money.parse('1,234'), isNull);
    });

    test('soma de centavos não acumula erro de ponto flutuante', () {
      var total = 0;
      for (var i = 0; i < 1000; i++) {
        total += Money.parse('0,10')!;
      }
      expect(total, 10000);
    });

    test('format e toInput', () {
      expect(Money.format(123456).replaceAll(' ', ' '), r'R$ 1.234,56');
      expect(Money.toInput(1205), '12,05');
      expect(Money.toInput(null), '');
    });

    test('indicadores com preço promocional', () {
      const m = PriceMetrics(costCents: 2000, saleCents: 5000, promoCents: 4000, quantity: 3);
      expect(m.hasPromo, isTrue);
      expect(m.effectivePriceCents, 4000);
      expect(m.unitProfitCents, 2000);
      expect(m.marginBasisPoints, 5000);
      expect(m.markupBasisPoints, 10000);
      expect(m.investedCents, 6000);
      expect(m.potentialRevenueCents, 12000);
      expect(m.potentialProfitCents, 6000);
    });

    test('promoção maior que o preço de venda é ignorada', () {
      const m = PriceMetrics(costCents: 1000, saleCents: 3000, promoCents: 3500);
      expect(m.hasPromo, isFalse);
      expect(m.effectivePriceCents, 3000);
    });

    test('margem nula sem preço de venda', () {
      const m = PriceMetrics(costCents: 1000, saleCents: 0);
      expect(m.marginBasisPoints, isNull);
    });
  });

  group('Gtin', () {
    test('valida EAN-13, EAN-8, UPC e GTIN-14', () {
      expect(Gtin.isValid('7891033491391'), isTrue);
      expect(Gtin.isValid('7891033491392'), isFalse);
      expect(Gtin.isValid('11046240'), isTrue);
      expect(Gtin.isValid('094000459166'), isTrue);
      expect(Gtin.isValid('37891033522140'), isTrue);
      expect(Gtin.isValid('78910334913'), isFalse);
      expect(Gtin.isValid(' 7891033491391x'), isFalse);
    });

    test('formato e códigos internos', () {
      expect(Gtin.formatOf('7891033491391'), 'EAN13');
      expect(Gtin.formatOf('2000000161105'), 'INTERNO');
      expect(Gtin.formatOf('11046240'), 'EAN8');
    });
  });

  group('Texto', () {
    test('normaliza acentos e pontuação', () {
      expect(normalizeText('Águas Jardim de Peônias!'), 'aguas jardim de peonias');
      expect(normalizeText('  Siàge   Men '), 'siage men');
      expect(slugify('Perfumaria Feminina'), 'perfumaria-feminina');
      expect(searchTokens('Ekos  Maracujá'), ['ekos', 'maracuja']);
    });
  });

  group('CSV', () {
    test('detecta ponto e vírgula e trata aspas', () {
      const text = '﻿nome;marca;descricao\r\n"Kaiak; Urbe";Natura;"Linha ""clássica"""\r\n\r\nEgeo;O Boticário;\n';
      final rows = CsvCodec.decodeWithHeader(text);
      expect(rows, hasLength(2));
      expect(rows[0]['nome'], 'Kaiak; Urbe');
      expect(rows[0]['descricao'], 'Linha "clássica"');
      expect(rows[1]['marca'], 'O Boticário');
      expect(rows[1]['descricao'], '');
    });

    test('vírgula e quebra de linha dentro de aspas', () {
      final rows = CsvCodec.decode('a,b\n"x\ny",2\n');
      expect(rows, [
        ['a', 'b'],
        ['x\ny', '2'],
      ]);
    });

    test('encode/decode ida e volta', () {
      final data = [
        ['nome', 'obs'],
        ['A;B', 'diz "oi"'],
      ];
      expect(CsvCodec.decode(CsvCodec.encode(data)), data);
    });
  });

  group('Datas', () {
    test('parse de formatos comuns', () {
      expect(Dates.parse('31/12/2027'), DateTime(2027, 12, 31));
      expect(Dates.parse('2027-01-05'), DateTime(2027, 1, 5));
      expect(Dates.parse('05/2027'), DateTime(2027, 5, 31));
      expect(Dates.parse('31/02/2027'), isNull);
      expect(Dates.parse('1/1/27'), DateTime(2027, 1, 1));
      expect(Dates.parse(''), isNull);
    });
  });
}
