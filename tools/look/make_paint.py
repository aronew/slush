"""Paints the wall sign, spray tag, banner and board graphic.

python make_paint.py <repo>
"""
import os, sys, tempfile
from PIL import Image,ImageDraw,ImageFont
import numpy as np
from scipy.ndimage import gaussian_filter
from fontTools.ttLib import TTFont

REPO=sys.argv[-1]; T=REPO+'/art/textures/'
BOLD=os.path.join(tempfile.mkdtemp(),'bold.ttf')
r=np.random.default_rng(9)


def noise(h,w,s):
    n=gaussian_filter(r.standard_normal((h,w)),s)
    return n/n.std()


# --- NORTHLINE VILLAGE, on the wall
f=TTFont(REPO+'/fonts/BarlowCondensed-BoldItalic.woff2'); f.flavor=None; f.save(BOLD)
W,H=1536,614; im=Image.new('L',(W,H)); d=ImageDraw.Draw(im)
def text(t,y,size,track):
    ft=ImageFont.truetype(BOLD,size); w=sum(d.textlength(q,ft)+track for q in t)-track; x=(W-w)/2
    for q in t: d.text((x,y),q,font=ft,fill=255); x+=d.textlength(q,ft)+track
text('NORTHLINE',-20,330,12); text('VILLAGE',310,215,16)
im=im.transform((W,H),Image.AFFINE,(1,-0.2126,0.2126*H/2,0,1,0),Image.BICUBIC)
a=np.asarray(im).astype(float)/255; a*=np.clip(1.0-.5*np.clip(noise(H,W,2.2)-.7,0,2)-.35*np.clip(noise(H,W,12)-1.0,0,2),0,1)
col=np.zeros((H,W,4)); col[...,:3]=(20,21,24); col[...,3]=a*235; Image.fromarray(col.clip(0,255).astype('uint8')).save(T+'wall_name.png')

# --- The spray tag, then the banner
r=np.random.default_rng(9)
W,H=1536,864; im=Image.new('L',(W,H)); d=ImageDraw.Draw(im)
def seg(p,w,v=255):
    for a,b in zip(p[:-1],p[1:]):
        L=max(2,int(np.hypot(b[0]-a[0],b[1]-a[1])/4))
        for t in np.linspace(0,1,L):
            x,y=a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t; d.ellipse([x-w,y-w,x+w,y+w],fill=v)
seg([(40,250),(260,170),(520,150),(610,210),(560,340),(300,640),(250,730)],44)
seg([(250,730),(520,560),(760,420),(960,330),(1040,370),(960,500),(860,690),(840,770)],42)
seg([(840,770),(1040,600),(1240,470),(1430,400),(1450,480),(1400,560)],36)
a=np.asarray(im).astype(float)/255
body=np.clip((gaussian_filter(a,5)-.25)*2.2,0,1); over=gaussian_filter(a,30)*.6*(noise(H,W,1.1)*.35+.6).clip(0,1)
al=np.maximum(body*(.86+.10*noise(H,W,9)).clip(.5,1),over)
ys,xs=np.nonzero(a>0.5); yy,xx=np.mgrid[0:H,0:W]
for k in range(8):
    i=r.integers(len(xs)); x=xs[i]; y=ys[xs==x].max(); L=r.integers(40,130); w=r.uniform(3,5.5)
    al=np.maximum(al,np.clip(1-((xx-x)/w)**2,0,1)*((yy>y-20)&(yy<y+L))*.85)
al*=np.clip(1.1-.35*np.clip(noise(H,W,2.0)-.8,0,2)-.5*np.clip(noise(H,W,14)-1.3,0,2),0,1)
col=np.zeros((H,W,4)); col[...,:3]=np.array([222,88,62])*(1+.05*noise(H,W,20))[...,None]; col[...,3]=al*255
Image.fromarray(col.clip(0,255).astype('uint8')).save(T+'tag.png')
W,H=512,1536; im=Image.new('RGB',(W*2,H*2),(224,86,62)); d=ImageDraw.Draw(im)
P=lambda q:[(x*W*2,y*H*2) for x,y in q]
for poly in [[(0,.10),(.55,.0),(1,.0),(1,.05),(.42,.19),(0,.28)],[(0,.40),(.30,.31),(1,.12),(1,.22),(.62,.36),(1,.36),(1,.44),(.35,.60),(0,.64),(0,.56),(.42,.42),(0,.50)],
             [(0,.78),(.5,.62),(1,.55),(1,.66),(.55,.78),(1,.74),(1,.83),(.3,1.0),(0,1.0),(0,.93),(.45,.82),(0,.88)]]: d.polygon(P(poly),fill=(238,230,222))
a=np.asarray(im.resize((W,H),Image.LANCZOS)).astype(float)*(1+r.normal(0,.02,(H,W,1))); Image.fromarray(a.clip(0,255).astype('uint8')).save(T+'banner.png')

# --- The top of the snowboard
W,H=512,2048; im=Image.new('RGB',(W,H),(30,31,34)); d=ImageDraw.Draw(im); r=np.random.default_rng(2)
def shape(pts,c): d.polygon([(x*W,y*H) for x,y in pts],fill=c)
cream=(222,214,202); coral=(222,84,58)
shape([(0,.02),(1,.10),(1,.20),(.3,.16),(0,.12)],cream); shape([(0,.16),(.7,.24),(1,.22),(1,.34),(.4,.30),(0,.26)],coral)
shape([(0,.40),(.6,.36),(1,.46),(1,.52),(.45,.47),(0,.50)],cream); shape([(0,.58),(1,.56),(1,.66),(.5,.64),(0,.70)],coral)
shape([(0,.76),(.55,.70),(1,.80),(1,.90),(.4,.82),(0,.86)],cream)
a=np.asarray(im).astype(float); n=gaussian_filter(r.standard_normal((H,W)),(14,1.2)); n/=n.std(); s=gaussian_filter(r.standard_normal((H,W)),2.0); s/=s.std()
a=np.where((n+.6*s>1.9)[...,None],np.array([30,31,34]),a); a*=1+.03*s[...,None]
Image.fromarray(a.clip(0,255).astype('uint8')).save(T+'topsheet.png')

# --- The print on the back of the jacket, cracked a little from wear
W,H=1024,346; im=Image.new('L',(W,H)); d=ImageDraw.Draw(im); r=np.random.default_rng(5)
text('SLUSH',-62,330,6)
im=im.transform((W,H),Image.AFFINE,(1.10,0,-51,0,1,0),Image.BICUBIC); word=np.asarray(im).astype(float)/255
im=Image.new('L',(W*2,H*2)); d=ImageDraw.Draw(im)
d.polygon([(x*W*2,y*H*2) for x,y in [(.10,.90),(.86,.80),(.93,.74),(.80,.86),(.90,.86),(.40,.99),(.52,.91),(.07,.97)]],fill=255)
dash=np.asarray(im.resize((W,H),Image.LANCZOS)).astype(float)/255
crack=np.clip(1.05-.9*np.clip(noise(H,W,1.6)-1.5,0,1)-.5*np.clip(noise(H,W,9)-1.4,0,1),0,1)
col=np.zeros((H,W,4)); al=np.maximum(word,dash); mix=(dash>word)[...,None]
col[...,:3]=np.where(mix,np.array([32,32,36]),np.array([240,232,222])); col[...,3]=al*crack*245
Image.fromarray(col.clip(0,255).astype('uint8')).save(T+'back_print.png')
