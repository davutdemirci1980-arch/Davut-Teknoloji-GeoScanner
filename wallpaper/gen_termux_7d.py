from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
S=2; W,H=1220*S,2712*S
MB="/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"; MR="/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"; SB="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
F=lambda s,b=False,p=None: ImageFont.truetype(p or (MB if b else MR),int(s*S))
P=lambda *v:[int(a*S) for a in v]
WH=(225,230,225);G=(70,230,90);Y=(255,220,40);R=(240,50,50);C=(60,210,230);M=(255,90,200)
ov=Image.new("RGBA",(W,H),(0,0,0,0)); o=ImageDraw.Draw(ov)
def t(x,y,s,c=WH,sz=21,b=False,**k): o.text(P(x,y),s,font=F(sz,b),fill=c+(255,),**k)
def segs(x,y,parts,sz=21,b=False):
    f=F(sz,b)
    for s,c in parts:
        o.text(P(x,y),s,font=f,fill=c+(255,)); x+=f.getlength(s)/S
def box(x0,y0,x1,y1,c,title=None):
    for k in range(10,0,-2): o.rounded_rectangle(P(x0+k,y0+k,x1+k,y1+k),12*S,outline=tuple(int(v*(0.25+0.03*(10-k))) for v in c)+(255,),width=2*S)
    o.rounded_rectangle(P(x0,y0,x1,y1),12*S,fill=(4,8,18,175),outline=c+(255,),width=3*S)
    if title:
        f=F(21,True); w=f.getlength(title)/S
        o.rectangle(P(x0+20,y0-14,x0+34+w,y0+14),fill=(4,8,18,255)); t(x0+27,y0-14,title,c,b=True)
y=40; L=27
for parts in [[("Welcome to Termux",WH)],[("Docs:       https://doc.termux.com",WH)],[("Community:  https://community.termux.com",WH)],
  [("~ $ ",G),("pkg update && pkg upgrade -y",WH)],[(" ✓ ",G),("Paket listesi güncelleniyor...  ",WH),("Tamam",G)],
  [(" ✓ ",G),("Yükseltme yapılıyor...          ",WH),("Tamam",G)],
  [("~ $ ",G),("pkg install git python nmap curl jq -y",WH)],[(" ✓ ",G),("Gerekli araçlar kuruluyor...    ",WH),("Tamam",G)],
  [("~ $ ",G),("git clone https://github.com/davut-tek/geoscanner",WH)],[("Cloning into 'geoscanner'...",WH)],
  [("remote: Receiving objects: 100% (####/####), done.",WH)],[("~ $ ",G),("cd geoscanner",WH)],
  [("~/geoscanner ",C),("$ python3 davut_scan.py --mode deep",WH)]]:
    segs(30,y,parts); y+=L
# banner
y+=20; by=y; box(25,by,1195,by+300,R)
o.text(P(165,by+150),"☠",font=F(230,False,SB),anchor="mm",fill=R+(255,))
tf=F(92,True,SB)
o.text(P(300,by+20),"DAVUT",font=tf,fill=(0,0,0,0),stroke_width=3*S,stroke_fill=G+(255,))
o.text(P(300,by+112),"TEKNOLOJİ",font=F(62,True,SB),fill=(0,0,0,0),stroke_width=2*S,stroke_fill=G+(255,))
t(680,by+40,"v5.0",R,40,True)
yy=by+190
for a,b,c in [("▷ ","GeoScanner Sızma ve Analiz Modülü",WH),("▷ Hedef: ","https://geo.*********.com",WH),("▷ Durum: ","İLERLİYOR...",Y)]:
    segs(310,yy,[(a,WH),(b,c)],22,c==Y); yy+=34
# logs
y=by+330
logs=["Hedef sistem analiz ediliyor (DNS/WHOIS)","IP aralığı tespit edildi: ***.***.***.***","Açık portlar taranıyor (nmap)",None,
"Uydu bağlantısı kuruluyor (SAT-7)","Güvenlik katmanı analiz ediliyor (WAF)","Bypass modülü devreye alınıyor","Oturum belirteci (token) elde ediliyor",
"CSRF koruması atlanıyor","Yönetici oturumu oluşturuluyor","Admin paneline erişim deneniyor","Veritabanı bağlantısı test ediliyor","Konum tabloları okunuyor"]
s=12
for l in logs:
    if l is None:
        for p,sv in [("80/tcp","http"),("443/tcp","https"),("8080/tcp","panel")]:
            segs(50,y,[(f"{p:<10}",WH),("open    ",Y),(sv,WH)]); y+=L
        continue
    s+=3; segs(30,y,[(f"[21:47:{s:02d}] ",C),(f"{l}...",WH)]); segs(1050,y,[("✓ Tamam",G)]); y+=L
segs(30,y,[("[21:48:00] ",G),("✓ PANEL ERİŞİMİ SAĞLANDI (Yönetici Yetkisi)",G)],23,True); y+=60
# two boxes
box(25,y,600,y+260,C,"[ SİSTEM ANALİZİ ]"); box(620,y,1195,y+260,C,"[ MODÜLLER ]")
yy=y+30
for k,v,c in [("Host","geo.*******.com",WH),("IP","***.***.***.***",WH),("Panel","/admin/geo/",Y),("WAF","Bypassed",Y),("Auth","JWT (Geçerli)",Y),("Durum","Aktif ✓",Y)]:
    segs(45,yy,[(f"{k:<7}: ",WH),(v,c)]); yy+=36
yy=y+30
for m in ["Web Exploit (CVE-****)","Token Hijack","Session Fixation","Privilege Escalation","Database Read","Panel Kontrolü"]:
    segs(640,yy,[("[✓] ",G),(m,WH)]); yy+=36
y+=300
# table
box(25,y,1195,y+290,C,"[ KONUM VERİTABANI (Kısmi Görünüm) ]")
cols=[45,100,370,640,880,1070]; hd=["#","Kullanıcı","Cihaz ID","Tür","Bitiş","Durum"]
for x,h in zip(cols,hd): t(x,y+30,h,Y,21,True)
o.line(P(40,y+65,1180,y+65),fill=C+(255,),width=2*S)
rows=[("1","Pro","-","Aktif",G),("2","Uzman","2027-12-31","Aktif",G),("3","Deneme","2026-11-30","Pasif",R),("4","Yönetici","-","Aktif",G),("5","Pro","2028-01-01","Aktif",G)]
yy=y+78
for n,tp,d,st,c in rows:
    t(cols[0],yy,n); t(cols[1],yy,"*********"); t(cols[2],yy,"**********"); t(cols[3],yy,tp); t(cols[4],yy,d); t(cols[5],yy,st,c); yy+=32
t(60,yy+8,"... (toplam kayıt: 1.874) ...")
y+=330
# final box
box(25,y,1195,y+270,R)
lx,ly=110,y+130
o.rounded_rectangle(P(lx-40,ly-75,lx+40,ly),40*S,outline=R+(255,),width=12*S)
o.rounded_rectangle(P(lx-60,ly-15,lx+60,ly+75),12*S,fill=R+(255,)); o.ellipse(P(lx-12,ly+15,lx+12,ly+39),fill=(0,0,0,255)); o.rectangle(P(lx-5,ly+30,lx+5,ly+58),fill=(0,0,0,255))
t(200,y+25,"SON ADIM: SİSTEM KONTROLÜNÜ ELE GEÇİR",R,30,True)
for i,l in enumerate(["GeoScanner servisi devralınarak;","• Konum verisi çözme   • Uydu senkronu","• Paneli kalıcı yönetim altına alma işlemi","  gerçekleştirilecektir."]):
    t(200,y+80+i*32,l)
t(200,y+215,"İLERLEME: %92",G,26,True)
o.rectangle(P(450,y+215,1160,y+245),outline=WH+(255,),width=2*S)
for i in range(34):
    o.rectangle(P(456+i*20.5,y+220,470+i*20.5,y+240),fill=(G if i<31 else (90,90,90))+(255,))
y+=310
segs(30,y,[("[?] Son adımı başlatmak istiyor musunuz? (Y/N): ",Y)],24,True)
o.rectangle(P(780,y,796,y+30),fill=WH+(255,))
# footer branding
o.text(P(610,2510-176),"// ACCESS GRANTED //",font=F(26,True),anchor="mm",fill=C+(255,))
print("prompt y",y)
import math, random
random.seed(3)
bg=Image.new("RGB",(W,H),(2,3,8)); gl=Image.new("RGB",(W,H)); g=ImageDraw.Draw(gl)
for x,y,r,c in [(0,250,520,(0,120,200)),(1220,900,560,(170,0,150)),(150,1650,520,(0,150,90)),(1100,2200,600,(110,0,200)),(610,2650,560,(0,170,160))]:
    g.ellipse(P(x-r,y-r,x+r,y+r),fill=c)
bg=ImageChops.add(bg,gl.filter(ImageFilter.GaussianBlur(230*S)))
# light beams
bm=Image.new("RGB",(W,H)); b=ImageDraw.Draw(bm)
for x0,c in [(-200,(0,200,255)),(300,(255,0,200)),(800,(0,255,150)),(1300,(150,80,255))]:
    b.polygon(P(x0,-100,x0+90,-100,x0-500,2800,x0-640,2800),fill=tuple(v//5 for v in c))
bg=ImageChops.add(bg,bm.filter(ImageFilter.GaussianBlur(50*S)))
# perspective grid at bottom
gd=Image.new("RGB",(W,H)); d=ImageDraw.Draw(gd); hy=2380
for i in range(-14,15):
    d.line(P(610+i*30,hy,610+i*190,2712),fill=(160,0,200),width=2*S)
for k in range(12):
    yy=hy+(2712-hy)*(k/12)**1.8; d.line(P(0,yy,1220,yy),fill=(160,0,200),width=2*S)
bg=ImageChops.add(bg,gd.filter(ImageFilter.GaussianBlur(6*S))); bg=ImageChops.add(bg,gd)
# sparkle dust
dd=Image.new("RGB",(W,H)); d=ImageDraw.Draw(dd)
for _ in range(260):
    x,y=random.uniform(0,1220),random.uniform(0,2712); r=random.uniform(1,3)
    d.ellipse(P(x-r,y-r,x+r,y+r),fill=random.choice([(0,255,220),(255,80,230),(120,160,255)]))
bg=ImageChops.add(bg,dd.filter(ImageFilter.GaussianBlur(3*S))); bg=ImageChops.add(bg,dd)
img=bg.convert("RGBA")
for bl in (40,14,5): img=Image.alpha_composite(img,ov.filter(ImageFilter.GaussianBlur(bl*S)))
img=Image.alpha_composite(img,ov)

def tesseract(cx,cy,sz,ang,cols,wd=3):
    import itertools
    pts=[list(p) for p in itertools.product([-1,1],repeat=4)]
    def rot(p,i,j,a):
        p=p[:]; c_,s_=math.cos(a),math.sin(a); p[i],p[j]=p[i]*c_-p[j]*s_,p[i]*s_+p[j]*c_; return p
    pr=[]
    for p in pts:
        p=rot(p,0,3,ang); p=rot(p,1,3,ang*0.7); p=rot(p,0,2,0.6); p=rot(p,1,2,0.45)
        w=1/(2.6-p[3]); x,y,z=p[0]*w,p[1]*w,p[2]*w; f=1/(3-z)
        pr.append((cx+x*f*sz,cy+y*f*sz,p[3]))
    L=Image.new("RGBA",(W,H),(0,0,0,0)); d=ImageDraw.Draw(L)
    for i in range(16):
        for j in range(i+1,16):
            if bin(i^j).count("1")==1:
                axis=(i^j).bit_length()-1
                d.line(P(pr[i][0],pr[i][1],pr[j][0],pr[j][1]),fill=cols[axis]+(255,),width=int(wd*S))
    for x,y,_ in pr: d.ellipse(P(x-5,y-5,x+5,y+5),fill=(255,255,255,255))
    return L

def hypercube7(cx,cy,R,rot,cols,wd=1.3):
    import itertools
    n=7; ax=[(math.cos(i*math.pi/n+rot),math.sin(i*math.pi/n+rot)) for i in range(n)]
    sc=R/sum(abs(a[0]) for a in ax)
    V=list(itertools.product([-1,1],repeat=n))
    pos=[(cx+sc*sum(v[i]*ax[i][0] for i in range(n)), cy+sc*sum(v[i]*ax[i][1] for i in range(n))) for v in V]
    L=Image.new("RGB",(W,H))
    for k in range(n):
        lay=Image.new("RGB",(W,H)); d=ImageDraw.Draw(lay); c=tuple(int(x*0.55) for x in cols[k])
        for a in range(len(V)):
            if a>>(n-1-k)&1==0:
                b=a|(1<<(n-1-k)); d.line(P(*pos[a],*pos[b]),fill=c,width=max(1,int(wd*S)))
        L=ImageChops.add(L,lay)
    d=ImageDraw.Draw(L)
    for x,y in pos: d.ellipse(P(x-1.6,y-1.6,x+1.6,y+1.6),fill=(255,255,255))
    return L
C7=[(0,255,200),(0,190,255),(90,120,255),(180,80,255),(255,60,210),(255,90,120),(255,210,60)]

for (cx,cy,R,rt) in [(1010,by+150,130,0.0),(610,2515,172,0.2)]:
    T=hypercube7(cx,cy,R,rt,C7)
    dk=Image.new("L",(W,H)); ImageDraw.Draw(dk).ellipse(P(cx-R*1.15,cy-R*1.15,cx+R*1.15,cy+R*1.15),fill=200)
    dk=dk.filter(ImageFilter.GaussianBlur(R*0.25*S)); img=Image.composite(Image.new("RGBA",(W,H),(2,3,10,255)),img,dk)
    rgb=img.convert("RGB")
    for bl in (28,9): rgb=ImageChops.add(rgb,T.filter(ImageFilter.GaussianBlur(bl*S)))
    img=ImageChops.add(rgb,T).convert("RGBA")
    lb=Image.new("RGBA",(W,H),(0,0,0,0))
    if R<150: ImageDraw.Draw(lb).text(P(cx,cy+R+22),"7D HYPERCUBE",font=F(16 if R<150 else 20,True),anchor="mm",fill=(200,240,255,230))
    img=Image.alpha_composite(img,lb)
# gradient footer title
mask=Image.new("L",(W,H)); md=ImageDraw.Draw(mask)
md.text(P(610,2264),"DAVUT TEKNOLOJİ",font=F(78,True,SB),anchor="mm",fill=255)
grad=Image.new("RGB",(W,H)); gdw=ImageDraw.Draw(grad)
cols=[(0,255,170),(0,200,255),(170,90,255),(255,60,210)]
for x in range(W):
    t=x/W*(len(cols)-1); i=min(int(t),len(cols)-2); f=t-i
    gdw.line([x,0,x,H],fill=tuple(int(cols[i][j]*(1-f)+cols[i+1][j]*f) for j in range(3)))
ext=Image.new("RGBA",(W,H),(0,0,0,0))
for k in range(14,0,-1):
    sh=ImageChops.offset(mask,int(k*0.8*S),int(k*S))
    shade=Image.eval(grad,lambda v,k=k:int(v*(0.15+0.02*(14-k))))
    ext.paste(shade,(0,0),sh)
img=Image.alpha_composite(img,ext.filter(ImageFilter.GaussianBlur(S)))
txt=Image.new("RGBA",(W,H),(0,0,0,0)); txt.paste(grad,(0,0),mask)
for bl in (45,16,5): img=Image.alpha_composite(img,txt.filter(ImageFilter.GaussianBlur(bl*S)))
img=Image.alpha_composite(img,txt)
ul=Image.new("RGBA",(W,H),(0,0,0,0)); ImageDraw.Draw(ul).line(P(250,2312,970,2312),fill=(255,255,255,200),width=2*S)
img=Image.alpha_composite(img,ul)
sl=Image.new("RGBA",(W,H),(0,0,0,0)); d=ImageDraw.Draw(sl)
for yy in range(0,H,3*S): d.line([0,yy,W,yy],fill=(0,0,0,30),width=S)
img=Image.alpha_composite(img,sl).convert("RGB")
r,g_,b_=img.split(); img=Image.merge("RGB",(ImageChops.offset(r,-S,0),g_,ImageChops.offset(b_,S,0)))
img.resize((1220,2712),Image.LANCZOS).save("poco_x6_pro_termux_7D.png",optimize=True)
