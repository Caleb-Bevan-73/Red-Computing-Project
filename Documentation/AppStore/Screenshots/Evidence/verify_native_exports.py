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
items=[]
for p in sorted((root/'Baseline-RecaptureRequired').rglob('*.png')):
 original=root/'Evidence/NativeOriginals'/p.parent.name/p.name
 a,ar=decode(original);b,br=decode(p);assert ar==br and a['fullyOpaque'] and b['colorType']==2
 expected=(1206,2622) if p.parent.name=='iPhone-Medium' else (2064,2752);assert (b['width'],b['height'])==expected
 items.append({'file':str(p.relative_to(root)),'nativeOriginal':str(original.relative_to(root)),'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'nativeOriginalSHA256':hashlib.sha256(original.read_bytes()).hexdigest(),'rgbSamplesSHA256':hashlib.sha256(br).hexdigest(),'sourceAlphaAll255':a['fullyOpaque'],'rgbSamplesExactlyEqual':ar==br,'formatEligible':True,'releaseApproved':False,'capturedAtUTC':datetime.datetime.fromtimestamp(original.stat().st_mtime,datetime.timezone.utc).isoformat(),**b})
manifest={'status':'BASELINE ONLY — recapture after final integration','commit':'ab18029a87c0103eeedd08db05b54bb0a2be922c','liveTreeAtStart':'dirty concurrent merge with five unresolved conflicts; never used for baseline build','buildEvidence':'Evidence/BaselineBuild.json','formatEligibleMeaning':'local dimensions/RGB/no-alpha verification, not App Store Connect validation','releaseApproved':False,'captureMethod':'MCP real UI hierarchy/taps; public simctl native PNG export; exact opaque-alpha stripping only','devices':{'iPhone-Medium':{'model':'iPhone18Pro','os':'iOS27.2','uuid':'0A979977-9883-41FA-B365-2350BBC3C43C','workspace':'81250109-7C38-409C-8316-9AAFA01EFDD7'},'iPad-13':{'model':'iPadPro13-inch(M5)','os':'iOS27.2','uuid':'E66E788F-124F-4C64-BB03-4E1878D88AE5','workspace':'4EA33F14-6856-40D8-8C88-44E59D6F93AE'}},'sceneDescriptions':{'01-components':'Actual Ryzen5 7600, RadeonRX7800XT, ASUS B650 selected via UI; incomplete build explicit','02-processor-browser':'iPad Processor catalog browser showing actual compatibility and unknown checks','02-share-saved-build':'Phone real saved AM5 Gaming Build sharing UI/preview; no native personal share suggestions','03-platform-article':'Actual Start with the platform learning article','04-compare-baseline':'Baseline raster-gaming hierarchy,1440p,RTX4070Super highlighted91.2FPS; final incoming comparison not pictured'},'images':items}
(root/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n');print('Verified',len(items),'native candidates; exact RGB pixel equality; opaque alpha only.')
