#!/usr/bin/env python3
"""Only installed under a temporary directory by test_runtime.py."""
import os, sys, stat
from pathlib import Path

base=Path(os.environ['X65_FIX'])
name=Path(sys.argv[0]).name; a=sys.argv[1:]; pkg='com.samsung.android.game.gamehome'
def val(p): return (base/p).read_text().strip()
if name=='getprop':
    print({'ro.product.model':'SM-S908E','ro.product.device':'b0q','ro.build.PDA':'S908EXXSEGZH4',
           'ro.build.version.sdk':'36','ro.board.platform':'taro','ro.product.vendor.device':'b0q'}.get(a[0],''))
elif name=='getenforce': print('Enforcing')
elif name=='uname': print('aarch64' if a==['-m'] else '5.10.236-android12-9-31998796-abS908EXXSEGZH4')
elif name=='id': print(0)
elif name=='fsync':
    fd=os.open(a[0],os.O_RDONLY)
    try: os.fsync(fd)
    finally: os.close(fd)
elif name in ('cmd','dumpsys'):
    assert all(stat.S_ISFIFO(os.fstat(i).st_mode) for i in (0,1,2)), 'Binder descriptors must be pipes'
    if (base/'binderbad').exists():
        print('cmd: Failure calling service package: Failed transaction (2147483646)',file=sys.stderr)
        sys.exit(0)
    if name=='dumpsys':
        assert a==['-t','7','package',pkg]
        if (base/'large').exists(): print('Header X'+'y'*240000)
        print('Packages:\n  Package ['+pkg+'] (a1):')
        print('    User 0: installed=true hidden=false suspended=false enabled='+val('pkg'))
        print('      firstInstallTime='+val('pkgdate'))
        print('    User 10: installed=true enabled=0\n      firstInstallTime=2025-11-30 10:00:00')
        print('\nOther packages:');sys.exit(0)
    if a==['package','list','packages','-s','-U','--user','0',pkg]:
        print('package:'+pkg+' uid:10210')
    elif a==['netpolicy','list','restrict-background-whitelist']:
        print('Restrict background whitelisted UIDs: '+('10210' if (base/'exempt').exists() else 'none'))
    elif a in (['package','disable-user','--user','0',pkg],['package','default-state','--user','0',pkg]):
        (base/'pkg').write_text('3' if a[1]=='disable-user' else '0')
        print('Package '+pkg+' new state')
        if (base/'binderbad_after').exists() and a[1]=='disable-user':
            print('Failed transaction (2147483646)',file=sys.stderr);sys.exit(1)
    else: sys.exit('unexpected Binder command '+str(a))
else: sys.exit('unexpected '+name)
