import struct,zlib,pathlib,hashlib,json,datetime
root=pathlib.Path('Documentation/AppStore/Screenshots')
def decode(p):
 b=p.read_bytes();off=8;ds=[]
 while off<len(b):
  n=struct.unpack('>I',b[off:off+4])[0];k=b[off+4:off+8];v=b[off+8:off+8+n];off+=n+12
  if k==b'IHDR': w,h,depth,color,_,_,inter=struct.unpack('>IIBBBBB',v)
  if k==b'IDAT':ds.append(v)
 assert depth==8 and inter==0 and color in [2,6]
 channels={2:3,6:4}[color];stride=w*channels;raw=zlib.decompress(b''.join(ds));prev=bytes(stride);rgb=bytearray();opaque=True
 for y in range(h):
  st=y*(stride+1);f=raw[st];cur=bytearray(raw[st+1:st+stride+1])
  for x in range(stride):
   a=cur[x-channels] if x>=channels else 0;c=prev[x-channels] if x>=channels else 0;u=prev[x]
   if f==0:v=0
   elif f==1:v=a
   elif f==2:v=u
   elif f==3:v=(a+u)//2
   else:
    assert f==4;q=a+u-c;da,du,dc=abs(q-a),abs(q-u),abs(q-c);v=a if da<=du and da<=dc else u if du<=dc else c
   cur[x]=(cur[x]+v)%256
  if channels==4:
   opaque=opaque and all(a==255 for a in cur[3::4])
   for x in range(0,stride,4):rgb.extend(cur[x:x+3])
  else:rgb.extend(cur)
  prev=cur
 return {'width':w,'height':h,'bitDepth':depth,'colorType':color,'fullyOpaque':opaque},bytes(rgb)

root=pathlib.Path('Documentation/AppStore/Screenshots/Submission-2026-12-09')
items=[]
for platform in ['iPhone-Medium','iPad-13']:
 for p in sorted((root/platform).glob('*.png')):
  original=root/'Evidence/Originals'/platform/p.name
  a,ar=decode(original);b,br=decode(p)
  assert ar==br and a['fullyOpaque'] and b['colorType']==2
  assert (b['width'],b['height'])==((1206,2622) if platform=='iPhone-Medium' else (2064,2752))
  items.append({'file':str(p.relative_to(root)),'nativeOriginal':str(original.relative_to(root)),'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'nativeOriginalSHA256':hashlib.sha256(original.read_bytes()).hexdigest(),'rgbSamplesSHA256':hashlib.sha256(br).hexdigest(),'rgbSamplesExactlyEqual':True,'sourceAlphaAll255':True,'curated':not(platform=='iPad-13' and p.name=='03-learning-article.png'),'capturedAtUTC':datetime.datetime.fromtimestamp(original.stat().st_mtime,datetime.timezone.utc).isoformat(),**b})
(root/'NativeCaptureManifest.json').write_text(json.dumps({'status':'Actual current native captures; curated9 sources; composed graphics separate','formatCheck':'Local RGB/dimensions/opaque original and exact pixel equality; not App Store Connect acceptance','images':items},indent=2))
print('Verified',len(items),'native image pairs')
