
import bpy, math, random
CREAM=(0.913,0.863,0.776); AMBER=(0.9734,0.4508,0.0); INK=(0.012,0.011,0.010)
LABELS=[(AMBER,CREAM),(CREAM,AMBER),(AMBER,INK),(CREAM,INK)]
def vinyl_field(scene_name, col_name, D0, HW, HH, seed, n_bg=30, scale=0.6, heroes=(), fgs=(), ymin=0.45, ymax=2.2, sep=0.55, aspect=None, vtop=None):
    sc=bpy.data.scenes[scene_name]; src=bpy.data.objects["Vinyl_src"]
    col=bpy.data.collections.get(col_name) or bpy.data.collections.new(col_name)
    if col.name not in sc.collection.children: sc.collection.children.link(col)
    for o in list(col.objects): bpy.data.objects.remove(o)
    rng=random.Random(seed); aspect=aspect or HW/HH
    def put(name,u,v,d,s,rx,ry,rz,lab=None):
        o=bpy.data.objects.new(name,src.data); col.objects.link(o)
        f=d/D0; o.location=(u*HW*f,d-D0,v*HH*f); o.scale=(s,)*3
        o.rotation_euler=(math.radians(rx),math.radians(ry),rz)
        l,r=lab or rng.choice(LABELS); o["vinyl_col"]=INK; o["label_col"]=l; o["ring_col"]=r
        return o
    placed=[]; k=0; tries=0
    for h in heroes: placed.append((h[0],h[1]))
    while k<n_bg and tries<20000:
        tries+=1
        y=ymin+(ymax-ymin)*rng.random()**2.2; u=rng.uniform(-1.04,1.04); v=rng.uniform(-1.0,1.0)
        if vtop is not None:
            rv=0.15*scale/(HH*(D0+y)/D0)
            if v+rv*1.15>vtop: continue
        if not all(math.hypot((u-pu)*aspect,v-pv)>sep for pu,pv in placed): continue
        placed.append((u,v))
        put(f"{col_name}.bg{k:02d}",u,v,D0+y,scale,rng.uniform(35,120),rng.uniform(-45,45),rng.uniform(0,6.28)); k+=1
    for i,h in enumerate(heroes):
        u,v,d,s,rx,ry,rz,lab=h; put(f"{col_name}.hero{i}",u,v,d,s,rx,ry,rz,lab)
    for i,h in enumerate(fgs):
        u,v,d,s,rx,ry,rz,lab=h; put(f"{col_name}.fg{i}",u,v,d,s,rx,ry,rz,lab)
    return k
