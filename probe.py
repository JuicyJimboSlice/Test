import json,re,urllib.request,subprocess,sys
subprocess.run([sys.executable,'-m','pip','install','-q','shapely'],check=True)
from shapely.geometry import Polygon,Point
from shapely.ops import unary_union
try:from shapely import maximum_inscribed_circle as mic
except ImportError:mic=None
from shapely import affinity
import math
u='https://ws.lioservices.lrc.gov.on.ca/arcgis2/rest/services/LIO_OPEN_DATA/LIO_Open05/MapServer/5/query?where=1%3D1&outFields=OFFICIAL_NAME&returnGeometry=true&outSR=4326&maxAllowableOffset=0.003&geometryPrecision=4&f=json'
j=json.load(urllib.request.urlopen(u,timeout=120));print('N',len(j['features']),j.get('exceededTransferLimit'));D={}
for f in j['features']:
    n=f['attributes']['OFFICIAL_NAME'];g=None
    for r in f['geometry']['rings']:
        if len(r)<4:continue
        p=Polygon(r).buffer(0);g=p if g is None else g.symmetric_difference(p)
    D.setdefault(n,[]).append(g)
from shapely.geometry import shape
W=json.load(urllib.request.urlopen('https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_lakes.geojson',timeout=120))
G=unary_union([shape(f['geometry']).buffer(0) for f in W['features'] if re.search('Superior|Huron|Erie|Ontario|Michigan|Georgian|Clair|Nipigon|Simcoe|Nipissing|Woods|Seul|Rainy',str(f['properties'].get('name')))]);print('LAKES',G.bounds)
o=[]
for n,gs in D.items():
    g0=unary_union(gs);g=g0.difference(G);g=g if g.area>g0.area*.004 else g0
    if g is g0 and g0.intersects(G):print('KEPT',n)
    b=max(getattr(g,'geoms',[g]),key=lambda q:q.area);k=math.cos(math.radians(b.centroid.y));s=affinity.scale(b,k,1,origin=(0,0))
    c=mic(s,tolerance=.005).coords[0] if mic else s.representative_point().coords[0];p=Point(c[0]/k,c[1]);assert b.contains(p),n
    o.append([n,round(p.y,3),round(p.x,3)])
o.sort(key=lambda x:(int(re.match(r'\d+',x[0])[0]),x[0]));print('WMU '+json.dumps(o,separators=(',',':')))
