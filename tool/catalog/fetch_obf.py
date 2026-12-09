import json, urllib.request, urllib.parse, time, sys
FIELDS="code,product_name,product_name_pt,generic_name,generic_name_pt,brands,brands_tags,quantity,categories,categories_tags,categories_hierarchy,labels,image_front_url,image_url,selected_images,images,last_modified_t,countries_tags,states_tags,lang,link"
UA={"User-Agent":"EssenceProCatalogBuilder/1.0 (offline catalog research)"}
def get(url):
    for i in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url,headers=UA),timeout=90) as r: return json.load(r)
        except Exception as e:
            print("retry",e,file=sys.stderr); time.sleep(3*(i+1))
    return {}
out={}
def collect(params):
    page=1
    while True:
        p=dict(params,json=1,page_size=100,page=page,fields=FIELDS)
        d=get("https://world.openbeautyfacts.org/cgi/search.pl?"+urllib.parse.urlencode(p))
        prods=d.get("products",[])
        for x in prods: out[x["code"]]=x
        print(params,page,len(prods),d.get("count"),file=sys.stderr)
        if len(prods)<100: break
        page+=1; time.sleep(1)
for q in ["natura","boticario","boticário","o boticario","eudora","avon","natura ekos","natura tododia","natura chronos","natura una","natura essencial","natura kaiak","egeo","malbec","lily boticario","nativa spa","cuide-se bem","quasar","floratta","avon far away","avon renew","avon care","avon musk","avon 300 km","eudora siàge","siage","eudora instance","kaiak","humor natura","mamae e bebe natura","natura faces","natura plant"]:
    collect({"search_terms":q})
for tag in ["natura","o-boticario","boticario","eudora","avon","natura-ekos","natura-cosmeticos"]:
    collect({"tagtype_0":"brands","tag_contains_0":"contains","tag_0":tag})
json.dump(list(out.values()),open("obf/raw.json","w"),ensure_ascii=False)
print(len(out))
