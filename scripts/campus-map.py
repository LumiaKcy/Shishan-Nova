"""Build local layers from OSM API map bbox 114.321,30.458,114.376,30.495
and car.hzau.edu.cn/api/routeStation/getAllStation. Run from repo root
with the XML and station JSON paths as arguments. No online tiles.
"""
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

root = ET.parse(sys.argv[1]).getroot()
nodes = {}
layers = {k: [] for k in ('green','water','sport','building','path','road','main')}
labels = {}
for e in root:
    tags = {t.get('k'): t.get('v') for t in e.findall('tag')}
    name = tags.get('name:zh') or tags.get('name', '')
    if e.tag == 'node':
        x,y = float(e.get('lon')),float(e.get('lat'))
        nodes[e.get('id')] = (x,y)
    elif e.tag == 'way':
        pts = [nodes[n.get('ref')] for n in e.findall('nd')]
        if len(pts)<2: continue
        xs,ys = zip(*pts)
        if max(xs)<114.322 or min(xs)>114.375 or max(ys)<30.459 or min(ys)>30.494: continue
        x,y = (min(xs)+max(xs))/2,(min(ys)+max(ys))/2
        road = tags.get('highway')
        if road and tags.get('tunnel')!='yes':
            k = 'path' if road in ('footway','steps','path','cycleway','track','pedestrian') else 'road' if road in ('service','living_street','unclassified','residential') else 'main'
        elif pts[0]!=pts[-1]: continue
        elif 'building' in tags: k='building'
        elif tags.get('natural')=='water' or tags.get('landuse') in ('reservoir','basin'): k='water'
        elif tags.get('leisure') in ('pitch','track','stadium'): k='sport'
        elif tags.get('natural') in ('wood','grassland','scrub') or tags.get('landuse') in ('grass','forest','meadow','farmland','orchard') or tags.get('leisure') in ('park','garden'): k='green'
        else: continue
        layers[k].append([round(v,6) for p in pts for v in p])
    else: continue
    if 114.325<x<114.37 and 30.462<y<30.49 and 2<=len(name)<=10 and tags.get('highway')!='bus_stop':
        if any(w in name for w in ('图书馆','校医院','体育馆','广场','教学楼','食堂','大门','博物馆','狮子山','运动场','行政楼','南湖','学院','实验楼','荟园','综合楼','操场','香樟路','梧桐路')):
            labels[name]=[x,y]
ways = {e.get('id'):e for e in root.findall('way')}
for e in root.findall('relation'):
    if not any(t.get('v') in ('南湖','野芷湖') for t in e.findall('tag')): continue
    parts = [[n.get('ref') for n in ways[m.get('ref')].findall('nd')]
             for m in e.findall('member') if m.get('role')=='outer']
    while parts:
        ring = parts.pop()
        while ring[0]!=ring[-1]:
            part = next(a for a in parts if ring[-1] in (a[0],a[-1]))
            parts.remove(part)
            if part[-1]==ring[-1]: part.reverse()
            ring.extend(part[1:])
        assert ring[0]==ring[-1]
        layers['water'].append([round(v,6) for i in ring for v in nodes[i]])
print({k:len(v) for k,v in layers.items()},list(labels)[:40])
data=dict(source='© OpenStreetMap contributors, ODbL 1.0 https://www.openstreetmap.org/copyright',layers=layers,labels=labels)
Path('assets/campus.json').write_text(json.dumps(data,ensure_ascii=False,separators=(',',':')))
routes=json.loads(Path(sys.argv[2]).read_text())['data']
with open('lib/services/bundled_stations.dart','w') as f:
    print('// School routeStation/getAllStation snapshot. No vehicle positions.\nconst bundledStations = [',file=f)
    for l in routes:
        row={k:l[k] for k in ['routeId','routeName']}
        row['routeStationVOS']=[{k:p[k] for k in ['stationName','longitude','latitude']} for p in l['routeStationVOS']]
        print(json.dumps(row,ensure_ascii=False)+',',file=f)
    print('];',file=f)
