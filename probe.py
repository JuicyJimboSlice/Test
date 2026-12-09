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

import math
def t(la,lo,z):n=2**z;return int((lo+180)/360*n),int((1-math.asinh(math.tan(math.radians(la)))/math.pi)/2*n)
EM=20037508.342789
def sym(c,a,o):return {'type':'simple','symbol':{'type':'esriSFS','style':'esriSFSSolid','color':c+[a],'outline':{'type':'esriSLS','style':'esriSLSSolid','color':c+[o],'width':1}}}
def dyn(l):return json.dumps([{'id':900+i,'source':{'type':'mapLayer','mapLayerId':i},'drawingInfo':{'renderer':sym(c,a,255),'showLabels':False}} for i,c,a in l],separators=(',',':'))
G={'crown':('LIO_Open08',dyn([(34,[46,140,60],95),(32,[46,140,60],95)])),'park':('LIO_Open03',dyn([(4,[232,150,0],95),(2,[0,140,150],95),(10,[200,30,30],95),(12,[120,70,170],95)])),'cgp':('LIO_Open05',dyn([(7,[200,30,30],110)]))}
for nm,la,lo in(('sud',46.75,-81.3),('hali',45.05,-78.5),('kill',46.05,-81.4)):
  for z in(9,11,13):
    x,y=t(la,lo,z);W=Image.open(io.BytesIO(get(f'https://ws.lioservices.lrc.gov.on.ca/arcgis1/rest/services/LIO_Cartographic/LIO_Topographic/MapServer/tile/{z}/{y}/{x}'))).convert('RGBA');s=2*EM/2**z
    for k,(sv,d) in G.items():
        u=f'{L}{sv}/MapServer/export?'+urllib.parse.urlencode(dict(f='image',format='png32',transparent='true',size='256,256',bboxSR=3857,imageSR=3857,bbox=','.join(f'{v:.2f}' for v in(x*s-EM,EM-(y+1)*s,(x+1)*s-EM,EM-y*s)),dynamicLayers=d))
        try:
            q=time.time();b=get(u,60);im=Image.open(io.BytesIO(b)).convert('RGBA');W.alpha_composite(im);print('DYN',nm,z,k,len(b),round(time.time()-q,1),'url',len(u),im.getextrema()[3])
        except Exception as e:print('DYN',nm,z,k,'ERR',e,b[:200] if 'b' in dir() else '')
    o=io.BytesIO();W.convert('RGB').save(o,'JPEG',quality=85);print('MAP',nm+str(z),base64.b64encode(o.getvalue()).decode())
for sv,i in(('LIO_Open08',34),('LIO_Open08',32),('LIO_Open03',4),('LIO_Open03',2),('LIO_Open03',10),('LIO_Open03',12),('LIO_Open05',7)):
    j=json.loads(get(f'{L}{sv}/MapServer/{i}?f=json'));print('FLD',sv,i,j['name'],j.get('minScale'),j.get('maxScale'),[f['name'] for f in j['fields']])
    g='geometry=-81.6,46,-80.9,46.9&geometryType=esriGeometryEnvelope&inSR=4326&spatialRel=esriSpatialRelIntersects&outFields=*&returnGeometry=false&resultRecordCount=2&f=json'
    print('SMP',get(f'{L}{sv}/MapServer/{i}/query?{g}').decode()[-900:])
Q={'deer_buck': 'white-tailed buck USFWS', 'deer_buck2': 'Odocoileus virginianus male antlers autumn', 'bear_adult': 'American black bear adult walking', 'bear_adult2': 'Ursus americanus Canada', 'turkey_tom': 'wild turkey strutting gobbler', 'turkey_tom2': 'eastern wild turkey male', 'turkey_hen': 'wild turkey hen', 'turkey_hen2': 'female wild turkey', 'turkey_poult': 'wild turkey poults hen', 'wolf': 'eastern wolf Canis lycaon', 'wolf2': 'gray wolf Canis lupus USFWS', 'grouse_male': 'ruffed grouse drumming log', 'grouse_male2': 'ruffed grouse male', 'hare_winter': 'snowshoe hare white coat', 'hare_winter2': 'Lepus americanus winter', 'hare_summer': 'snowshoe hare', 'button': 'white-tailed deer button buck', 'moose_bull': 'bull moose USFWS autumn'}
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
