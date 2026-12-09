# ESSENCE PRO

Aplicativo Android (Flutter/Dart) para lojas de cosméticos: catálogo de produtos
pré-cadastrados das marcas **O Boticário, Eudora, Natura e Avon**, estoque físico
independente com lotes e validade, leitor de código de barras, vendas, histórico
de preços, central de atualização do catálogo, cadastro em massa, importação de
planilhas e backup — tudo processado localmente, sem anúncios, sem mensalidade e
sem APIs pagas.

> Este repositório estava vazio quando o módulo foi criado; não havia código
> anterior do ESSENCE PRO a preservar. A preservação de dados é garantida pelas
> migrações versionadas, pela cópia automática do banco antes de qualquer
> migração e pelo backup/restauração.

## Funcionalidades

| Área | O que faz |
|---|---|
| Catálogo | 21.231 produtos pré-cadastrados: 21.116 da base oficial de cosméticos regularizados da ANVISA (Grupo Boticário, Natura, Avon e marcas dos mesmos grupos; sem EAN/imagem) + 115 do Open Beauty Facts com EAN e foto (ver [cobertura](docs/CATALOGO.md)), pesquisa instantânea por nome, marca, linha, categoria, subcategoria, EAN, referência e identificador; filtros por marca, categoria, situação, "fora do estoque" e "mostrar descontinuados" (ocultos por padrão). |
| Estoque | Independente do catálogo (todo produto começa sem estoque). Entrada com quantidade, custo, venda, promoção, mínimo, aquisição, validade, lote, fornecedor, localização e observações. Cálculo automático de lucro unitário, margem, markup, capital investido, valor potencial e lucro potencial. |
| Filtros do estoque | Disponíveis, sem estoque, estoque baixo, vencendo (30 dias), vencidos, em promoção, mais vendidos, maior margem. |
| Vendas e baixas | Venda e baixa consomem lotes por vencimento (FEFO); cada movimentação guarda custo do lote e preço praticado. |
| Leitor | Câmera do celular (ML Kit no aparelho, via `mobile_scanner`): mostra imagem, preço e estoque; adiciona unidades; registra venda; abre preços/histórico; se o código não existir, permite cadastro manual ou associação a um produto — sempre com confirmação explícita. |
| Imagens | Imagens autorizadas embarcadas em WebP (+ miniaturas), fotos pela câmera/galeria convertidas para WebP, carregamento sob demanda com `cacheWidth`, cache em disco persistente, download sob demanda somente de imagens com licença. |
| Central de atualização | Importa CSV/JSON, mostra pré-visualização (novos, atualizados com diferenças campo a campo, sem alteração, duplicados, protegidos, conflitos de código, ausentes/descontinuados), importa imagens autorizadas, mostra histórico e data da última atualização. |
| Cadastro em massa | Seleção múltipla no catálogo (toque longo) → tabela editável de quantidade/custo/venda → gravação em transação única. |
| Planilha de estoque | Importação CSV com pré-visualização, validação por linha e confirmação. |
| Backup | `.zip` com banco (cópia consistente via `VACUUM INTO`) + imagens + manifesto; restauração validada que guarda cópia dos dados atuais. |

## Garantias de integridade

- **Dinheiro em centavos inteiros** (`int`) em todo o banco e nos cálculos (`lib/core/money.dart`).
- **Atualizações de catálogo nunca tocam** `StoreInventory`, `InventoryBatches`, `InventoryMovements` ou `PriceHistory` (testado em `test/catalog_import_test.dart`).
- Campos vazios no arquivo importado **não apagam** informações existentes.
- Produtos cadastrados ou editados pelo proprietário ficam **protegidos** contra importações.
- Imagens enviadas pelo proprietário **não são substituídas** por imagens de catálogo.
- **Nenhum código de barras é associado sem confirmação**: códigos novos para produtos existentes exigem marcação manual na pré-visualização; códigos que já pertencem a outro produto são recusados.
- Códigos com dígito verificador GS1 inválido são descartados na importação.
- Histórico de movimentações e de preços é somente-inclusão.
- Todas as operações compostas usam **transações atômicas** do Drift.

## Banco de dados (SQLite + Drift)

Entidades em `lib/data/database.dart`:
`Brands`, `ProductLines`, `Categories` (subcategorias via `parentId`),
`CatalogProducts`, `ProductImages`, `ProductBarcodes`, `StoreInventory`,
`InventoryBatches`, `InventoryMovements`, `PriceHistory`, `CatalogUpdates`,
`Suppliers` — com chaves estrangeiras ativas e 15 índices de pesquisa.

Migrações: `AppDatabase.currentSchemaVersion` + mapa `_migrationSteps` (um passo
por versão; ausência de passo aborta a abertura em vez de perder dados). Antes de
qualquer migração o arquivo do banco é copiado para `backups/antes_migracao_v*.sqlite`
(`lib/data/connection.dart`).

## Formatos de importação

### Catálogo (CSV `;` ou `,`, ou JSON)

```
id_externo;nome;marca;linha;categoria;subcategoria;volume;descricao;ean;referencia;variante;situacao;fonte;fonte_url;atualizado_em;imagem_url;imagem_licenca;imagem_autoria
```

- `nome` e `marca` obrigatórios; vários EANs separados por `|`.
- `situacao`: `ativo`, `descontinuado` ou `desconhecido`.
- `imagem_url` só é aceita com `imagem_licenca` preenchida.
- JSON: lista de objetos com as mesmas chaves, ou `{"meta": {...}, "produtos": [...]}`.
- **Não há colunas de preço ou quantidade**: o catálogo não carrega informações comerciais.

### Estoque (CSV)

```
ean;referencia;id_externo;nome;quantidade;custo;venda;promocional;minimo;lote;validade;aquisicao;fornecedor;localizacao;observacoes
```

Valores como `12,50` ou `R$ 1.234,56`; datas `dd/mm/aaaa`, `aaaa-mm-dd` ou `mm/aaaa`.

### Imagens

Arquivos nomeados pelo EAN, referência ou identificador (ex.: `7891033491391.jpg`),
com declaração de autorização e licença obrigatórias.

## Desenvolvimento

```bash
flutter pub get
dart run build_runner build      # gera lib/data/database.g.dart
flutter analyze
flutter test
flutter build apk --release
```

Regenerar o catálogo da ANVISA (Python 3, sem dependências):

```bash
curl -O https://dados.anvisa.gov.br/dados/CONSULTAS/PRODUTOS/TA_CONSULTA_COSMETICOS.CSV
python3 tool/catalog/build_anvisa.py TA_CONSULTA_COSMETICOS.CSV anvisa_catalog.json
gzip -9 -c anvisa_catalog.json > assets/catalog/anvisa_catalog.json.gz
```

Regenerar o catálogo Open Beauty Facts (requer Python 3 + Pillow, acesso à internet):

```bash
python3 tool/catalog/fetch_obf.py   # baixa registros do Open Beauty Facts
python3 tool/catalog/curate.py      # filtra as quatro marcas e valida GTIN
python3 tool/catalog/build_seed.py  # mapeia categorias, baixa imagens, gera WebP
```

Os scripts gravam em `obf/` e `seed/` no diretório atual; copie
`seed/seed_catalog.json`, `seed/images` e `seed/thumbs` para `assets/catalog/`
e incremente `meta.versao` — o app aplica a nova versão automaticamente na
próxima abertura, sem tocar no estoque.

## Licenças de terceiros

Catálogo ANVISA: dados abertos do Governo Federal (ANVISA — Consultas,
cosméticos regularizados), Lei 12.527/2011 e Decreto 8.777/2016.

Dados do catálogo embarcado: © colaboradores do Open Beauty Facts, sob
[ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Imagens: CC BY-SA 3.0,
colaboradores do Open Beauty Facts. As marcas citadas pertencem aos seus
titulares; este app não tem vínculo com elas.
