import sys,struct,zlib,hashlib,json
from pathlib import Path
root=Path(sys.argv[1])
results=[]
for p in sorted(root.rglob("*.png")):
    b=p.read_bytes()
    assert b[:8]==b"\x89PNG\r\n\x1a\n",str(p)
    pos=8; chunks=[]; compressed=[]
    while pos<len(b):
        n=struct.unpack(">I",b[pos:pos+4])[0]
        typ=b[pos+4:pos+8]; data=b[pos+8:pos+8+n]
        crc=struct.unpack(">I",b[pos+8+n:pos+12+n])[0]
        assert zlib.crc32(typ+data)&0xffffffff==crc,str(p)
        chunks.append(typ.decode("ascii"))
        if typ==b"IHDR": w,h,depth,color,comp,filt,inter=struct.unpack(">IIBBBBB",data)
        if typ==b"IDAT": compressed.append(data)
        pos+=12+n
    assert "IEND" in chunks,str(p)
    assert color in (0,2) and "tRNS" not in chunks,(str(p),"alpha/transparency",color)
    assert (w,h) in [(1206,2622),(1179,2556),(2064,2752),(2048,2732),(1320,2868),(1290,2796),(1260,2736),(1284,2778),(1242,2688)],(str(p),w,h)
    raw=zlib.decompress(b"".join(compressed))
    if inter==0 and depth==8:
        assert len(raw)==h*(1+w*(3 if color==2 else 1)),str(p)
    results.append(dict(path=str(p.relative_to(root)),width=w,height=h,bitDepth=depth,colorType=color,bytes=len(b),sha256=hashlib.sha256(b).hexdigest(),crcVerified=True,compressedPixelsDecoded=True))
print(json.dumps(results,indent=2))
