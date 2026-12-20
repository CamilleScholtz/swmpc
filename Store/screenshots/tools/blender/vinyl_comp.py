
import bpy, math, random
CREAM=(0.93,0.91,0.86); AMBER=(0.9734,0.4508,0.0); INK=(0.012,0.011,0.010)
LABELS=[(0.93,0.91,0.86),(0.95,0.95,0.94),(0.92,0.70,0.62),(0.62,0.80,0.70),(0.60,0.74,0.88),(0.95,0.82,0.45),(0.72,0.68,0.84),(0.88,0.86,0.78)]
RINGS=[AMBER,INK,(0.55,0.12,0.05),(0.02,0.22,0.25),(0.9,0.9,0.88)]
# (g, v, y, s, rx, ry): g = position in slice units 0..5, v = -1..1 vertical, y = metres behind (+) / in front (-) of the focus plane
LAYOUT=[
 (1.00, 0.17, 0.13, 0.44, 80, 20),(3.00,-0.24, 0.14, 0.48, 98,-22),(2.03,-0.55, 0.17, 0.40, 105, 15),
 (4.02,-0.42, 0.15, 0.42, 75,-18),(0.02,-0.30, 0.18, 0.40, 100, 25),(4.97, 0.02, 0.16, 0.40, 82,-25),
 (1.02, 0.63, 0.80, 0.21, 70, 30),(2.94, 0.48, 0.50, 0.27, 110,-20),(4.06, 0.68, 0.95, 0.16, 85, 35),
 (0.00, 0.44, 0.75, 0.25, 100,-15),(5.00, 0.54, 0.60, 0.20, 78, 20),(2.04, 0.74, 1.10, 0.13, 60,-35),
 (0.03, 1.00, 2.4, 0.34, 90, 10),(1.90, 1.07, 2.8, 0.30, 70,-20),(3.06, 0.96, 2.2, 0.25, 100, 25),(4.90, 1.05, 2.7, 0.36, 75,-25),
 (0.55,-0.90, 1.8, 0.40, 95, 20),(2.50,-0.95, 2.0, 0.42, 80,-15),(3.50, 0.45, 2.2, 0.36, 100, 10),(1.50, 0.50, 1.9, 0.36, 75,-12),(4.50,-0.92, 1.7, 0.40, 88, 22),
 (0.95,-0.90,-0.06, 0.13, 78,-28),(2.06, 0.02,-0.06, 0.13, 102, 24),(4.93,-0.50,-0.07, 0.14, 84, 26),(3.02,0.02,-0.08,0.10,96,-20),
 (1.02,-1.12,-0.24, 0.20, 80,-15),(3.96,-1.12,-0.24, 0.20, 95, 12),
]
def vinyl_comp(scene_name, col_name, D0, HW, HH, k=1.0, seed=5):
    sc=bpy.data.scenes[scene_name]; srco=bpy.data.objects["Vinyl_src"]
    col=bpy.data.collections.get(col_name) or bpy.data.collections.new(col_name)
    if col.name not in sc.collection.children: sc.collection.children.link(col)
    for o in list(col.objects): bpy.data.objects.remove(o)
    rng=random.Random(seed)
    for i,(g,v,y,s,rx,ry) in enumerate(LAYOUT):
        if y>1.25:
            f0=(D0/k+y)/(D0/k); y2=1.0+(y-1.25)*0.15; s=s*((D0/k+y2)/(D0/k))/f0; y=y2
        if y>0.13:
            y3=0.13+(y-0.13)*0.36  # ycomp
            s=s*((D0/k+y3)/(D0/k+y)); y=y3
        y*=k; d=D0+y; f=d/D0; u=g/5*2-1
        o=bpy.data.objects.new(f"{col_name}.{i:02d}",srco.data); col.objects.link(o)
        o.location=(u*HW*f,y,v*HH*f); o.scale=(s*k,)*3
        if v>=0.9: o.visible_shadow=False
        o.rotation_euler=(math.radians(rx+rng.uniform(-22,22)),rng.uniform(0,6.28),math.radians(ry*1.6+rng.uniform(-18,18)))
        l=LABELS[(i*3)%len(LABELS)]; r=RINGS[(i*2+i//3)%len(RINGS)]; o["vinyl_col"]=INK; o["label_col"]=l; o["ring_col"]=r
    return len(LAYOUT)
