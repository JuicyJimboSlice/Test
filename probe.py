import json,time,urllib.request,urllib.parse
Q='[out:json][timeout:40];(way["landuse"~"^(farmland|meadow|residential|commercial|industrial|forest)$"](around:{R},46.55,-81.05);way["natural"~"^(wood|wetland|scrub|heath|grassland|water)$"](around:{R},46.55,-81.05);relation["landuse"~"^(forest|farmland|meadow|residential)$"](around:{R},46.55,-81.05);relation["natural"~"^(wood|wetland|scrub|water)$"](around:{R},46.55,-81.05););out geom qt;'
M=['https://overpass-api.de/api/interpreter','https://lz4.overpass-api.de/api/interpreter','https://z.overpass-api.de/api/interpreter','https://overpass.kumi.systems/api/interpreter','https://maps.mail.ru/osm/tools/overpass/api/interpreter','https://overpass.private.coffee/api/interpreter','https://overpass.osm.jp/api/interpreter']
for R in(8000,15000):
  for m in M:
    t=time.time()
    try:
        r=urllib.request.urlopen(urllib.request.Request(m,data=('data='+urllib.parse.quote(Q.format(R=R))).encode(),headers={'Content-Type':'application/x-www-form-urlencoded','Origin':'https://example.org','User-Agent':'Mozilla/5.0 (iPhone)'}),timeout=70);b=r.read();h=dict(r.headers)
        try:j=json.loads(b);n=len(j['elements']);rem=j.get('remark','')[:80]
        except Exception:n='notjson';rem=b[:80]
        print(R,m.split('/')[2],r.status,round(time.time()-t,1),'s',len(b)//1024,'KB',n,h.get('Access-Control-Allow-Origin'),rem)
    except Exception as e:print(R,m.split('/')[2],'FAIL',round(time.time()-t,1),repr(e)[:90])
