import json,re,os,io,time,urllib.request,datetime
from PIL import Image
rows=[r for r in json.load(open('obf/curated_stage1.json')) if r['code']!='3700446417918']
PF,PM,PI='Perfumaria feminina','Perfumaria masculina','Perfumaria infantil'
H,CC,SB,DE,BS,MQ,CAP,FAC,REF,OUT='Hidratantes','Cremes corporais','Sabonetes','Desodorantes','Body splash','Maquiagens','Produtos capilares','Cuidados faciais','Refil de produtos','Outros cuidados'
M={ # code: (category, subcategory, line)
'7909189121762':(OUT,'Tratamento para unhas','Nail Experts'),
'7909189004980':(FAC,'Creme facial','Aclara'),
'5059018144102':(CAP,'Tratamento capilar','Advance Techniques'),
'5059018082251':(FAC,'Creme facial diurno','Anew'),
'7909189143085':(FAC,'Água micelar',''),
'5059018276933':(CAP,'Tratamento capilar','Advance Techniques'),
'5059018158437':(PM,'Eau de toilette','Aspire'),
'5059018074225':(H,'Óleo corporal','Care'),
'5050136343446':(MQ,'Bálsamo labial','Color Trend'),
'0803954302257':(CAP,'Shampoo a seco','Elastine'),
'5050136574024':(SB,'Sabonete líquido para mãos',''),
'5059018643506':(MQ,'Óleo labial',''),
'5059018643513':(MQ,'Óleo labial',''),
'0888761002989':(H,'Hidratante corporal','Moisture Therapy'),
'14059506':(H,'Loção para mãos e corpo','Naturals'),
'7909189138517':(CAP,'Creme para pentear','Naturals'),
'41473269':(H,'Cuidado corporal','Naturals'),
'0803954308655':(CAP,'Tratamento capilar','Organics'),
'5059018012753':(H,'Loção corporal','Pur Blanca'),
'11518402':(H,'Hidratante corporal','Skin So Soft'),
'7909189117260':(OUT,'Creme depilatório','Skin So Soft'),
'0888761621746':(OUT,'Protetor solar','Sun'),
'0888761621739':(FAC,'Protetor solar facial','Sun'),
'8801051478280':(MQ,'Primer para olhos',''),
'5050136582227':(OUT,'Espuma de banho',''),
'7899089417914':(PI,'Colônia infantil','Barbie'),
'7909189099429':(MQ,'Bálsamo labial',''),
'5059018225139':(OUT,'Espuma de banho',''),
'5059018638090':(H,'Creme para mãos','Care'),
'5059018083586':(H,'Loção corporal','Care'),
'7909189119509':(FAC,'Tônico facial','Clearskin'),
'7909189138562':(FAC,'Tratamento antiacne','Clearskin'),
'7909189193080':(CC,'Creme corporal','Care'),
'7909189131075':(OUT,'Creme depilatório',''),
'7909189326013':(FAC,'Hidratante facial',''),
'7909189145713':(H,'Creme para mãos',''),
'7909189037445':(H,'Creme suavizante',''),
'0888761431505':(FAC,'Creme facial','Anew'),
'5902069115211':(DE,'Desodorante',''),
'5059018504494':(SB,'Gel de banho',''),
'1017776666377':(MQ,'Bálsamo labial',''),
'7909189135905':(FAC,'Esfoliante facial',''),
'5050136854737':(H,'Creme para mãos','Care'),
'0803954301038':(CC,'Esfoliante corporal',''),
'5059018274120':(H,'Creme para mãos','Care'),
'6903072454662':(MQ,'Batom',''),
'7909189145249':(BS,'Loção perfumada',''),
'5059018114518':(CAP,'Tratamento antiqueda','Advance Techniques'),
'3126331701090':(MQ,'Hidratante com cor','Magix'),
'5050136970918':(MQ,'Iluminador','mark.'),
'7909589074651':(FAC,'Máscara facial',''),
'7909189128228':(H,'Loção hidratante',''),
'11046240':(H,'Loção corporal',''),
'5050136268336':(FAC,'Cuidado facial','Nutraeffects'),
'5050136235840':(FAC,'Gel de limpeza facial','Nutraeffects'),
'0888761587783':(MQ,'Bálsamo labial',''),
'7909189182602':(H,'Loção corporal','Pur Blanca'),
'7909189106639':(MQ,'Protetor labial',''),
'0888761703879':(SB,'Gel de banho','Senses'),
'0888761203546':(SB,'Sabonete líquido para mãos','Senses'),
'5059018124173':(FAC,'Gel de barbear e limpeza facial',''),
'5059018145291':(H,'Hidratante corporal','Skin So Soft'),
'5059018167781':(H,'Óleo seco em spray','Skin So Soft'),
'7790829008150':(PM,'Colônia masculina','Trekking'),
'7909189005031':(FAC,'Creme facial','Care'),
'5059018328045':(OUT,'Espuma de banho',''),
'0094000459166':(DE,'Desodorante roll-on','Wild Country'),
'7891033926497':(BS,'Bruma',''),
'37891033522140':(CAP,'Pomada modeladora','Siàge'),
'7891033926329':(CAP,'Máscara capilar',''),
'7899846037645':(PF,'Colônia','Águas'),
'7908371629192':(SB,'Sabonete em barra','Ekos'),
'4908286631115':(MQ,'Bálsamo labial',''),
'7899846012345':(FAC,'Creme antissinais','Chronos'),
'0942944827193':(H,'Creme para mãos',''),
'7899846023723':(H,'Creme para mãos','Ekos'),
'7908132279222':(CC,'Creme corporal','Tododia'),
'7908240820798':(CC,'Creme corporal','Tododia'),
'7908132216289':(CC,'Creme corporal',''),
'7908240832685':(DE,'Desodorante',''),
'7908132273367':(DE,'Desodorante roll-on','Biografia'),
'7909883125042':(DE,'Desodorante roll-on','Kaiak'),
'7899846078549':(DE,'Desodorante spray corporal','Tododia'),
'7898532709521':(H,'Cuidado corporal','Ekos'),
'7899846023693':(CC,'Creme corporal','Ekos'),
'7899846005194':(PF,'Desodorante colônia','Ekos'),
'7908132258012':(CC,'Néctar corporal','Ekos'),
'7908371608821':(MQ,'Base líquida','Faces'),
'7899846080665':(FAC,'Hidratante facial','Natura Homem'),
'7899846008225':(CAP,'Tratamento capilar',''),
'7908240868509':(SB,'Sabonete em barra','Tododia'),
'7898496310474':(PM,'Desodorante colônia','Kaiak'),
'7908240844299':(PM,'Desodorante colônia','Kaiak'),
'7899846009635':(FAC,'Esfoliante facial','Chronos'),
'7908016652882':(CAP,'Tratamento capilar','Lumina'),
'7908016659065':(H,'Cuidado corporal','Ekos'),
'7908132208390':(PI,'Colônia infantil','Mamãe e Bebê'),
'7908132208406':(PI,'Água de colônia infantil','Mamãe e Bebê'),
'8908232860039':(CC,'Creme corporal','Tododia'),
'7908132284349':(CC,'Creme corporal','Tododia'),
'7908371628713':(H,'Creme para mãos','Ekos'),
'7908132260534':(REF,'Pó compacto (refil)','Faces'),
'7909883261634':(OUT,'Protetor solar em bastão',''),
'7908132277341':(SB,'Sabonete em barra','Ekos'),
'7898506877263':(SB,'Sabonete em barra',''),
'7908240850528':(SB,'Sabonete em barra','Ekos'),
'5906983004897':(SB,'Sabonete em barra','Ekos'),
'4908242256444':(SB,'Sabonete em barra','Ekos'),
'7908132256544':(SB,'Sabonete em barra','Ekos'),
'7908132208437':(CAP,'Shampoo infantil','Mamãe e Bebê'),
'7899563258781':(CAP,'Shampoo','Plant'),
'7899563277294':(CC,'Cuidado corporal','Tododia'),
'2000000161105':(PF,'Colônia','Águas'),
'7891033834457':(H,'Loção desodorante hidratante','Babbaloo'),
'7891033491391':(H,'Hidratante corporal','Match'),
}
missing=[r['code'] for r in rows if r['code'] not in M]; assert not missing, missing
BR_PREFIX=('789','790')
os.makedirs('seed/images',exist_ok=True); os.makedirs('seed/thumbs',exist_ok=True)
UA={"User-Agent":"EssenceProCatalogBuilder/1.0 (offline catalog research)"}
out=[];imgs=0
for r in rows:
    cat,sub,line=M[r['code']]
    notes=[]
    countries=[c.split(':')[-1].replace('-',' ').title() for c in r['countries']]
    if countries: notes.append('Mercado do registro: '+', '.join(countries)+'.')
    code=r['code']; is_ean = r['gtin_valid'] and not r['internal']
    if r['internal']: notes.append('Código interno de loja (prefixo 2), não é EAN oficial.')
    elif is_ean and len(code)==13 and not code.startswith(BR_PREFIX) and not code.startswith(('50','505','0','1','3','4','6','8')):
        pass
    if is_ean and len(code)==13 and r['brand'] in ('Natura','O Boticário','Eudora') and not code.startswith('789'):
        notes.append('Prefixo GS1 incomum para esta marca; confirme o código na embalagem.')
    if code=='7899846012345': notes.append('Sequência numérica atípica; confirme o código na embalagem.')
    desc=' '.join(([r['generic'].strip().rstrip('.')+'.'] if r['generic'] else [])+notes)
    rec=dict(id_externo='obf:'+code,nome=r['name'],marca=r['brand'],linha=line,categoria=cat,subcategoria=sub,
        volume=r['quantity'],descricao=desc,ean=code if is_ean else '',referencia='' if is_ean else 'OBF-'+code,variante='',
        situacao='desconhecido',fonte='Open Beauty Facts (ODbL 1.0)',fonte_url=f'https://world.openbeautyfacts.org/product/{code}',
        atualizado_em=datetime.datetime.fromtimestamp(r['last_modified'] or 0,datetime.UTC).strftime('%Y-%m-%d'))
    if r['img']:
        try:
            with urllib.request.urlopen(urllib.request.Request(r['img'],headers=UA),timeout=60) as resp: data=resp.read()
            im=Image.open(io.BytesIO(data)).convert('RGB')
            im.thumbnail((480,480)); im.save(f'seed/images/{code}.webp','WEBP',quality=78,method=6)
            t=im.copy(); t.thumbnail((160,160)); t.save(f'seed/thumbs/{code}.webp','WEBP',quality=70,method=6)
            rec.update(imagem=f'assets/catalog/images/{code}.webp',miniatura=f'assets/catalog/thumbs/{code}.webp',imagem_url=r['img'],
                imagem_licenca='CC BY-SA 3.0',imagem_autoria='Colaboradores do Open Beauty Facts')
            imgs+=1
        except Exception as e: print('img fail',code,e)
        time.sleep(0.5)
    out.append(rec)
meta=dict(versao='2026.12.09-obf',gerado_em=datetime.date.today().isoformat(),fonte='Open Beauty Facts — https://world.openbeautyfacts.org',
  licenca_dados='Open Database License (ODbL) 1.0',licenca_imagens='Creative Commons BY-SA 3.0',total=len(out),imagens=imgs)
json.dump(dict(meta=meta,produtos=out),open('seed/seed_catalog.json','w'),ensure_ascii=False,indent=1)
import collections
print(collections.Counter(p['marca'] for p in out), imgs, collections.Counter(p['marca'] for p in out if p.get('imagem')))
