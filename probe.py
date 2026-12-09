import urllib.request,json
X,Y,Z=4503,5795,14
import math
def bb(z,x,y):
    n=2**z;R=6378137*math.pi;w=2*R/n;return f"{-R+x*w},{R-(y+1)*w},{-R+(x+1)*w},{R-y*w}"
U={
'lio_img_json':'https://ws.lioservices.lrc.gov.on.ca/arcgis2/rest/services/LIO_Imagery/Ontario_Imagery_Web_Map_Service/MapServer?f=json',
'lio_img_tile':f'https://ws.lioservices.lrc.gov.on.ca/arcgis2/rest/services/LIO_Imagery/Ontario_Imagery_Web_Map_Service/MapServer/tile/{Z}/{Y}/{X}',
'lio_img_tile18':f'https://ws.lioservices.lrc.gov.on.ca/arcgis2/rest/services/LIO_Imagery/Ontario_Imagery_Web_Map_Service/MapServer/tile/18/{Y*16}/{X*16}',
'esri_img':f'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{Z}/{Y}/{X}',
'esri_topo':f'https://server.arcgisonline.com/ArcGIS/rest/services/World_Topo_Map/MapServer/tile/{Z}/{Y}/{X}',
'esri_hill':f'https://server.arcgisonline.com/ArcGIS/rest/services/Elevation/World_Hillshade/MapServer/tile/{Z}/{Y}/{X}',
'otm':f'https://a.tile.opentopomap.org/{Z}/{X}/{Y}.png',
'toporama_cap':'https://maps.geogratis.gc.ca/wms/toporama_en?service=WMS&request=GetCapabilities&version=1.3.0',
'toporama_map':f'https://maps.geogratis.gc.ca/wms/toporama_en?service=WMS&request=GetMap&version=1.3.0&layers=WMS-Toporama&styles=&crs=EPSG:3857&bbox={bb(Z,X,Y)}&width=256&height=256&format=image/png',
'cbmt':'https://maps-cartes.services.geo.ca/server2_serveur2/rest/services/BaseMaps/CBMT_CBCT_GEOM_3857/MapServer?f=json',
'cbmt_tile':f'https://maps-cartes.services.geo.ca/server2_serveur2/rest/services/BaseMaps/CBMT_CBCT_GEOM_3857/MapServer/tile/{Z}/{Y}/{X}',
'eox':f'https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2020_3857/default/g/{Z}/{Y}/{X}.jpg',
'usgs_none':'https://example.com',
}
for k,u in U.items():
    try:
        r=urllib.request.urlopen(urllib.request.Request(u,headers={'Origin':'https://ontario-hunt-finder.workers.dev','User-Agent':'Mozilla/5.0 hunt-probe'}),timeout=40);b=r.read()
        info=''
        if k.endswith('json') or k=='cbmt':
            j=json.loads(b);ti=j.get('tileInfo') or {};info=f"lods={[l['level'] for l in ti.get('lods',[])][-3:]} copy={j.get('copyrightText','')[:200]!r} sr={j.get('spatialReference')}"
        if k=='toporama_cap':s=b.decode(errors='ignore');info=f"3857={'EPSG:3857' in s} layers={[x.split('</Name>')[0] for x in s.split('<Name>')[1:12]]} fees={s.split('<Fees>')[1][:80] if '<Fees>' in s else ''} access={s.split('<AccessConstraints>')[1][:120] if '<AccessConstraints>' in s else ''}"
        print('PROBE',k,r.status,r.headers.get('content-type'),len(b),'cors=',r.headers.get('access-control-allow-origin'),info)
    except Exception as e:print('PROBE',k,'FAIL',e)
