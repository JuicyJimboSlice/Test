import json,re,io,base64,time,urllib.request,urllib.parse
from PIL import Image,ImageDraw
UA={'User-Agent':'OntarioHuntFinder/1.0 (https://github.com/JuicyJimboSlice/Test)','Origin':'https://example.org'}
def get(u,t=40):
    for i in range(4):
        try:return urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=t).read()
        except Exception as e:
            err=e
            if getattr(e,'code',0) in(429,503):time.sleep(6*(i+1))
            else:time.sleep(1)
    raise err
L='https://ws.lioservices.lrc.gov.on.ca/arcgis2/rest/services/LIO_OPEN_DATA/'
for i in range(1,11):
    try:
        j=json.loads(get(f'{L}LIO_Open{i:02d}/MapServer?f=json'))
        print('LAY',i,j.get('supportsDynamicLayers'),[(l['id'],l['name']) for l in j['layers'] if re.search('crown|patent|public|federal|reserve|park|preserve|tenure|ownership|conservation|clupa|trail|access|first nation|indian',l['name'],re.I)])
    except Exception as e:print('LAY',i,e)
for f in('DESIGNATION_ENG','CATEGORY_ENG'):
    try:
        st=urllib.parse.quote(json.dumps([{'statisticType':'count','onStatisticField':'OBJECTID','outStatisticFieldName':'N'}]))
        print('VAL',get(f'{L}LIO_Open06/MapServer/5/query?where=1%3D1&outStatistics={st}&groupByFieldsForStatistics={f}&returnGeometry=false&f=json').decode()[:3000])
    except Exception as e:print('VAL',e)
Q={'deer_buck':'white-tailed deer buck antlers','deer_doe':'white-tailed deer doe female','deer_fawn':'white-tailed deer fawn spots','moose_bull':'bull moose antlers Alces','moose_cow':'cow moose female Alces','moose_calf':'moose calf Alces','bear_adult':'American black bear Ursus americanus adult male','bear_sow':'black bear sow with cubs Ursus americanus','bear_cub':'black bear cub Ursus americanus','turkey_tom':'wild turkey tom male Meleagris gallopavo beard','turkey_hen':'wild turkey hen female Meleagris gallopavo','turkey_poult':'wild turkey poults Meleagris gallopavo','coyote_adult':'coyote Canis latrans standing','coyote_pup':'coyote pup Canis latrans','wolf_adult':'eastern wolf OR gray wolf Canis lupus standing Algonquin','grouse_male':'ruffed grouse male display Bonasa umbellus','grouse_female':'ruffed grouse Bonasa umbellus hen','grouse_chick':'ruffed grouse chick Bonasa umbellus','spruce_male':'spruce grouse male Canachites canadensis','spruce_female':'spruce grouse female Canachites canadensis','hare_winter':'snowshoe hare winter white Lepus americanus','hare_summer':'snowshoe hare summer brown Lepus americanus','cottontail':'eastern cottontail Sylvilagus floridanus','hare_young':'leveret snowshoe hare OR young cottontail Sylvilagus floridanus','mallard_drake':'mallard drake male Anas platyrhynchos','mallard_hen':'mallard female hen Anas platyrhynchos','mallard_young':'mallard ducklings Anas platyrhynchos','wood_drake':'wood duck male Aix sponsa','wood_hen':'wood duck female Aix sponsa','goose_adult':'Canada goose Branta canadensis standing','goose_young':'Canada goose gosling Branta canadensis','snow_adult':'snow goose Anser caerulescens adult','snow_young':'snow goose juvenile Anser caerulescens immature'}
A='https://commons.wikimedia.org/w/api.php?'
for k,q in Q.items():
    try:
        u=A+urllib.parse.urlencode(dict(action='query',format='json',generator='search',gsrsearch=q+' filetype:bitmap',gsrnamespace=6,gsrlimit=16,prop='imageinfo',iiprop='url|extmetadata|size|mime',iiurlwidth=330))
        P=sorted(json.loads(get(u))['query']['pages'].values(),key=lambda p:p['index']);ok=[]
        for p in P:
            i=p['imageinfo'][0];m=i['extmetadata'];lic=m.get('LicenseShortName',{}).get('value','')
            if i['mime']!='image/jpeg' or i['width']<900 or not re.match(r'(public domain|cc0|cc by(-sa)? )',lic,re.I) or re.search('stuffed|taxiderm|skull|painting|illustration|audubon|museum',p['title'],re.I):continue
            ok.append((p,i,m,lic))
            if len(ok)==8:break
        S=Image.new('RGB',(8*200,215),'white');d=ImageDraw.Draw(S)
        for n,(p,i,m,lic) in enumerate(ok):
            im=Image.open(io.BytesIO(get(i['thumburl']))).convert('RGB');im.thumbnail((196,196));S.paste(im,(n*200,0));d.text((n*200+4,200),f'{n} {lic[:20]}',fill='black');time.sleep(.3)
            print('META',k,n,json.dumps(dict(t=p['title'],lic=lic,desc=re.sub('<[^>]+>','',m.get('ImageDescription',{}).get('value',''))[:160])))
        b=io.BytesIO();S.save(b,'JPEG',quality=72);print('IMG',k,base64.b64encode(b.getvalue()).decode())
    except Exception as e:print('ERRQ',k,e)
    time.sleep(.5)
