#!/usr/bin/env python3
"""地図にのせる絵（ユーザーの絵 tools/map_drafts/map_*.png、512×512）を、いまの地図になじませて art/ へ書く。
ユーザーの絵は、小さくても見分けられるように わざと単純に描いてある。形と色はそのままに、
黒ふちを細く・色を少しくすませ・岩の質感と左上からの光・足もとの影 をつける。
使い方： python3 godot/tools/map_tone.py （numpy・scipy・Pillow。あとで pngquant）
新しい絵の .import は mipmaps/generate=true にする（ないと、小さく出したときカクカクする）"""
import glob,os,numpy as np
from PIL import Image
from scipy import ndimage as N
HERE=os.path.dirname(os.path.abspath(__file__)); ART=os.path.join(HERE,'..','art')
# 岩の質感：いまの山の絵から、明るさの細かい変化だけを取り出す
def grain(name,box):
    a=np.array(Image.open(os.path.join(ART,name+'.png')).convert('RGBA').crop(box).convert('L').resize((192,192),3)).astype(float)
    d=a-N.gaussian_filter(a,14,mode='wrap'); d/=d.std(); t=np.concatenate([d,d[:,::-1]],1); t=np.concatenate([t,t[::-1]],0)
    return np.tile(t,(3,3))[:512,:512]
# 紫は自分の店の色なので、町とゾルガは別の色にする（色あいだけ。明るさはそのまま）
PURPLE={'map_town_mine':(.055,.75),'map_town_magic':(.50,.62),'map_town_temple':(.08,.45),'map_zolga':(.985,.80)}
def repaint(im,name):
    if name not in PURPLE: return im
    hue,sat=PURPLE[name]; h=np.array(Image.fromarray(im[...,:3].astype('uint8')).convert('HSV'))
    m=(h[...,0]>178)&(h[...,0]<228)&(h[...,1]>70)
    h[m,0]=int(hue*255); h[m,1]=(h[m,1]*sat).astype('uint8')
    im[...,:3]=np.where(m[...,None],np.array(Image.fromarray(h,'HSV').convert('RGB')),im[...,:3]); return im
G=grain('map_cave',(60,30,190,120))
for f in sorted(glob.glob(os.path.join(HERE,'map_drafts','*.png'))):
    im=repaint(np.array(Image.open(f).convert('RGBA')).astype(float),os.path.basename(f)[:-4]); A=im[...,3]/255; rgb=im[...,:3]
    solid=A>.5
    lum=rgb@[.299,.587,.114]; ink=(lum<48)&solid&(rgb.max(-1)-rgb.min(-1)<45); ink=N.binary_closing(ink,iterations=1)&solid&(rgb.max(-1)-rgb.min(-1)<60)
    if 'zolga' not in f:
        # 黒ふちを細く：近くの明るい色を、ふちへ広げる（外がわのふちは けずる）
        core=solid&~ink
        dist,(iy,ix)=N.distance_transform_edt(~core,return_indices=True)
        fill=rgb[iy,ix]; fill=np.dstack([N.gaussian_filter(fill[...,q],3) for q in range(3)]); w=np.clip((dist-0)/3.2,0,1)[...,None]   # 近い所ほど中の色
        line=fill*.38+np.array([26,18,16])*.62*0.9
        rgb2=np.where(ink[...,None],fill*(1-w)*.75+line*(w*.75+.25),rgb)
        outer=N.distance_transform_edt(solid); keep=(outer>3.0)
        A2=N.gaussian_filter((A*keep),.9)
    else:
        rgb2=rgb; A2=A
    # くすませる・温かい灰茶に寄せる
    l=(rgb2@[.299,.587,.114])[...,None]
    sat=.70 if 'zolga' not in f else .85
    c=l+(rgb2-l)*sat; c=c*np.array([1.0,.97,.93])
    # 立体感：左上からの光（形のふちからの厚み）と、質感、下ほど暗く
    h=N.gaussian_filter(np.minimum(N.distance_transform_edt(solid),40),5); gy,gx=np.gradient(h); sh=np.clip(-(gx*.8+gy*.7),-1,1)*-1
    ys=np.where(solid.any(1))[0]; v=np.linspace(0,1,512)
    v=np.clip((np.arange(512)-ys[0])/(ys[-1]-ys[0]),0,1)[:,None]
    m=(1+.20*sh+.15*G)*(1.08-.30*v)
    c=np.clip(c*m[...,None],0,255)
    out=Image.fromarray(np.dstack([c,A2*255]).clip(0,255).astype('uint8'))
    out=out.crop(out.getchannel('A').point(lambda x:255 if x>40 else 0).getbbox())
    k=min(354/out.width,356/out.height); out=out.convert('RGBa').resize((round(out.width*k),round(out.height*k)),1).convert('RGBA')
    o=Image.new('RGBA',(384,384)); 
    # 足もとの影
    yy,xx=np.mgrid[:384,:384]; e=((xx-192)/(out.width*.52))**2+((yy-362)/18)**2
    s=np.zeros((384,384,4),'uint8'); s[...,:3]=(24,18,12); s[...,3]=(np.clip(1.15-e,0,1)*150).astype('uint8')
    o=Image.fromarray(s); o.alpha_composite(out,((384-out.width)//2,372-out.height)); o.save(os.path.join(ART,os.path.basename(f)))
