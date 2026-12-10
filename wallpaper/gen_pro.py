import random, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
S=2; W,H=1220*S,2712*S; random.seed(42)
B="/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"; R="/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
F=lambda s,b=False: ImageFont.truetype(B if b else R,int(s*S))
def add(base,layer,blurs=(40,14,4)):
    out=base
    for b in blurs: out=ImageChops.add(out,layer.filter(ImageFilter.GaussianBlur(b*S)))
    return ImageChops.add(out,layer)
# background gradient
bg=Image.new("RGB",(W,H)); d=ImageDraw.Draw(bg)
for y in range(H):
    t=y/H; d.line([0,y,W,y],fill=(int(2+10*t),int(8+6*(1-t)),int(14+20*t)))
glow=Image.new("RGB",(W,H)); g=ImageDraw.Draw(glow)
for x,y,r,c in [(610,1360,620,(0,90,70)),(100,300,500,(0,50,110)),(1150,2500,560,(90,0,110))]:
    g.ellipse([(x-r)*S,(y-r)*S,(x+r)*S,(y+r)*S],fill=c)
img=ImageChops.add(bg,glow.filter(ImageFilter.GaussianBlur(220*S)))
# hex grid
L=Image.new("RGB",(W,H)); d=ImageDraw.Draw(L); r=38*S
for row in range(int(H/(r*1.5))+2):
    for col in range(int(W/(r*1.73))+2):
        cx=col*r*1.732+(row%2)*r*0.866; cy=row*r*1.5
        pts=[(cx+r*math.cos(math.radians(60*k+30)),cy+r*math.sin(math.radians(60*k+30))) for k in range(6)]
        dist=math.hypot(cx-610*S,cy-1360*S)/(1400*S); a=max(0,1-dist)
        d.polygon(pts,outline=(0,int(40*a)+6,int(36*a)+8))
img=ImageChops.add(img,L)
# code rain, 3 depth layers
chars="0123456789ABCDEF<>{}[]/*=+$#%&|"
for size,alpha,blur in [(18,0.35,2),(26,0.6,0),(36,1.0,0)]:
    L=Image.new("RGB",(W,H)); d=ImageDraw.Draw(L); f=F(size,size>30); step=int(size*1.05*S)
    for x in range(0,W,step*(3 if size>30 else 2)):
        if random.random()<0.35: continue
        y0=random.randint(-H//2,H); n=random.randint(10,40)
        for i in range(n):
            y=y0+i*int(size*1.15*S)
            if 0<=y<H:
                t=(i+1)/n; hd=i==n-1
                col=(230,255,240) if hd else (0,int(255*t),int(140*t))
                col=tuple(int(c*alpha) for c in col)
                d.text((x,y),random.choice(chars),font=f,fill=col)
    if blur: L=L.filter(ImageFilter.GaussianBlur(blur*S))
    img=add(img,L,(10,3))
# rgba helpers
def rgba(): return Image.new("RGBA",(W,H),(0,0,0,0))
def comp(base,ov,blurs=(18,6)):
    b=base.convert("RGBA")
    for bl in blurs: b=Image.alpha_composite(b,ov.filter(ImageFilter.GaussianBlur(bl*S)))
    return Image.alpha_composite(b,ov).convert("RGB")
P=lambda *v:[int(a*S) for a in v]
# terminal panels
def panel(base,x,y,w,title,lines,col):
    ov=rgba(); o=ImageDraw.Draw(ov); h=58+len(lines)*34+26
    sh=rgba(); ImageDraw.Draw(sh).rounded_rectangle(P(x,y,x+w,y+h),16*S,fill=(0,10,8,200))
    base=Image.alpha_composite(base.convert("RGBA"),sh).convert("RGB")
    o.rounded_rectangle(P(x,y,x+w,y+h),16*S,outline=col+(255,),width=2*S)
    o.line(P(x,y+44,x+w,y+44),fill=col+(110,),width=S)
    for i,c in enumerate([(255,95,87),(255,189,46),(40,200,64)]): o.ellipse(P(x+18+i*24,y+15,x+32+i*24,y+29),fill=c+(255,))
    o.text(P(x+w/2,y+22),title,font=F(17,True),anchor="mm",fill=col+(220,))
    for i,(l,c) in enumerate(lines):
        o.text(P(x+20,y+62+i*34),l,font=F(21),fill=(c or col)+(255,))
    o.rectangle(P(x+20,y+62+len(lines)*34,x+32,y+84+len(lines)*34),fill=col+(255,))
    return comp(base,ov,(14,4))
G=(0,255,160);C=(0,210,255);M=(255,60,210);Y=(255,210,70);Rd=(255,80,90)
img=panel(img,50,300,720,"root@davut-tek: ~/geoscanner",[
 ("$ ./geoscanner --deep --sat=7",None),("[ OK ] kernel modules loaded",G),("[ OK ] satellite uplink  38.4 Gb/s",G),
 ("[ .. ] decrypting AES-256-GCM",Y),("  0x7F3A 4C9E 21FF 00AF B7D2 91",C),("[WARN] trace detected -> reroute",Rd),
 ("[ OK ] proxy chain: 7 nodes",G),("$ geo.map(lat=39.92, lon=32.85)",None)],G)
img=panel(img,450,1960,720,"scanner.py",[
 ("def scan(target):",M),("    for port in range(1, 65536):",None),("        if probe(target, port):",None),
 ("            log.hit(port)",Y),("    return report(target)",None),("",None),(">>> scan('10.0.0.0/24')",G)],C)
# central HUD
ov=rgba(); o=ImageDraw.Draw(ov); cx,cy=610,1300
Z=1.18
def arc(r,a0,a1,c,w):
    r*=Z; o.arc(P(cx-r,cy-r,cx+r,cy+r),a0,a1,fill=c+(255,),width=int(w*S))
o.ellipse(P(cx-300,cy-300,cx+300,cy+300),fill=(0,12,10,150))
arc(330,0,360,M,3)
for k in range(0,360,40): arc(300,k,k+28,G,6)
arc(265,-200,40,C,4); arc(250,60,150,C,2)
for a in range(0,360,5):
    r1=(345 if a%30 else 335)*Z; ra=math.radians(a)
    o.line(P(cx+r1*math.cos(ra),cy+r1*math.sin(ra),cx+360*Z*math.cos(ra),cy+360*Z*math.sin(ra)),fill=G+(200,),width=2*S if a%30 else 3*S)
for a in (0,90,180,270):
    ra=math.radians(a); o.line(P(cx+440*math.cos(ra),cy+440*math.sin(ra),cx+490*math.cos(ra),cy+490*math.sin(ra)),fill=C+(255,),width=3*S)
o.text(P(cx,cy-250),"◢ ACCESS GRANTED ◣",font=F(24,True),anchor="mm",fill=M+(240,))
o.text(P(cx,cy-75),"DAVUT",font=F(175,True),anchor="mm",fill=(235,255,245,255))
o.line(P(cx-250,cy+30,cx+250,cy+30),fill=G+(230,),width=3*S)
o.text(P(cx,cy+100),"TEKNOLOJİ",font=F(92,True),anchor="mm",fill=C+(255,))
o.text(P(cx,cy+185),"CYBER • SECURITY • GEO-SCAN",font=F(22,True),anchor="mm",fill=G+(230,))
img=comp(img,ov,(40,14,4))
# side stats + bottom bars
ov=rgba(); o=ImageDraw.Draw(ov)
for i,(k,v,c) in enumerate([("CPU","87%",G),("NET","38.4G",C),("ENC","AES256",M),("NODES","7/7",Y)]):
    y=1760+i*44; o.text(P(60,y),f"{k:<6}{v}",font=F(20,True),fill=c+(255,))
    w=random.randint(80,200); o.rectangle(P(60,y+28,60+w,y+32),fill=c+(220,))
by=2450
for i in range(56):
    h=random.randint(10,110); o.rectangle(P(60+i*19,by+120-h,72+i*19,by+120),fill=(G if i%7 else M)+(200,))
o.line(P(60,by+128,1160,by+128),fill=C+(200,),width=2*S)
o.text(P(60,by+145),"UPLINK // 39.9208°N 32.8541°E // SIGNAL LOCKED",font=F(18),fill=C+(230,))
img=comp(img,ov,(12,3))
# scanlines, vignette, chromatic beams
ov=rgba(); o=ImageDraw.Draw(ov)
for y in range(0,H,3*S): o.line([0,y,W,y],fill=(0,0,0,40),width=S)
for _ in range(4):
    y=random.randint(0,H); o.rectangle([0,y,W,y+2*S],fill=(0,255,210,90))
img=Image.alpha_composite(img.convert("RGBA"),ov).convert("RGB")
v=Image.new("L",(W,H),0); ImageDraw.Draw(v).ellipse([-W*0.35,-H*0.15,W*1.35,H*1.15],fill=255)
v=v.filter(ImageFilter.GaussianBlur(250*S))
img=Image.composite(img,Image.new("RGB",(W,H)),v)
img.resize((1220,2712),Image.LANCZOS).save("poco_x6_pro_hacker_wallpaper_PRO.png",optimize=True)
