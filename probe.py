import urllib.request,json
la=','.join(f'{46.5+i*0.001:.5f}' for i in range(100));lo=','.join(f'{-81.0+i*0.001:.5f}' for i in range(100))
r=urllib.request.urlopen(urllib.request.Request('https://api.open-meteo.com/v1/elevation?latitude='+la+'&longitude='+lo,headers={'Origin':'https://x.workers.dev'}),timeout=30)
j=json.loads(r.read());print('PROBE',r.status,r.headers.get('access-control-allow-origin'),len(j['elevation']),j['elevation'][:5])
