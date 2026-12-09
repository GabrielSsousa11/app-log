# Catálogo embarcado — cobertura, fontes e limitações

O app traz dois catálogos embarcados, aplicados automaticamente na primeira
abertura (e novamente só quando a versão do arquivo mudar):

| Arquivo | Fonte | Produtos | EAN | Imagens |
|---|---|---:|---|---|
| `assets/catalog/anvisa_catalog.json.gz` | ANVISA — Dados Abertos (cosméticos regularizados) | 21.116 | não | não |
| `assets/catalog/seed_catalog.json` | Open Beauty Facts | 115 | sim (114) | 89 |

# 1. Catálogo ANVISA (versão `2026.12.09-anvisa`)

Gerado em 09/12/2026 a partir de
[`TA_CONSULTA_COSMETICOS.CSV`](https://dados.anvisa.gov.br/dados/CONSULTAS/PRODUTOS/TA_CONSULTA_COSMETICOS.CSV)
(atualizado pela ANVISA em 07/12/2026, 1.225.607 linhas), dados abertos do
Governo Federal (Lei 12.527/2011, Decreto 8.777/2016).

Todo cosmético vendido legalmente no Brasil precisa estar regularizado na
ANVISA (registro ou notificação). Por isso essa é a fonte pública mais
próxima de "todos os produtos vendidos no Brasil". Foram lidos **todos** os
produtos das empresas fabricantes/titulares das marcas:

| CNPJ | Empresa | Marcas identificadas |
|---|---|---|
| 77.388.007/0001-57 | Botica Comercial Farmacêutica (Grupo Boticário) | O Boticário, Eudora, quem disse, berenice?, Vult, O.U.i, Truss e marcas distribuídas (Revlon, Nuxe, Australian Gold, Lee Stafford, Bio-Oil, Sinful Colors, Pampers) |
| 00.190.373/0001-72 | Indústria e Comércio de Cosméticos Natura | Natura, Avon, Aesop, The Body Shop |
| 00.680.516/0001-24 | Avon Industrial | Avon, Korres |
| 56.991.441/0001-57 | Avon Cosméticos | Avon |

24.513 linhas → **21.116 produtos** após unificar nomes repetidos (o mesmo
produto aparece em vários processos; prevalece o registro vigente).

## Quantidade por marca

"Ativo" = regularização vigente (situação válida e dentro do vencimento).
"Descontinuado" = regularização cancelada ou vencida.

| Marca | Ativo | Descontinuado | Total |
|---|---:|---:|---:|
| Natura | 4.328 | 2.427 | 6.755 |
| Avon | 2.525 | 2.246 | 4.771 |
| O Boticário | 2.428 | 1.659 | 4.087 |
| Grupo Boticário (marca a confirmar) | 992 | 1.289 | 2.281 |
| Eudora | 1.238 | 157 | 1.395 |
| quem disse, berenice? | 515 | 65 | 580 |
| Vult | 285 | 0 | 285 |
| Korres | 40 | 160 | 200 |
| Truss | 168 | 2 | 170 |
| Aesop | 94 | 18 | 112 |
| O.U.i | 82 | 0 | 82 |
| Natura &Co (marca a confirmar) | 45 | 34 | 79 |
| The Body Shop | 73 | 0 | 73 |
| Avon (marca a confirmar) | 9 | 47 | 56 |
| Revlon | 49 | 0 | 49 |
| Lee Stafford | 34 | 9 | 43 |
| Nuxe | 43 | 0 | 43 |
| Australian Gold | 41 | 0 | 41 |
| Pampers | 9 | 0 | 9 |
| Sinful Colors | 3 | 0 | 3 |
| Bio-Oil | 2 | 0 | 2 |
| **Total** | **13.003** | **8.113** | **21.116** |

Por categoria (atribuída por palavras-chave do nome oficial):
Maquiagens 4.177 · Hidratantes 3.396 · Produtos capilares 2.518 ·
Sabonetes 2.461 · Perfumaria (gênero não informado) 1.912 ·
Não classificado 1.682 · Cuidados faciais 1.557 · Desodorantes 1.310 ·
Outros cuidados 650 · Body splash 535 · Cremes corporais 318 ·
Kits e presentes 163 · Perfumaria masculina 156 · Perfumaria feminina 141 ·
Perfumaria infantil 134 · Edições especiais e limitadas 5 · Refil 1.
16.153 produtos têm linha identificada (ex.: Ekos, Tododia, Kaiak, Nativa SPA, Egeo).

## Limitações (leia antes de confiar)

- **Sem código de barras, volume, preço nem imagem**: a base da ANVISA não
  traz esses dados. Ao escanear um EAN desconhecido, o app oferece procurar o
  produto no catálogo e **associar o código com a sua confirmação**.
- **Regularização ≠ à venda hoje**: um produto "ativo" tem regularização
  vigente, mas a marca pode já tê-lo tirado de linha. Itens descontinuados
  ficam ocultos no catálogo (botão "Mostrar descontinuados"), mas continuam
  encontráveis por pesquisa com o filtro ligado e pelo leitor de código.
- **Nomes oficiais**: aparecem em maiúsculas, como registrados; um mesmo
  produto em versões (refil, tamanhos) pode ter um único registro.
- **Marca inferida pelo nome**: quando o nome não permite identificar a marca
  com segurança, o item fica em "<Grupo> (marca a confirmar)" em vez de
  receber uma marca chutada. Edite o produto para corrigir — a edição o
  protege contra atualizações futuras.
- **Categoria inferida por palavras-chave**: perfumes sem "colônia/parfum" no
  nome e itens ambíguos ficam em "Não classificado" ou em "Perfumaria (gênero
  não informado)".
- **Cobertura**: inclui tudo o que as empresas acima regularizaram como
  cosmético. Ficam de fora itens que não são cosméticos para a ANVISA
  (ex.: acessórios, velas/difusores, roupas, alguns kits montados apenas com
  itens já regularizados) e produtos regularizados por terceiros
  (fabricantes contratados) em nome de outra empresa. Por isso **não é
  possível afirmar 100% de cobertura**.
- Os sites oficiais (boticario.com.br, natura.com.br, eudora.com.br) recusam
  acesso automatizado (HTTP 403) e protegem textos e imagens; não foram usados.

Regerar: `python3 tool/catalog/build_anvisa.py TA_CONSULTA_COSMETICOS.CSV saida.json`,
depois compactar (gzip) em `assets/catalog/anvisa_catalog.json.gz` e incrementar
`meta.versao`.

# 2. Catálogo Open Beauty Facts (versão `2026.12.09-obf`)

Produtos com EAN e foto, gerados em 09/12/2026 a partir do Open Beauty Facts.

## Quantidade efetivamente cadastrada

| Marca | Produtos | Com imagem | Com EAN válido | Registro do mercado brasileiro |
|---|---:|---:|---:|---:|
| Avon | 67 | 48 | 67 | 2 |
| Natura | 43 | 37 | 42 | 21 |
| Eudora | 3 | 2 | 3 | 3 |
| O Boticário | 2 | 2 | 2 | 2 |
| **Total** | **115** | **89** | **114** | **28** |

Imagens: 89 fotos (WebP, máx. 480 px, ~1,1 MB) + 89 miniaturas (160 px, ~360 KB),
licença CC BY-SA 3.0, crédito "Colaboradores do Open Beauty Facts".

Por categoria: Hidratantes 22 · Cuidados faciais 17 · Produtos capilares 13 ·
Maquiagens 13 · Sabonetes 13 · Cremes corporais 10 · Outros cuidados 8 ·
Desodorantes 6 · Perfumaria masculina 4 · Perfumaria infantil 3 ·
Perfumaria feminina 3 · Body splash 2 · Refil de produtos 1.
**Sem registros:** Kits e presentes, Edições especiais e limitadas.

## Cobertura do catálogo Open Beauty Facts

Não existe uma lista pública e verificável do total de SKUs de cada marca, então
não é possível calcular um percentual de cobertura honesto. O que se pode afirmar:
os catálogos dessas marcas têm centenas a milhares de itens, e 115 registros são
uma fração pequena. O Boticário (2) e Eudora (3) estão praticamente ausentes da
base aberta. Dos 67 itens Avon, 63 foram registrados em outros países e apenas
2 no Brasil; dos 43 Natura, 21 são do mercado brasileiro e 21 de outros países
da América Latina/Europa (o país do registro está na descrição de cada produto).

## Fontes avaliadas

| Fonte | Uso |
|---|---|
| Open Beauty Facts (API pública, ODbL/CC BY-SA) | **Usada.** 33 buscas por texto + filtros de marca; 182 registros brutos → 115 após curadoria. |
| ANVISA — Dados Abertos (cosméticos) | **Usada** (seção 1). |
| Open Food Facts | Recusou as buscas automatizadas (resposta não-JSON); não usada. |
| Open Products Facts | 0 registros das quatro marcas. |
| Sites oficiais (boticario.com.br, natura.com.br, avon.com.br, eudora.com.br) | **Não usados.** Respondem 403 a acesso automatizado; os termos de uso protegem textos e imagens e não há API pública gratuita de catálogo; extrair o conteúdo violaria a exigência de respeitar direitos e permissões. |

## Curadoria aplicada

- Excluídas marcas homônimas: Natura Siberica, Natura Pro (Argélia), Diététique Natura, Natura Bissé, Quasar (Itália) etc.
- Excluídos registros sem nome ou com nome igual à marca.
- GTIN validado pelo dígito verificador; código com prefixo `2` tratado como código interno de loja (não EAN).
- Avisos na descrição quando o prefixo GS1 é incomum para a marca ou a sequência é atípica — confirme na embalagem.
- Categoria/subcategoria/linha atribuídas manualmente a partir do nome e da foto (ex.: "Match" corrigido de hidratante corporal para leave-in capilar conforme a embalagem).
- Nomes mantidos exatamente como na fonte (alguns em espanhol, inglês ou turco).
- Situação comercial de todos: **desconhecido** (a fonte não informa se o item continua à venda).
- Nenhum preço, quantidade ou dado comercial foi incluído.

## Como ampliar

1. Obtenha uma lista de produtos que você tenha direito de usar (planilha da consultoria/distribuidor, nota fiscal, catálogo próprio).
2. Use o modelo CSV da Central de Atualização.
3. Importe, revise a pré-visualização e confirme. Produtos e códigos novos entram; seu estoque não é alterado.
