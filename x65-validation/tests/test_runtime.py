#!/usr/bin/env python3
"""Real shell engine, bounded Android service doubles, real temporary filesystem.
Replaces platform constants only in the scratch test copy. No phone access."""
import argparse, base64, fcntl, hashlib, os, re, shutil, subprocess, tempfile
from pathlib import Path

root=Path(__file__).resolve().parents[1]; p=argparse.ArgumentParser()
p.add_argument('installer',type=Path);p.add_argument('--shell',default='/bin/dash')
args=p.parse_args(); rel=args.installer.read_text(); shell=args.shell
sha=lambda b: hashlib.sha256(b).hexdigest()
keys=['shs-stats','ctl-log','ipa-clock','ipa-napi']
orig=[1,3,0,0]; targets=[0,1,1,1]; pkg='com.samsung.android.game.gamehome'
testboot='00552211-1234-4123-8123-123412341234'
with tempfile.TemporaryDirectory() as tmp:
    t=Path(tmp); (t/'bin').mkdir()
    fake=t/'bin/fake'; shutil.copyfile(root/'tests/fake_android.py',fake);fake.chmod(0o755)
    for cmd in ('cmd','dumpsys','getenforce','getprop','fsync','uname','id'): (t/'bin'/cmd).symlink_to(fake)
    subprocess.run(['cc','-std=c11','-Wall','-Wextra','-Werror','-O2',str(root/'src/node.c'),
                    str(root/'tests/node_host_io.c'),'-o',str(t/'host')],check=True)
    c=rel.replace('PATH=/system/bin:/system/xbin:/vendor/bin',f'PATH={t}/bin:/usr/bin:/bin')
    c=c.replace('D=/data/adb/ultramobile_x65_ultimate',f'D={t}/adb/ultimate').replace('ROOTADB=/data/adb',f'ROOTADB={t}/adb')
    c=c.replace('DL=/sdcard/Download',f'DL={t}/Download').replace('LOCAL=/data/local/tmp',f'LOCAL={t}/tmp')
    c=c.replace('SYS=/sys',f'SYS={t}/sys').replace('PROC=/proc',f'PROC={t}/proc')
    c=c.replace('PKGLIST=/data/system/packages.list',f'PKGLIST={t}/packages.list').replace('SH=/system/bin/sh',f'SH={shell}')
    c=c.replace('= 0:700 ]',f'= {os.getuid()}:700 ]').replace('= 0:600:1 ]',f'= {os.getuid()}:600:1 ]')
    c=c.replace('[ -d /sys/kernel/debug ]','[ -d /path-that-does-not-exist-x65 ]')
    c=c.replace('disk=/vendor_dlkm/lib/modules/',f'disk={t}/stock/').replace('disk=/vendor/lib/modules/',f'disk={t}/stock/')
    def outside_files(m):
        disk=('original ELF '+m).encode();note=('loaded note '+m).encode()
        return disk,note
    c=re.sub(r'( {6})(rmnet_shs|rmnet_ctl|rmnet_core|ipam)\) dsha=[a-f0-9]+; nsha=[a-f0-9]+;;',
             lambda m:m[1]+m[2]+') dsha='+sha(outside_files(m[2])[0])+'; nsha='+sha(outside_files(m[2])[1])+';;',c)
    host=(t/'host').read_bytes()
    c=re.sub(r'(?m)^NODE_SHA=.+$','NODE_SHA='+sha(host),c)
    c=re.sub(r"(?s)(<<'X65_NODE'\n).*?(\nX65_NODE\n)",lambda m:m[1]+base64.encodebytes(host).decode().strip()+m[2],c,count=1)
    def rehash(s):
        return re.sub(r'(?m)^SELF_SHA=.+$','SELF_SHA='+sha(re.sub(r'(?m)^SELF_SHA=.*\n','',s).encode()),s)
    c=rehash(c); (t/'script').write_text(c)
    env=os.environ|{'X65_FIX':str(t),'LC_ALL':'C'}
    def make(f,txt):
        f=t/f;f.parent.mkdir(parents=True,exist_ok=True);f.write_text(txt)
    def reset():
        for f in ('adb','tmp','nodes','sys','stock','proc','Download'):
            shutil.rmtree(t/f,ignore_errors=True);(t/f).mkdir()
        for f in ('binderbad','exempt','large','binderbad_after',*['fail.'+k for k in keys],*['wrongfs.'+k for k in keys]):
            (t/f).unlink(missing_ok=True)
        for k,v in zip(keys,orig):make('nodes/'+k,str(v)+'\n')
        for m in ('rmnet_shs','rmnet_ctl','ipam','rmnet_core'):
            disk,note=outside_files(m);make('stock/'+m+'.ko',disk.decode())
            make('sys/module/'+m+'/notes/.note.gnu.build-id',note.decode());make('sys/module/'+m+'/initstate','live\n')
        make('sys/module/rmnet_shs/parameters/DATARMNET756bdd424a','0\n')
        make('packages.list',pkg+' 10210 0 /data/user/0/'+pkg+' default none\n')
        make('pkg','0');make('pkgdate','2026-11-30 15:06:00');make('proc/sys/kernel/random/boot_id',testboot+'\n')
    def run(*a,rc=0):
        pr=subprocess.run([shell,str(t/'script'),*a],env=env,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        assert pr.returncode==rc,(a,rc,pr.returncode,pr.stdout)
        mo=re.findall(r'^RELATORIO=(.+)$',pr.stdout,re.M);assert len(mo)==1,pr.stdout
        report=Path(mo[0]).read_text()
        assert re.search(r'^UltraMobile_X65_Ultimate_\d{8}_\d{6}(?:_\d+)?\.txt$',Path(mo[0]).name)
        assert 'NO_REBOOT=1' in report and 'ENERGY_MEASURED=0' in report
        return dict(re.findall(r'^([A-Z_]+)=(.*)$',report,re.M)),report
    def result(d,**kw): assert all(d.get(k)==str(v) for k,v in kw.items()),(d,kw)
    def nodes(): return [int((t/'nodes'/k).read_text()) for k in keys]
    def shown(name):print('PASS '+name)
    reset();make('large','1');d,_=run('apply')
    result(d,APPLIED_COUNT=5,IPA_WRITES=2,CPU_NETWORK_WRITES=1,RMNET_CTL_LOG_WRITES=1,PACKAGE_WRITES=1,FAILED_COUNT=0)
    assert nodes()==targets;shown('four device controls + Gaming Hub; 240 kB Binder output; three pipe FDs')
    d,_=run('apply');result(d,APPLIED_COUNT=0,KEEP_COUNT=5);shown('idempotence')
    d,_=run('rollback','ctl-log');result(d,RESTORED_COUNT=1,ROLLBACK_STATUS='COMPLETE');assert nodes()==[0,3,1,1];shown('selective rollback')
    d,_=run('rollback');result(d,RESTORED_COUNT=4,ROLLBACK_STATUS='COMPLETE');assert nodes()==orig and (t/'pkg').read_text()=='0';shown('full rollback')
    reset();make('binderbad','yes');d,report=run('apply');result(d,APPLIED_COUNT=4,PACKAGE_WRITES=0);assert 'FAILED_TRANSACTION' in report;shown('Binder failure with zero rc leaves native work independent')
    reset();make('exempt','1');d,_=run('apply');result(d,APPLIED_COUNT=4,PACKAGE_WRITES=0);shown('explicit metered allowlist')
    reset();make('packages.list',(t/'packages.list').read_text()+'com.other 10210 0 /data/foo default none\n')
    d,_=run('apply');result(d,PACKAGE_WRITES=0,APPLIED_COUNT=4);shown('shared UID')
    reset();make('adb/ultramobile_x65_unified/journal/pkg.'+pkg,'old byte-for-byte');make('adb/ultrafrost_unified/journal/ipa_scaling','old')
    make('tmp/crau168-rmnet/boot',testboot);make('tmp/crau168-rmnet/state','APPLIED')
    d,_=run('apply');result(d,APPLIED_COUNT=2,CPU_NETWORK_WRITES=0,IPA_WRITES=1,PACKAGE_WRITES=0)
    assert (t/'adb/ultramobile_x65_unified/journal'/('pkg.'+pkg)).read_text()=='old byte-for-byte';shown('legacy journals and owners')
    reset();make('sys/module/rmnet_ctl/notes/.note.gnu.build-id','wrong');make('stock/ipam.ko','wrong')
    d,_=run('apply');result(d,APPLIED_COUNT=2,RMNET_CTL_LOG_WRITES=0,IPA_WRITES=0);shown('wrong loaded note and wrong vendor ELF')
    reset();make('wrongfs.ctl-log','yes');d,_=run('apply');result(d,APPLIED_COUNT=4,RMNET_CTL_LOG_WRITES=0);shown('wrong filesystem is rejected')
    reset();make('fail.ipa-napi','yes');d,_=run('apply',rc=1);result(d,APPLIED_COUNT=0,FORWARD_CONFIRMED_COUNT=3,RESTORED_COUNT=3,ROLLBACK_STATUS='AUTOMATIC_COMPLETE');assert nodes()==orig;shown('failed write and reverse-order batch rollback')
    reset();make('binderbad_after','1');d,_=run('apply',rc=1);result(d,RESTORED_COUNT=5,ROLLBACK_STATUS='AUTOMATIC_COMPLETE')
    assert nodes()==orig and (t/'pkg').read_text()=='0';shown('Binder failure after mutation')
    reset();run('apply');make('nodes/ctl-log','2\n');d,_=run('rollback',rc=1);result(d,RESTORED_COUNT=4,ROLLBACK_STATUS='PENDING')
    assert (t/'adb/ultimate/journal/ctl-log').is_file() and nodes()[1]==2;shown('external state drift')
    reset();run('apply');make('pkgdate','2026-12-01 08:00:00');d,_=run('rollback',rc=1);result(d,RESTORED_COUNT=4,ROLLBACK_STATUS='PENDING');shown('reinstalled app identity')
    reset();run('apply');make('proc/sys/kernel/random/boot_id','77aa2211-1234-4123-8123-123412341234\n')
    d,_=run('rollback');result(d,RESTORED_COUNT=1,CPU_NETWORK_WRITES=0,IPA_WRITES=0);shown('runtime ownership expires across boots')
    reset();run('apply');J=t/'adb/ultimate/journal';I=t/'adb/ultimate/inflight';I.mkdir(mode=0o700)
    (J/'ctl-log').rename(I/'ctl-log');d,_=run('rollback','shs-stats')
    result(d,RESTORED_COUNT=2);assert not I.exists();shown('interrupted uncommitted transaction recovered first')
    reset();run('apply');J=t/'adb/ultimate/journal';I=t/'adb/ultimate/inflight';I.mkdir(mode=0o700)
    (J/'ctl-log').rename(I/'ctl-log');make('adb/ultimate/inflight/COMMIT','v1\n');(I/'COMMIT').chmod(0o600)
    d,_=run('apply');result(d,APPLIED_COUNT=0,KEEP_COUNT=5);assert not I.exists();shown('interrupted post-commit publication')
    reset();run('apply');J=t/'adb/ultimate/journal';(J/'ctl-log').write_text('v1|../../elsewhere|x|x|0|1\n')
    d,_=run('rollback','ctl-log',rc=1);result(d,ROLLBACK_STATUS='PENDING');assert nodes()==targets;shown('malformed record is retained')
    reset();run('apply');f=(t/'nodes/ctl-log');f.rename(t/'old-inode');f.write_text('1\n')
    d,_=run('rollback','ctl-log',rc=1);result(d,RESTORED_COUNT=0,ROLLBACK_STATUS='PENDING');shown('recreated node with same scalar is protected')
    reset();run('apply');
    with (t/'adb/ultimate/lock').open('a') as f:
        fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB);d,_=run('rollback',rc=1);result(d,APPLIED_COUNT=0);assert nodes()==targets
    shown('concurrent invocations excluded')
    reset();d,_=run('__private','fabricated','apply',rc=1);assert nodes()==orig;shown('fabricated namespace argument rejected before changes')
    reset();make('sys/module/rmnet_shs/parameters/DATARMNET756bdd424a','1\\n');d,_=run('apply');result(d,CPU_NETWORK_WRITES=0);shown('active SHS debugging')
    reset();make('adb/ultrabackground_unified_v7/journal.tsv','pkg|'+pkg+'|0|3');d,_=run('apply')
    result(d,PACKAGE_WRITES=0);shown('existing background policy record')
    reset();d,_=run('rollback');result(d,RESTORED_COUNT=0,ROLLBACK_STATUS='COMPLETE');shown('rollback without any previous apply')
    reset();(t/'script').write_text(c+'# modified\n');d,_=run('apply',rc=1)
    result(d,APPLIED_COUNT=0,FAILED_COUNT=1);assert nodes()==orig;shown('changed installer is rejected before writes')
