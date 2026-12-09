import json,re,io,base64,time,html,urllib.request,urllib.parse
from PIL import Image,ImageOps
UA={'User-Agent':'OntarioHuntFinder/1.0 (https://github.com/JuicyJimboSlice/Test)'}
def get(u):
    for i in range(6):
        try:return urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=60).read()
        except Exception as e:err=e;time.sleep(5*(i+1) if getattr(e,'code',0) in(429,503) else 1)
    raise err
P={'pheasant-cock': 'Ring-necked pheasant at LaCreek National Wildlife Refuge (51154177948)', 'pheasant-hen': 'Common pheasant (Phasianus colchicus) hen.', 'pheasant-young': 'Phasianus colchicus -Helsinki -juvenile male-8', 'pheasant-chick': 'Ring-neck pheasant chick (51199452597)'}
for k,p in P.items():
    try:
        u='https://commons.wikimedia.org/w/api.php?'+urllib.parse.urlencode(dict(action='query',format='json',generator='allpages',gapnamespace=6,gapprefix=p[0].upper()+p[1:],gaplimit=1,prop='imageinfo',iiprop='url|extmetadata|size',iiurlwidth=1280))
        q=list(json.loads(get(u))['query']['pages'].values())[0];i=q['imageinfo'][0];m=i['extmetadata'];c=lambda f:re.sub(r'\s+',' ',html.unescape(re.sub('<[^>]+>',' ',m.get(f,{}).get('value','')))).strip()
        im=ImageOps.exif_transpose(Image.open(io.BytesIO(get(i.get('thumburl') or i['url'])))).convert('RGB');im.thumbnail((1100,1100),Image.LANCZOS);b=io.BytesIO();im.save(b,'WEBP',quality=80)
        print('PIC',k,json.dumps(dict(t=q['title'],by=c('Artist')[:120],lic=c('LicenseShortName'),lurl=c('LicenseUrl'),url=i['descriptionurl'],desc=c('ImageDescription')[:200],cr=c('Credit')[:80])));print('B64',k,base64.b64encode(b.getvalue()).decode())
    except Exception as e:print('FAIL',k,repr(e))
    time.sleep(1)
