import random
from PIL import Image, ImageDraw, ImageFont, ImageFilter
W,H=1220,2712; random.seed(7)
def font(s):
    for p in ["/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf","/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"]:
        try: return ImageFont.truetype(p,s)
        except: pass
    return ImageFont.load_default()
img=Image.new("RGB",(W,H),(2,6,4))
# radial glows
glow=Image.new("RGB",(W,H),0); g=ImageDraw.Draw(glow)
for (x,y,r,c) in [(610,1300,700,(0,120,60)),(150,400,450,(0,80,140)),(1100,2300,500,(120,0,140))]:
    g.ellipse([x-r,y-r,x+r,y+r],fill=c)
img=Image.blend(img,glow.filter(ImageFilter.GaussianBlur(260)),0.6)
# matrix rain layer
rain=Image.new("RGB",(W,H),0); d=ImageDraw.Draw(rain); f=font(26)
chars="01010110$#{}<>/=;ABCDEF0123456789"
for x in range(0,W,26):
    y0=random.randint(-H,H); L=random.randint(15,60)
    for i in range(L):
        y=y0+i*28
        if 0<=y<H:
            t=i/L; col=(int(180*t*t),int(60+195*t),int(40+80*t)) if i<L-1 else (220,255,230)
            d.text((x,y),random.choice(chars),font=f,fill=col)
img=Image.composite(img,img,Image.new("L",(W,H),0))
from PIL import ImageChops
img=ImageChops.add(img,rain.filter(ImageFilter.GaussianBlur(6)))
img=ImageChops.add(img,rain)
# terminal code panels
code=["root@davut-tek:~# ./geoscanner --deep","[+] Initializing kernel modules...","[+] Satellite link .......... OK","[+] Decrypting AES-256 stream","    0x7f3a 4c 9e 21 ff 00 af","[*] Bypassing firewall layer 3/7","[+] Access granted ✓","def scan(target):","    for port in range(1,65535):","        probe(target, port)","import geo.core as gc","gc.map(lat=39.92, lon=32.85)","while True:","    sys.inject(payload)","[!] TRACE DETECTED — rerouting","[+] Proxy chain: 7 nodes","SELECT * FROM signals;","git push --force origin main","[████████████░░░] 82%","sudo systemctl start nexus"]
def panel(x,y,w,lines,col):
    ov=Image.new("RGBA",(W,H),(0,0,0,0)); o=ImageDraw.Draw(ov)
    h=len(lines)*36+70
    o.rounded_rectangle([x,y,x+w,y+h],22,fill=(0,15,10,170),outline=col+(255,),width=3)
    for i,c in enumerate([(255,80,80),(255,200,60),(80,255,120)]): o.ellipse([x+20+i*34,y+18,x+42+i*34,y+40],fill=c+(255,))
    ff=font(25)
    for i,l in enumerate(lines): o.text((x+24,y+60+i*36),l,font=ff,fill=col+(255,))
    gl=ov.filter(ImageFilter.GaussianBlur(10))
    base=img.convert("RGBA"); base=Image.alpha_composite(base,gl); return Image.alpha_composite(base,ov).convert("RGB")
img=panel(60,420,700,random.sample(code,10),(0,255,140))
img=panel(470,1850,690,random.sample(code,9),(0,220,255))
img=panel(60,2300,640,random.sample(code,6),(255,60,220))
# central neon title + ring
ov=Image.new("RGBA",(W,H),(0,0,0,0)); o=ImageDraw.Draw(ov)
cx,cy=610,1400
for r,c in [(300,(0,255,170)),(250,(0,200,255)),(330,(255,0,200))]:
    o.ellipse([cx-r,cy-r,cx+r,cy+r],outline=c+(255,),width=5)
for a in range(0,360,15):
    import math; r1,r2=340,370
    o.line([cx+r1*math.cos(math.radians(a)),cy+r1*math.sin(math.radians(a)),cx+r2*math.cos(math.radians(a)),cy+r2*math.sin(math.radians(a))],fill=(0,255,170,255),width=4)
big=font(120); sm=font(44)
o.text((cx,cy-40),"ACCESS",font=big,anchor="mm",fill=(200,255,230,255))
o.text((cx,cy+80),"GRANTED",font=sm,anchor="mm",fill=(0,255,170,255))
o.text((cx,cy+150),"DAVUT TEKNOLOJİ",font=font(34),anchor="mm",fill=(0,200,255,255))
for b in (30,12): img=Image.alpha_composite(img.convert("RGBA"),ov.filter(ImageFilter.GaussianBlur(b)))
img=Image.alpha_composite(img,ov).convert("RGB")
# scanlines + light beams
ov=Image.new("RGBA",(W,H),(0,0,0,0)); o=ImageDraw.Draw(ov)
for y in range(0,H,4): o.line([0,y,W,y],fill=(0,0,0,45))
for _ in range(6):
    y=random.randint(0,H); o.rectangle([0,y,W,y+3],fill=(0,255,200,120))
img=Image.alpha_composite(img.convert("RGBA"),ov).convert("RGB")
img.save("poco_x6_pro_hacker_wallpaper.png")
