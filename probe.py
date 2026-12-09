import json,time,urllib.request,urllib.parse,gzip,base64
L='https://ws.lioservices.lrc.gov.on.ca/arcgis2/rest/services/LIO_OPEN_DATA/'
def osm(la,lo,R):
    q=f'(around:{R},{la},{lo})';Q=f'[out:json][timeout:55];(way["landuse"~"^(farmland|meadow|forest|residential|commercial|industrial)$"]{q};way["natural"~"^(wood|wetland|scrub|heath|grassland|water)$"]{q};relation["landuse"~"^(forest|farmland|meadow|residential)$"]{q};relation["natural"~"^(wood|wetland|scrub|water)$"]{q};);out geom qt;'
    for m in['https://maps.mail.ru/osm/tools/overpass/api/interpreter','https://overpass-api.de/api/interpreter','https://lz4.overpass-api.de/api/interpreter']:
        try:return json.loads(urllib.request.urlopen(urllib.request.Request(m,data=('data='+urllib.parse.quote(Q)).encode(),headers={'Content-Type':'application/x-www-form-urlencoded'}),timeout=70).read())['elements']
        except Exception as e:print('osmfail',m,e)
def lio(la,lo,R,p,f,where='1=1'):
    import math;dy=R/110540;dx=R/(111320*math.cos(math.radians(la)))
    u=L+p+'/query?'+urllib.parse.urlencode(dict(where=where,geometry=f'{lo-dx},{la-dy},{lo+dx},{la+dy}',geometryType='esriGeometryEnvelope',inSR=4326,outSR=4326,spatialRel='esriSpatialRelIntersects',outFields=f,returnGeometry='true',maxAllowableOffset=.0004,geometryPrecision=5,resultRecordCount=2000,f='json'))
    return json.loads(urllib.request.urlopen(u,timeout=60).read())
for n,la,lo in[('sudbury',46.55,-81.05),('farm',44.45,-80.2),('north',48.5,-81.3)]:
    d={'osm':osm(la,lo,8000),'wet':lio(la,lo,8000,'LIO_Open01/MapServer/15','OBJECTID'),'water':lio(la,lo,8000,'LIO_Open01/MapServer/25','OFFICIAL_NAME_LABEL','SYSTEM_CALCULATED_AREA>2000'),'wood':lio(la,lo,8000,'LIO_Open07/MapServer/29','OBJECTID'),'town':lio(la,lo,8000,'LIO_Open01/MapServer/35','OBJECTID')}
    print('SIZE',n,{k:(len(v) if isinstance(v,list) else len(v.get('features',[])) if v else None) for k,v in d.items()},{k:v.get('exceededTransferLimit') for k,v in d.items() if isinstance(v,dict)})
    print('DATA',n,base64.b64encode(gzip.compress(json.dumps(d).encode())).decode())
