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

Q={'ph_cock': 'Phasianus colchicus male', 'ph_cock2': 'ring-necked pheasant rooster USFWS', 'ph_hen': 'Phasianus colchicus female', 'ph_hen2': 'pheasant hen', 'ph_young': 'Phasianus colchicus chick', 'ph_young2': 'Phasianus colchicus juvenile'}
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
