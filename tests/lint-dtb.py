#!/usr/bin/env python3
"""Device tree lint for the K114s repair: every gpio-reserved-ranges entry must fit its controller,
and the AP pin controller must expose exactly the pins the tree names (pin 80; 134 and 139 with the jack codec)."""
import struct
import sys
from pathlib import Path
from runpy import run_path
walk = run_path(str(Path(__file__).resolve().parents[1] / "linux" / "k114s-fdt"))["parse_properties"]


bad=0
for f in sys.argv[1:]:
    nodes=walk(open(f,'rb').read()); root=nodes['/'] if '/' in nodes else nodes['']
    compat=root['compatible'].split(b'\0')[0].decode(); exposed_ap=None; exposed_lstx=None
    for path,props in nodes.items():
        if 'gpio-reserved-ranges' not in props: continue
        r=struct.unpack('>%dI'%(len(props['gpio-reserved-ranges'])//4),props['gpio-reserved-ranges'])
        n=struct.unpack('>I',props['apple,npins'])[0] if 'apple,npins' in props else None
        reserved=set()
        for start,count in zip(r[0::2],r[1::2]):
            if n is not None and (start>=n or start+count>n): print(f'FAIL {f} {path}: range <{start} {count}> runs past {n} pins and would be ignored'); bad+=1
            reserved|=set(range(start,start+count))
        if n is not None:
            exposed=sorted(set(range(n))-reserved)
            if n==221: exposed_ap=exposed
            if n==85: exposed_lstx=exposed
            print(f'  {f.split("/")[-1]} {path.split("/")[-1]}: {n} pins, exposed {exposed if len(exposed)<12 else str(len(exposed))+" pins"}')
    blob=open(f,'rb').read()
    # upstream's t6050-die0.dtsi has a disabled apple,t6050-usb4-acio node, so the string alone proves nothing
    router=any('lstx-gpios' in pr or (b'apple,t6050-usb4-acio' in pr.get('compatible',b'') and pr.get('status',b'okay')!=b'disabled\0') for pr in nodes.values())
    want=[80] if b'pci106b,1900' in blob else []
    if b'cirrus,cs42l84' in blob: want+=[134,139]  # the jack codec's interrupt and reset (dts/t6050-k114s-sound.dtsi)
    if b'pci17a0,9755' in blob: want+=[81]  # the SD reader's PERST# (the base's t6050-k114-k116.dtsi, or dts/t6050-k114s-sd.dtsi on the old base)
    if b'apple,mesa-fingerprint' in blob: want+=[138]  # the Touch ID sensor's data-ready line (dts/t6050-k114s-touchid.dtsi)
    want.sort()
    if router and exposed_lstx!=[79,81]: print(f'FAIL {f}: AOP pin controller exposes {exposed_lstx}, expected both router LSTX pins [79, 81]'); bad+=1
    if compat!='apple,k114s': print(f'FAIL {f}: root compatible {compat}'); bad+=1
    if exposed_ap is not None and exposed_ap!=want: print(f'FAIL {f}: AP pin controller exposes {exposed_ap}, expected {want}'); bad+=1
print('dtb lint:', 'FAILED' if bad else 'passed', f'({len(sys.argv)-1} trees)'); sys.exit(1 if bad else 0)
