import json,re,unicodedata,sys
d=json.load(open('obf/raw.json'))
EXCLUDE_BRANDS=re.compile(r'siberica|natura pro|helvetia|helvetica|bisse|sapori|dieti|diététique|forte di|amica|bella|cosmos|natura oil|natura bio|natura femme|natura\'rt|allegro|benessence|es tonica|bio natura|monsavon|quasar|coca')
def norm(s): return unicodedata.normalize('NFKD',s or '').encode('ascii','ignore').decode().lower()
def brand_of(x):
    b=norm(x.get('brands')); n=norm(x.get('product_name') or x.get('product_name_pt'))
    if EXCLUDE_BRANDS.search(b) or EXCLUDE_BRANDS.search(n): return None
    if 'botic' in b: return 'O Boticário'
    if 'eudora' in b: return 'Eudora'
    if re.search(r'\bavon\b',b): return 'Avon'
    if re.search(r'\bnatura\b|tododia|kaiak|ekos',b): return 'Natura'
    if not b:
        if re.search(r'\bavon\b',n): return 'Avon'
        if re.search(r'^natura (ekos|tododia|todo el dia)|crema de manos natura',n): return 'Natura'
    return None
def gtin_ok(c):
    if not c.isdigit() or len(c) not in (8,12,13,14): return False
    ds=[int(ch) for ch in c[:-1]][::-1]
    s=sum(dg*(3 if i%2==0 else 1) for i,dg in enumerate(ds))
    return (10-s%10)%10==int(c[-1])
rows=[]
for x in d:
    br=brand_of(x)
    if not br: continue
    name=(x.get('product_name_pt') or x.get('product_name') or '').strip()
    if not name or norm(name) in ('avon','care','avon care','natura','eudora'): continue
    code=x['code']
    rows.append(dict(code=code,brand=br,brands_raw=x.get('brands'),name=name,quantity=(x.get('quantity') or '').strip() if x.get('quantity') not in (None,'None','1',code) else '',
        cats=(x.get('categories_tags') or [])[:6],countries=x.get('countries_tags') or [],img=x.get('image_front_url') or '',
        last_modified=x.get('last_modified_t'),gtin_valid=gtin_ok(code),internal=code.startswith('2'),generic=x.get('generic_name_pt') or x.get('generic_name') or ''))
rows.sort(key=lambda r:(r['brand'],r['name'].lower()))
json.dump(rows,open('obf/curated_stage1.json','w'),ensure_ascii=False,indent=1)
for r in rows: print(r['brand'][:6],r['code'],'V' if r['gtin_valid'] else 'X','I' if r['img'] else '-',r['name'][:60],'|',r['quantity'],'|',','.join(c.split(':')[-1] for c in r['cats'][:3]),'|',r['generic'][:30])
print(len(rows))
