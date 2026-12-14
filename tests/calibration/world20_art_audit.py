#!/usr/bin/env python3
"""Read-only W01–20 exact canonical artwork inventory and lightweight footprint gate."""
import argparse, csv, hashlib, json, math, re
from pathlib import Path, PurePosixPath
from collections import Counter, defaultdict
from PIL import Image
def sha(data): return hashlib.sha256(data).hexdigest()
def sha_file(p): return sha(p.read_bytes())
def valid_path(root,p):
 q=root/PurePosixPath(p)
 return not Path(p).is_absolute() and '..' not in PurePosixPath(p).parts and q.resolve().is_relative_to(root.resolve()) and q.is_file() and not q.is_symlink()
def rgba_alpha(im):return im.convert('RGBA').getchannel('A')
def bounds(im):return rgba_alpha(im).point(lambda a:255 if a>=128 else 0).getbbox()
def main():
 ap=argparse.ArgumentParser();ap.add_argument('checkout',type=Path);ap.add_argument('--out',required=True,type=Path);ap.add_argument('--through',type=int,default=20,choices=range(1,21));a=ap.parse_args()
 root=a.checkout.resolve(); out=a.out; out.mkdir(parents=True,exist_ok=True)
 read=lambda s:json.loads((root/s).read_text())
 specs=read('data/worlds/campaign.json')['worlds'];items=read('data/items/catalogue.json')['items']; stages=read('data/buildings/campaign.json')['buildings']; stages={r['id']:r for r in stages}; encounters=read('data/enemies/encounters.json')['bosses']; bosses={r['id']:r for r in encounters}
 manifest_file='calibration/manifest.json';layout_file='data/worlds/art_layouts.json'
 manifest=read(manifest_file)['records']; layouts=read(layout_file)['worlds']; data=Path(root/'calibration/runtime')
 world_set={f'world_{n:02d}' for n in range(1,a.through+1)}
 canon={w['id']:w for w in specs if w['id'] in world_set}
 errors=[];warnings=[];by_id={};paths_to_id={};rows=[];rects={};dim={}
 def hard(message): errors.append(message)
 def warn(message): warnings.append(message)
 for r in manifest:
  k=r.get('id'); p=r.get('path')
  if k in by_id:hard(f'duplicate id {k}')
  if p in paths_to_id:hard(f'colliding runtime path {p} for {k} and {paths_to_id[p]}')
  by_id[k]=r;paths_to_id[p]=k
 expected=[]
 def add(w,kind,i,p):expected.append((w,kind,i,p))
 for wid in sorted(canon):
  c=canon[wid]; n=int(wid[-2:])
  add(wid,'background',wid+'/background',wid+'/bg.webp')
  add(wid,'terrain',wid+'/terrain',wid+'/terrain.png')
  add(wid,'map',wid+'/map',wid+'/map.png')
  ids=c['building_ids']
  if len(ids)!=5 or len(set(ids))!=5:hard(f'{wid}: expected distinct five building IDs')
  for b in ids:
   if b not in stages or stages[b]['world_id']!=wid or len(stages[b]['placeholder_keys'])!=5:hard(f'{wid}: {b} invalid stage map')
   else:
    for j,ph in enumerate(stages[b]['placeholder_keys'],1):
     k=ph.removeprefix('placeholder/')
     if k != f'{b}/stage_{j}':hard(f'{wid}: unexpected stage key {k}')
     add(wid,'building',k,f'{wid}/{b}/s{j:02}.png')
  motifs=c.get('themed_symbol_ids',[])
  if len(set(motifs))!=3:hard(f'{wid}: expected 3 distinct world motifs')
  for sym in motifs:add(wid,'themed_symbol',sym,f'{wid}/{sym}.png')
  eid=c['enemy_id'];add(wid,'enemy',eid,f'{wid}/enemy.png')
  expected_cards=[f'card_{n:02}_{c:02}' for c in range(1,7)]
  actual_cards={k for k,v in items.items() if v.get('world_id')==wid and v.get('type')=='card'}
  if set(expected_cards)!=actual_cards:hard(f'{wid}: expected exact six canonical collection card IDs')
  for k in expected_cards:add(wid,'card',k,f'items/{k}.png')
  if n%5==0:
   bid=f'boss_{n//5:02}'
   if c.get('boss_id')!=bid or bosses.get(bid,{}).get('world_id')!=wid:hard(f'{wid}: wrong/missing exact boss definition {bid}')
   for role in ['portrait','full_body']:add(wid,'boss',f'{bid}/{role}',f'{wid}/{bid}/{role}.png')
  elif c.get('boss_id'):hard(f'{wid}: unexpected boss')
 duplicate_art=defaultdict(list)
 for wid,kind,k,expected_rel in expected:
  errors_at_start=len(errors)
  rec=by_id.get(k); fallback=False
  if not rec and kind=='map' and int(wid[-2:])>=6:
   rel=f'assets/ui/world-emblems/{wid}.png';p=root/rel;fallback=True
   if not valid_path(root,rel):hard(f'{k}: missing exact map fallback {rel}')
  elif not rec:
   hard(f'{k}: missing reviewed manifest record');rows.append(dict(world=wid,kind=kind,id=k,path=expected_rel,status='MISSING',width=None,height=None,bytes=None,sha256=''));continue
  else:
   rel=rec.get('path','');p=data/rel
   if rec.get('status')!='REVIEWED':hard(f'{k}: unreviewed manifest record')
   accepted_types={kind}
   if kind=="boss":accepted_types.add("boss_portrait" if k.endswith("/portrait") else "boss_fullbody")
   if rec.get("type") not in accepted_types:hard(f'{k}: actual type {rec.get("type")} expected {sorted(accepted_types)}')
   if rel!=expected_rel:hard(f'{k}: expected path {expected_rel} not {rel}')
   if not valid_path(data,rel):hard(f'{k}: invalid/missing safe path {rel}')
  size=[]; digest=''; pixel_sig=''; byt=0
  try:
   byt=p.stat().st_size;digest=sha_file(p)
   with Image.open(p) as im:
    im.load(); size=list(im.size); dim[k]=size; rects[k]=bounds(im); mode=im.mode; pixel_sig=sha(str(size).encode()+im.convert("RGBA").tobytes())
    if not fallback:
     declared=rec.get('runtime',{})
     if declared.get('px')!=size or declared.get('sha256')!=digest or declared.get('bytes')!=byt:hard(f'{k}: runtime dimensions/hash/byte count mismatch')
     if rec.get('alpha') != (mode=='RGBA'):hard(f'{k}: alpha declaration mismatch ({mode})')
    if kind=='building':
     bb=rects[k]
     if size!=[384,384] or mode!='RGBA' or not bb or bb[3]<355 or bb[3]>383:hard(f'{k}: stage canvas or sole anchor invalid {size}/{bb}')
     al=rgba_alpha(im)
     if any(al.crop(b).getbbox() for b in [(0,0,384,1),(0,383,384,384),(0,0,1,384),(383,0,384,384)]):hard(f'{k}: transparent canvas edge occupied')
    elif kind=='card' and (size!=[256,384] or mode!='RGB'):hard(f'{k}: card runtime expected opaque 256×384')
    elif kind in ['terrain','themed_symbol','boss','map'] and (mode!='RGBA' or rects[k] is None):hard(f'{k}: expected nonempty transparent art')
    elif kind=='enemy' and (mode not in ['RGB','RGBA'] or rects[k] is None):hard(f'{k}: invalid enemy portrait format or empty alpha')
    elif kind=='background' and (mode!='RGB' or size[0]<600 or size[1]<1000 or size[0]>=size[1]):hard(f'{k}: expected opaque full portrait background')
    if kind not in ['background','card'] and mode=='RGBA':
     aa=rgba_alpha(im); lo,hi=aa.getextrema()
     if lo==hi: hard(f'{k}: degenerate alpha footprint')
  except Exception as e:hard(f'{k}: cannot decode exact texture: {type(e).__name__}: {e}')
  if pixel_sig:duplicate_art[pixel_sig].append(k)
  rows.append(dict(world=wid,kind=kind,id=k,path=rel,status=('FAIL' if len(errors)>errors_at_start else 'MAP_FALLBACK' if fallback else 'REVIEWED'),width=size[0] if size else None,height=size[1] if size else None,bytes=byt,sha256=digest))
 for v in duplicate_art.values():
  if len(v)>1:hard('identical decoded pixels reused as distinct canonical keys: '+', '.join(v))
 def unit(x,m=1):return type(x) in (float,int) and math.isfinite(x) and 0<=x<=m
 for wid,c in sorted(canon.items()):
  layout=layouts.get(wid,{})
  slots=layout.get('slots',[]); order=layout.get('draw_order',[])
  if len(slots)!=5 or sorted(str(x) for x in order)!=['0','1','2','3','4']:
   hard(f'{wid}: invalid layout slot/draw order'); continue
  if not all(isinstance(s,list) and len(s)==3 and all(unit(x) for x in s) and .04<=s[2]<=.40 and s[2]/2<=s[0]<=1-s[2]/2 and s[1]>=.14 for s in slots):
   hard(f'{wid}: invalid plot anchors');continue
  if len(set((s[0],s[1]) for s in slots))!=5:hard(f'{wid}: plot anchors are not unique')
  band=layout.get('backdrop_band')
  if band is not None and (len(band)!=2 or any(not unit(x) for x in band) or band[1]<=.05 or sum(band)>1):hard(f'{wid}: invalid portrait crop band')
  if wid+'/terrain' not in dim:continue
  try:
   p=data/by_id[wid+'/terrain']['path']; tex=rgba_alpha(Image.open(p))
   for i,(u,v,z) in enumerate(slots):
    sole=tex.getpixel((round((tex.width-1)*u),round((tex.height-1)*v)))
    if sole<128:hard(f'{wid}: plot {i+1} sole outside terrain alpha')
    b=c['building_ids'][i]
    bs=[rects.get(f'{b}/stage_{s}') for s in range(1,6)]
    if not all(bs):continue
    if max(bb[3] for bb in bs)-min(bb[3] for bb in bs)>5:hard(f'{b}: inconsistent ground anchor across stages')
    for board_w in (570,650,745):
     # Current board component: art area 91% width, 71% height, x=.045,y=.24; center fitted.
     board_h=350; rw=.91*board_w;rh=.71*board_h
     mul=min(rw/tex.width,rh/tex.height); tw=tex.width*mul; th=tex.height*mul
     lx=0.045*board_w+(rw-tw)/2; ly=.24*board_h+(rh-th)/2
     width=tw*z;bx=lx+tw*u-width*.5;by=ly+th*v-width
     for stage,bb in enumerate(bs,1):
      if bx+bb[0]*width/384 < -1 or by+bb[1]*width/384 < -1 or bx+bb[2]*width/384 > board_w+1 or by+bb[3]*width/384 > board_h+1:
       warn(f'{b} stage {stage}: nonempty art exceeds analytical {board_w}x350 board; check Godot rendered state')
  except Exception as e:hard(f'{wid}: cannot verify plot alpha/shape: {e}')
 per={}
 for wid in sorted(canon):
  items_here=[i for i in rows if i['world']==wid]
  per[wid]={'name':canon[wid]['name'],'required':len(items_here),'authored_verified':sum(i['status']=='REVIEWED' for i in items_here),'fallback_maps':sum(i['status']=='MAP_FALLBACK' for i in items_here),'failed_or_missing':sum(i['status'] not in ['REVIEWED','MAP_FALLBACK'] for i in items_here)}
 indexes={f:sha_file(root/f) for f in [manifest_file,layout_file,'data/worlds/campaign.json','data/buildings/campaign.json','data/items/catalogue.json','data/enemies/encounters.json']}
 status='FAIL' if errors else 'PASS'
 summary=dict(status=status,scope=f'Worlds 1–{a.through} core logical artwork (not optional audio/machine trim)',inventory_total=len(expected),totals=dict(Counter(i['status'] for i in rows)),catalogue_and_manifest_hashes=indexes,by_world=per,runtime_file_bytes=sum(i['bytes'] or 0 for i in rows),errors=errors,warnings=warnings,limitations=['Map fallback counts reported separately','Footprint is analytical/sampled alpha, not a substitute for rendered five-stage/clearing QA','Not a package/device test; no silent placeholders'])
 (out/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
 with (out/'inventory.csv').open('w') as f:
  writer=csv.DictWriter(f,fieldnames=['world','kind','id','path','status','width','height','bytes','sha256']);writer.writeheader();writer.writerows(rows)
 print(status,summary['inventory_total'],summary['totals'],'errors',len(errors),'warnings',len(warnings))
 for e in errors[:40]:print('ERROR',e)
 for e in warnings[:20]:print('WARNING',e)
 return bool(errors)
if __name__=='__main__': raise SystemExit(main())
