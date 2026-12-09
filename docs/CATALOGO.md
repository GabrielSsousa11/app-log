# Catálogo embarcado — cobertura, fontes e limitações

Versão `2026.12.09-obf`, gerada em 09/12/2026 a partir do Open Beauty Facts.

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

## Cobertura — o catálogo NÃO está completo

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
| Open Food Facts | Recusou as buscas automatizadas (resposta não-JSON); não usada. |
| Open Products Facts | 0 registros das quatro marcas. |
| Sites oficiais (boticario.com.br, natura.com.br, avon.com.br, eudora.com.br) | **Não usados.** Os termos de uso protegem textos e imagens e não há API pública gratuita de catálogo; extrair o conteúdo violaria a exigência de respeitar direitos e permissões. |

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
