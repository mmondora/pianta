import numpy as np, math, sys
from PIL import Image, ImageFilter
# Il primo riquadro (zoom 13, in alto a sinistra) si passa per ultimo: scritto qui direbbe dove sta la casa.
X0,Y0,N=int(sys.argv[11]),int(sys.argv[12]),16
sat=np.zeros((N*256,N*256,3),np.float32); dem=np.zeros((N*256,N*256),np.float32)
for i in range(N):
    for j in range(N):
        sat[j*256:j*256+256,i*256:i*256+256]=np.asarray(Image.open(f'sat/{X0+i}_{Y0+j}.jpg').convert('RGB'))
        d=np.asarray(Image.open(f'dem/{X0+i}_{Y0+j}.png').convert('RGB')).astype(np.float32); dem[j*256:j*256+256,i*256:i*256+256]=d[...,0]*256+d[...,1]+d[...,2]/256-32768
la,lo,az,back,up,pitch,fov,W,H,out=[float(v) for v in sys.argv[1:8]]+[int(sys.argv[8]),int(sys.argv[9]),sys.argv[10]]
n=2**13*256
def px(la,lo): return (lo+180)/360*n-X0*256,(1-math.asinh(math.tan(math.radians(la)))/math.pi)/2*n-Y0*256
mpp=40075016.7/n*math.cos(math.radians(la)); hx,hy=px(la,lo)
gy,gx=np.gradient(dem,mpp)
sole=np.array([-.55,.45,.70]); sole/=np.linalg.norm(sole)      # da sud-est, basso
nn=np.dstack([-gx,-gy,np.ones_like(dem)]); nn/=np.linalg.norm(nn,axis=2,keepdims=True)
s2=np.array([.45,.55,.70]); s2/=np.linalg.norm(s2); luce=np.clip((nn*s2).sum(2),0,1)
g=sat.mean(2,keepdims=True); col=np.clip((g+(sat-g)*.8)*np.array([1.5,1.32,1.2])+8,0,255)*(.5+.8*luce[...,None])
def camp(a,x,y):
    x=np.clip(x,0,a.shape[1]-2);y=np.clip(y,0,a.shape[0]-2);xi=x.astype(int);yi=y.astype(int);fx=x-xi;fy=y-yi
    if a.ndim==3: fx=fx[...,None];fy=fy[...,None]
    return (a[yi,xi]*(1-fx)+a[yi,xi+1]*fx)*(1-fy)+(a[yi+1,xi]*(1-fx)+a[yi+1,xi+1]*fx)*fy
t=math.radians(az); fw=(math.sin(t),-math.cos(t)); rt=(math.cos(t),math.sin(t))
cx,cy=hx-fw[0]*back/mpp,hy-fw[1]*back/mpp; q=float(camp(dem,np.array(hx),np.array(hy))); cz=q+up
f=W/2/math.tan(math.radians(fov/2)); u=(np.arange(W)-W/2+.5)/f
D=np.geomspace(60,42000,3000)
gxs=cx+(fw[0]+rt[0]*u[None])*D[:,None]/mpp; gys=cy+(fw[1]+rt[1]*u[None])*D[:,None]/mpp
z=camp(dem,gxs,gys)-(D[:,None]**2)/(2*6371000*1.15)
p=math.radians(pitch); dz=z-cz; dep=D[:,None]*math.cos(p)+dz*math.sin(p); v=H/2-f*(dz*math.cos(p)-D[:,None]*math.sin(p))/dep
oriz=np.minimum.accumulate(v,axis=0)
C=camp(col,gxs,gys)
cielo=np.linspace(0,1,H)[:,None]
sk=np.array([108,156,208])*(1-cielo**.7)+np.array([226,234,240])*cielo**.7
img=np.repeat(sk[:,None,:],W,1)
neb=np.array([196,212,228]); fog=(1-np.exp(-D/26000))[:,None]
for c in range(W):
    k=np.searchsorted(-oriz[:,c],-(np.arange(H)+.5)); ok=k<len(D); kk=k[ok]
    img[ok,c]=C[kk,c]*(1-fog[kk])+neb*fog[kk]
dz0=-up; dp=back*math.cos(p)+dz0*math.sin(p); print('casa a schermo',W/2,H/2-f*(dz0*math.cos(p)-back*math.sin(p))/dp,'quota',round(q))
Image.fromarray(np.clip(img,0,255).astype(np.uint8)).save(out,quality=86)
