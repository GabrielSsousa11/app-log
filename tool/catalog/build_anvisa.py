#!/usr/bin/env python3
"""Gera assets/catalog/anvisa_catalog.json a partir dos dados abertos da ANVISA.

Fonte: https://dados.anvisa.gov.br/dados/CONSULTAS/PRODUTOS/TA_CONSULTA_COSMETICOS.CSV
(cosméticos regularizados — notificados e registrados — no Brasil).

Uso:
    curl -o cosm.csv https://dados.anvisa.gov.br/dados/CONSULTAS/PRODUTOS/TA_CONSULTA_COSMETICOS.CSV
    python3 tool/catalog/build_anvisa.py cosm.csv assets/catalog/anvisa_catalog.json

A marca é atribuída SOMENTE quando aparece explicitamente no nome oficial ou
quando o nome começa por uma linha comercial inequívoca da marca. Os demais
produtos ficam com a marca "<Grupo> (marca a confirmar)". Nada é inventado:
não há EAN, volume, preço nem imagem nesta fonte.
"""
import collections
import csv
import datetime
import json
import re
import sys
import unicodedata

# Empresas responsáveis (CNPJ) dos grupos das quatro marcas.
COMPANIES = {
    '77388007000157': 'Grupo Boticário',   # BOTICA COMERCIAL FARMACEUTICA LTDA.
    '00190373000172': 'Natura &Co',        # INDUSTRIA E COMERCIO DE COSMETICOS NATURA LTDA
    '00680516000124': 'Avon',              # AVON INDUSTRIAL LTDA
    '56991441000157': 'Avon',              # AVON COSMÉTICOS LTDA.
}


def norm(s):
    s = unicodedata.normalize('NFKD', s or '').encode('ascii', 'ignore').decode().upper()
    return re.sub(r'\s+', ' ', re.sub(r'[^A-Z0-9.!?&+\- ]', ' ', s)).strip()


# Prefixos inequívocos (nome normalizado começa com) -> marca.
BOTICARIO_LINES = [
    'CUIDE-SE BEM', 'NATIVA SPA', 'MAKE B', 'MATCH', 'MALBEC', 'INTENSE', 'FLORATTA', 'EGEO',
    'BOTIK', 'COFFEE', 'QUASAR', 'LILY', "L EAU DE LILY", 'GLAMOUR', 'ZAAD', 'BOTICA 214', 'BOTICA',
    'DR. BOTICA', 'DR BOTICA', 'BOTI BABY', 'BOTI.SUN', 'BOTI SUN', 'BOTI ', 'BOTICOLLECTION',
    'UOMINI', 'ARBO', 'LIZ ', 'CELEBRE', 'ELYSEE', 'ACCORDES', 'THATY', 'STYLETTO', 'CONNEXION',
    'INSENSATEZ', 'CLASH', 'HER CODE', 'KALANIT', 'FLEUR D AGE', 'MEN ', 'O BOTICARIO', 'BOTICARIO',
    'CAPRICHO', 'LINDA', 'PORTINARI',
]
EUDORA_LINES = [
    'EUDORA', 'SIAGE', 'INSTANCE', 'NIINA', 'GLAM ', 'CLUB 6', 'KISS ME', 'SOUL', 'AURIEN',
    'IMPRESSION', 'LYRA', 'INTENTION', 'DIVA', 'VELVET', 'MAGNIFIC', 'IMENSI', 'LA VICTORIA',
]
OTHER_BOTICA = [
    ('QUEM DISSE', 'quem disse, berenice?'), ('QDB', 'quem disse, berenice?'),
    ('O.U.I', 'O.U.i'), ('VULT', 'Vult'), ('TRUSS', 'Truss'), ('REVLON', 'Revlon'),
    ('AUSTRALIAN GOLD', 'Australian Gold'), ('LEE STAFFORD', 'Lee Stafford'), ('NUXE', 'Nuxe'),
    ('BIO-OIL', 'Bio-Oil'), ('SINFULCOLORS', 'Sinful Colors'), ('PAMPERS', 'Pampers'),
]
AVON_LINES = ['ADVANCE TECHNIQUES', 'TECHNIQUES', 'COLOR TREND', 'TAPAGE', 'CHRISTIAN LACROIX']

# Somente estas marcas entram no catálogo; itens de outras marcas dos grupos
# (Vult, Aesop, Korres...) e itens cuja marca não foi identificada são excluídos.
KEEP_BRANDS = {'O Boticário', 'Eudora', 'Natura', 'Avon'}

NATURA_LINES = [
    'NATURA', 'EKOS', 'TODODIA', 'CHRONOS', 'UNA ', 'FACES', 'ESSENCIAL', 'KAIAK', 'HUMOR', 'LUNA',
    'BIOGRAFIA', 'PLANT', 'LUMINA', 'SOU ', 'MAMAE E BEBE', 'NATURE', 'BOTHANICA', 'SEVE', 'KRISKA',
    'AGUAS', 'ILIA', 'HOMEM', 'NATURATODODIA',
]


def has_word(n, w):
    return re.search(r'(^|[^A-Z0-9])' + re.escape(w) + r'($|[^A-Z0-9])', n) is not None


def starts(n, prefixes):
    return any(n.startswith(p) if p.endswith(' ') else (n == p or n.startswith(p + ' ') or n.startswith(p + '.') or n.startswith(p + ',')) or (p.endswith('.') and n.startswith(p)) for p in prefixes)


def classify_brand(group, n):
    if group == 'Avon':
        if n.startswith('KORRES'):
            return 'Korres', True
        if has_word(n, 'AVON') or n.startswith('MARK') or starts(n, AVON_LINES):
            return 'Avon', True
        return 'Avon (marca a confirmar)', False
    if group == 'Natura &Co':
        if has_word(n, 'AVON') or n.startswith('MARK.') or n.startswith('MARK ') or starts(n, AVON_LINES):
            return 'Avon', True
        if n.startswith('AESOP'):
            return 'Aesop', True
        if n.startswith('THE BODY SHOP'):
            return 'The Body Shop', True
        if has_word(n, 'NATURA') or starts(n, NATURA_LINES):
            return 'Natura', True
        return 'Natura &Co (marca a confirmar)', False
    # Grupo Boticário
    if has_word(n, 'EUDORA') or starts(n, EUDORA_LINES):
        return 'Eudora', True
    if 'BOTICARIO' in n or starts(n, BOTICARIO_LINES):
        return 'O Boticário', True
    for prefix, brand in OTHER_BOTICA:
        if n.startswith(prefix):
            return brand, True
    return 'Grupo Boticário (marca a confirmar)', False


KIDS = r'INFANTIL|KIDS|\bKID\b|BABY|BEBE|CRIANCA|MENINA|MENINO|NATURE |LUNINHA|BOTIK KIDS|BOTI BABY|TEEN'
MASC = r'MASCULIN|\bHOMEM\b|\bMEN\b|HOMME|FOR HIM|\bMAN\b|\bMALE\b|POUR LUI|\bHIM\b'
FEM = r'FEMININ|MULHER|FOR HER|WOMAN|FEMME|\bHER\b|POUR ELLE'

RULES = [
    # (regex, categoria, subcategoria)  — ordem importa
    (r'\bKIT\b|ESTOJO|\bPRESENTE\b|CONJUNTO|QUARTETO|\bTRIO\b|\bDUO KIT', 'Kits e presentes', 'Kit'),
    (r'EDICAO LIMITADA|EDICAO ESPECIAL|LIMITED EDITION|EDICAO DE NATAL', 'Edições especiais e limitadas', ''),
    (r'BRILHO LABIAL|\bLASH\b|LASHES|\bLIP\b|^REVLON .*MASCARA', 'Maquiagens', ''),
    (r'BRUMA FACIAL|BRUMA PARA O ROSTO|BRUMA HIDRATANTE FACIAL', 'Cuidados faciais', 'Bruma facial'),
    (r'BRUMA (CAPILAR|IMPERMEABILIZANTE|PARA (OS )?CABELOS)', 'Produtos capilares', ''),
    (r'BODY SPLASH|BODY SPRAY|\bBRUMA\b|BODY MIST|SPLASH', 'Body splash', 'Body splash'),
    (r'DESODORANTE COLONIA|DEO COLONIA|DEOCOLONIA|AGUA DE COLONIA|\bCOLONIA\b|EAU DE PARFUM|EAU DE TOILETTE|EAU DE COLOGNE|\bPARFUM\b|PERFUME|DEO PARFUM|DEOPARFUM|\bELIXIR\b|\bEAU\b|EXTRAIT', 'PERFUMARIA', ''),
    (r'SPRAY CORPORAL PERFUMADO|DESODORANTE SPRAY CORPORAL PERFUMADO|\bREFRESCANTES\b', 'Body splash', 'Spray corporal perfumado'),
    (r'^(?!.*(ANTITRANSPIRANTE|ANTIPERSPIRANTE|AEROSOL|ROLL|STICK|BASTAO)).*(DESODORANTE HIDRATANTE|HIDRATANTE DESODORANTE|LOCAO DESODORANTE|OLEO DESODORANTE|CREME DESODORANTE|DESODORANTE CORPORAL|POLPA DESODORANTE|NECTAR DESODORANTE|GELEIA DESODORANTE|MANTEIGA DESODORANTE)', 'Hidratantes', ''),
    (r'ANTITRANSPIRANTE|ANTIPERSPIRANTE|DESODORANTE|ROLL-ON|ROLL ON|\bAEROSOL\b', 'Desodorantes', ''),
    (r'SABONETE|GEL DE BANHO|ESPUMA DE BANHO|SHOWER|BANHO DE ESPUMA|SAVON|BUBBLE BATH|GEL DOUCHE|BODY WASH|BODY CLEANSER|HAND WASH', 'Sabonetes', ''),
    (r'BB CREAM|CC CREAM', 'Maquiagens', 'BB/CC cream'),
    (r'\bMASCARA\b(?!.*(FACIAL|CILIO|ROSTO|OLHO|ARGILA|PEEL|LABIAL|PELE))', 'Produtos capilares', 'Máscara capilar'),
    (r'SHAMPOO|CONDITIONER|CONDICIONADOR|CAPILAR|CABELO|LEAVE-IN|LEAVE IN|FINALIZADOR|COLORACAO|TONALIZANTE|POMADA MODELADORA|MODELADOR|CACHOS|\bFIOS\b|\bHAIR\b|DESCOLORANTE|ALISANTE|RELAXANTE|ATIVADOR DE CACHOS|COUPAGE', 'Produtos capilares', ''),
    (r'\bBATOM|\bBASE\b|\bPO COMPACTO|\bPO FACIAL|\bPO SOLTO|\bBLUSH|SOMBRA|DELINEADOR|RIMEL|MASCARA PARA CILIOS|MASCARA DE CILIOS|MASCARA PARA OS CILIOS|CILIOS|CORRETIVO|ILUMINADOR|\bPRIMER|ESMALTE|\bGLOSS|\bLAPIS|PALETA|PALETTE|CONTORNO|BRONZER|FIXADOR DE MAQUIAGEM|MAQUIAGEM|\bLABIAL|LIP TINT|BALM LABIAL|BALSAMO LABIAL|SOBRANCELHA|TOP COAT|BASE COAT|\bCOR\b.*\bLABIOS|\bLABIOS', 'Maquiagens', ''),
    (r'FACIAL|\bROSTO\b|SERUM|ANTISSINAIS|ANTI-IDADE|ANTIRRUGAS|AGUA MICELAR|MICELAR|TONICO|DEMAQUILANTE|AREA DOS OLHOS|CONTORNO DOS OLHOS|\bOLHOS\b|BARBA|BARBEAR|PELE OLEOSA|ANTIACNE|ACNE|CLAREADOR|VITAMINA C|ACIDO HIALURONICO|RETINOL|NIACINAMIDA|LIMPEZA|CLEANSER|ESFOLIANTE FACIAL', 'Cuidados faciais', ''),
    (r'PROTETOR SOLAR|BRONZEADOR|\bFPS\b|\bSPF\b|POS-SOL|POS SOL|AUTOBRONZEADOR|REPELENTE', 'Outros cuidados', 'Proteção solar'),
    (r'MANTEIGA|CREME PARA O CORPO|CREME CORPORAL|CREME HIDRATANTE CORPORAL|CREME DESODORANTE|CREME NUTRITIVO|POLPA', 'Cremes corporais', ''),
    (r'HIDRATANTE|LOCAO|\bOLEO\b|NECTAR|MAOS|\bPES\b|CREME', 'Hidratantes', ''),
    (r'ESFOLIANTE|\bSAIS\b|ALCOOL GEL|ANTISSEPTICO|TALCO|DEPILAT|INTIMO|ENXAGUANTE|CREME DENTAL|VELA|DIFUSOR|AROMATIZADOR|HOME SPRAY|AMBIENTE', 'Outros cuidados', ''),
]

SUB = [
    (r'DESODORANTE COLONIA|DEO COLONIA|DEOCOLONIA', 'Desodorante colônia'),
    (r'EAU DE PARFUM|DEO PARFUM|DEOPARFUM|\bPARFUM\b', 'Eau de parfum'),
    (r'EAU DE TOILETTE', 'Eau de toilette'),
    (r'AGUA DE COLONIA|\bCOLONIA\b', 'Colônia'),
    (r'ROLL-ON|ROLL ON', 'Desodorante roll-on'),
    (r'AEROSOL', 'Desodorante aerossol'),
    (r'ANTITRANSPIRANTE', 'Antitranspirante'),
    (r'SABONETE LIQUIDO', 'Sabonete líquido'),
    (r'SABONETE EM BARRA|SABONETE BARRA|SABONETES', 'Sabonete em barra'),
    (r'SHAMPOO', 'Shampoo'), (r'CONDICIONADOR', 'Condicionador'),
    (r'MASCARA CAPILAR|MASCARA DE TRATAMENTO|MASCARA DE HIDRATACAO|MASCARA DE NUTRICAO|MASCARA DE RECONSTRUCAO', 'Máscara capilar'),
    (r'LEAVE-IN|LEAVE IN', 'Leave-in'), (r'FINALIZADOR', 'Finalizador'),
    (r'COLORACAO|TONALIZANTE', 'Coloração'),
    (r'BATOM', 'Batom'), (r'\bBASE\b', 'Base'), (r'PO COMPACTO|PO FACIAL|PO SOLTO', 'Pó'),
    (r'BLUSH', 'Blush'), (r'SOMBRA', 'Sombra'), (r'DELINEADOR', 'Delineador'),
    (r'MASCARA PARA CILIOS|MASCARA DE CILIOS|MASCARA PARA OS CILIOS|RIMEL', 'Máscara para cílios'),
    (r'ESMALTE', 'Esmalte'), (r'GLOSS', 'Gloss'), (r'CORRETIVO', 'Corretivo'), (r'ILUMINADOR', 'Iluminador'),
    (r'PALETA|PALETTE', 'Paleta'), (r'LAPIS', 'Lápis'),
    (r'SERUM', 'Sérum'), (r'AGUA MICELAR|MICELAR', 'Água micelar'), (r'TONICO', 'Tônico'),
    (r'DEMAQUILANTE', 'Demaquilante'), (r'POS BARBA|POS-BARBA', 'Pós-barba'),
    (r'MAOS', 'Mãos'), (r'\bPES\b', 'Pés'), (r'MANTEIGA', 'Manteiga corporal'),
    (r'LOCAO', 'Loção'), (r'\bOLEO\b', 'Óleo'), (r'BODY SPLASH|SPLASH', 'Body splash'),
    (r'BODY SPRAY', 'Body spray'), (r'BRUMA', 'Bruma'), (r'PROTETOR SOLAR|\bFPS\b', 'Protetor solar'),
    (r'ESFOLIANTE', 'Esfoliante'), (r'HIDRATANTE', 'Hidratante'),
]


def categorize(n):
    refill = bool(re.search(r'\bREFIL\b|\bREPUESTO\b', n))
    # Sem palavra-chave reconhecível: não chutar a categoria.
    cat, sub = 'Não classificado', ''
    for rx, c, s in RULES:
        if re.search(rx, n):
            cat, sub = c, s
            break
    if cat == 'PERFUMARIA':
        if re.search(KIDS, n):
            cat = 'Perfumaria infantil'
        elif re.search(MASC, n):
            cat = 'Perfumaria masculina'
        elif re.search(FEM, n):
            cat = 'Perfumaria feminina'
        else:
            cat = 'Perfumaria (gênero não informado)'
    if not sub:
        for rx, s in SUB:
            if re.search(rx, n):
                sub = s
                break
    if refill:
        sub = (sub + ' (refil)').strip() if sub else 'Refil'
        cat = 'Refil de produtos'
    return cat, sub


GENERIC = set('''SABONETE DESODORANTE CREME SHAMPOO CONDICIONADOR LOCAO HIDRATANTE OLEO BATOM BASE PO
MASCARA ESMALTE COLONIA DEO PERFUME GEL ESPUMA SERUM PROTETOR AGUA BODY KIT REFIL LAPIS SOMBRA BLUSH
DELINEADOR PALETA PALETTE SPRAY ROLL-ON EAU DE DA DO DOS DAS PARA O A E COM EM SEM POR MULTI FPS
LIQUIDO BARRA CORPO MAOS PES FACIAL LABIAL CABELOS CAPILAR ANTITRANSPIRANTE AEROSOL TRATAMENTO FLUIDO
BALM BRUMA CORRETIVO ILUMINADOR PRIMER GLOSS RIMEL TONICO LEAVE-IN FINALIZADOR NUTRITIVO
'''.split())

BRAND_TOKENS = {
    'Natura': ['NATURA'], 'Avon': ['AVON', 'MARK.', 'MARK'], 'Eudora': ['EUDORA'],
    'O Boticário': ['O BOTICARIO', 'BOTICARIO'],
}


def strip_brand(brand, n):
    for t in BRAND_TOKENS.get(brand, []):
        n = re.sub(r'(^|\s)' + re.escape(t) + r'(\s|$)', ' ', n)
    return n.strip()


def main(src, dst):
    today = datetime.datetime.now()
    groups = collections.defaultdict(list)
    excluded = collections.Counter()
    total_rows = 0
    with open(src, encoding='latin1', newline='') as f:
        for row in csv.DictReader(f, delimiter=';'):
            cnpj = row['NU_CNPJ_EMPRESA']
            if cnpj not in COMPANIES:
                continue
            total_rows += 1
            name = re.sub(r'\s+', ' ', row['NO_PRODUTO']).strip()
            if not name:
                continue
            n = norm(name)
            brand, explicit = classify_brand(COMPANIES[cnpj], n)
            if brand not in KEEP_BRANDS:
                excluded[brand] += 1
                continue
            try:
                venc = datetime.datetime.strptime(row['DT_VENCIMENTO'][:10], '%d/%m/%Y')
            except ValueError:
                venc = None
            active = row['ST_SITUACAO_PRODUTO'] == 'S' and (venc is None or venc >= today)
            groups[(brand, n)].append(dict(row=row, name=name, active=active, venc=venc, explicit=explicit))

    # Linhas por frequência (após remover o nome da marca).
    first = collections.defaultdict(collections.Counter)
    second = collections.defaultdict(collections.Counter)
    for (brand, n) in groups:
        rest = strip_brand(brand, n).split()
        if rest:
            first[brand][rest[0]] += 1
        if len(rest) >= 2:
            second[brand][' '.join(rest[:2])] += 1

    def line_of(brand, n):
        rest = strip_brand(brand, n).split()
        if not rest or rest[0] in GENERIC or 'confirmar' in brand:
            return ''
        c1 = first[brand][rest[0]]
        if len(rest) >= 2 and rest[1] not in GENERIC:
            two = ' '.join(rest[:2])
            c2 = second[brand][two]
            if c2 >= 8 and c2 >= 0.6 * c1:
                return two
        return rest[0] if c1 >= 8 else ''

    products = []
    stats = collections.Counter()
    for (brand, n), recs in groups.items():
        recs.sort(key=lambda r: (not r['active'], r['row']['NU_PROCESSO']))
        best = recs[0]
        row = best['row']
        active = any(r['active'] for r in recs)
        cat, sub = categorize(n)
        line = line_of(brand, n).title()
        numbers = []
        for r in recs:
            num = r['row']['NU_REGISTRO'] or r['row']['NU_PROCESSO']
            if num and num not in numbers:
                numbers.append(num)
        kinds = sorted({(r['row']['DS_TIPO_PETICAO'] or 'Registro') for r in recs})
        venc = max((r['venc'] for r in recs if r['venc']), default=None)
        desc = [
            f"Regularização na ANVISA: {', '.join(kinds)}.",
            f"Empresa: {row['NO_RAZAO_SOCIAL_EMPRESA'].strip()} (CNPJ {row['NU_CNPJ_EMPRESA']}).",
        ]
        if venc:
            desc.append(f"Vencimento da regularização: {venc.strftime('%d/%m/%Y')}.")
        if not active:
            desc.append('Regularização vencida ou cancelada — produto provavelmente fora de linha.')
        if len(recs) > 1:
            desc.append(f'{len(recs)} processos com o mesmo nome.')
        if not best['explicit']:
            desc.append('Marca não identificada no nome oficial; confirme na embalagem.')
        try:
            upd = datetime.datetime.strptime(row['DT_ATUALIZACAO'][:10], '%d/%m/%Y').strftime('%Y-%m-%d')
        except ValueError:
            upd = ''
        products.append(dict(
            id_externo='anvisa:' + row['NU_PROCESSO'],
            nome=best['name'],
            marca=brand,
            linha=line,
            categoria=cat,
            subcategoria=sub,
            descricao=' '.join(desc),
            referencia='ANVISA ' + ' / '.join(numbers[:3]),
            situacao='ativo' if active else 'descontinuado',
            fonte='ANVISA — Dados Abertos (cosméticos regularizados)',
            fonte_url='https://dados.anvisa.gov.br/dados/CONSULTAS/PRODUTOS/TA_CONSULTA_COSMETICOS.CSV',
            atualizado_em=upd,
        ))
        stats[(brand, 'ativo' if active else 'descontinuado')] += 1

    products.sort(key=lambda p: (p['marca'], p['nome']))
    meta = dict(
        versao='2026.12.09-anvisa-4marcas',
        gerado_em=datetime.date.today().isoformat(),
        fonte='ANVISA — Dados Abertos: TA_CONSULTA_COSMETICOS.CSV',
        licenca_dados='Dados abertos do Governo Federal (Lei 12.527/2011, Decreto 8.777/2016)',
        linhas_lidas=total_rows,
        marcas=sorted(KEEP_BRANDS),
        linhas_excluidas=sum(excluded.values()),
        total=len(products),
    )
    with open(dst, 'w', encoding='utf-8') as f:
        json.dump(dict(meta=meta, produtos=products), f, ensure_ascii=False, separators=(',', ':'))
    for k in sorted(stats):
        print(stats[k], k)
    print('excluídas (linhas):', excluded.most_common())
    print('total', len(products), 'linhas', total_rows)
    print(collections.Counter(p['categoria'] for p in products).most_common())


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
