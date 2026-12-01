package br.ultraaudio.jbl320.r4;
import android.Manifest;
import android.app.Activity;
import android.bluetooth.*;
import android.bluetooth.le.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.media.*;
import android.os.*;
import android.widget.*;
import java.io.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.*;
import java.nio.charset.StandardCharsets;

public final class MainActivity extends Activity {
 static final UUID ADV=UUID.fromString("0000fddf-0000-1000-8000-00805f9b34fb"),SVC=UUID.fromString("65786365-6c70-6f69-6e74-2e636f6d0000"),TX=UUID.fromString("65786365-6c70-6f69-6e74-2e636f6d0002"),RX=UUID.fromString("65786365-6c70-6f69-6e74-2e636f6d0001"),CCC=UUID.fromString("00002902-0000-1000-8000-00805f9b34fb");
 static final String[] PERMS={Manifest.permission.BLUETOOTH_SCAN,Manifest.permission.BLUETOOTH_CONNECT};
 static final AtomicBoolean BUSY=new AtomicBoolean();
 TextView status; int pending;
 static int u(byte b){return b&255;}
 static byte[] query(){return new byte[]{(byte)0xaa,0x61,0};}
 static byte[] set(int m){if(m<0||m>2)throw new IllegalArgumentException("mode");return new byte[]{(byte)0xaa,0x63,1,(byte)m};}
 static void require(boolean b,String s)throws IOException{if(!b)throw new IOException(s);}
 static final class Identity {
  final String mac; final int battery; final boolean on,mains;
  Identity(byte[] d)throws IOException{
   require(d!=null&&d.length>=17&&u(d[0])==0xdd&&u(d[1])==0x20&&u(d[2])==1,"not Stage 320");
   StringJoiner j=new StringJoiner(":");for(int i=11;i<17;i++)j.add(String.format(Locale.ROOT,"%02X",u(d[i])));mac=j.toString();
   battery=u(d[4])&127; require(battery<=100,"battery invalid"); mains=(u(d[4])&128)!=0;on=u(d[3])==0xd0||u(d[3])==0xd4;
  }
 }
 static final class Frame { final int cmd;final byte[] p;Frame(int c,byte[] a){cmd=c;p=a;}}
 static List<Frame> frames(byte[] a)throws IOException{
  List<Frame> out=new ArrayList<>();for(int i=0;i<a.length;){
   require(a.length-i>=3&&u(a[i])==0xaa,"frame invalid");int c=u(a[i+1]),h=c>=0xe1&&c<=0xe3?4:3;
   require(a.length-i>=h,"header truncated");int n=h==4?(u(a[i+2])<<8)|u(a[i+3]):u(a[i+2]);require(n<=a.length-i-h,"payload truncated");
   out.add(new Frame(c,Arrays.copyOfRange(a,i+h,i+h+n)));i+=h+n;
  }return out;
 }
 static int bass(Frame f)throws IOException{require(f.cmd==0x62&&f.p.length==1&&u(f.p[0])<=2,"bass read invalid");return u(f.p[0]);}
 static void ack(Frame f)throws IOException{require(f.cmd==0&&f.p.length==2&&u(f.p[0])==0x63&&f.p[1]==0,"write not acknowledged");}
 public static void selftest()throws Exception{
  byte[] d=new byte[17];d[0]=(byte)0xdd;d[1]=0x20;d[2]=1;d[3]=(byte)0xd0;d[4]=100;Identity i=new Identity(d);require(i.on&&!i.mains&&i.battery==100,"identity test");
  require(Arrays.equals(set(2),new byte[]{(byte)0xaa,0x63,1,2}),"set test");
  require(bass(frames(new byte[]{(byte)0xaa,0x62,1,2}).get(0))==2,"read test");
  ack(frames(new byte[]{(byte)0xaa,0,2,0x63,0}).get(0));
  boolean bad=false;try{ack(frames(new byte[]{(byte)0xaa,0,2,0x63,(byte)255}).get(0));}catch(IOException e){bad=true;}require(bad,"rejection test");
 }
 @Override public void onCreate(Bundle b){super.onCreate(b);LinearLayout l=new LinearLayout(this);l.setOrientation(1);l.setPadding(24,24,24,24);
  status=new TextView(this);status.setText("JBL320 R4 Outdoor EQ experimental. Feche o app JBL oficial e R3.3. Musica na JBL, bateria, volume moderado. Consulte antes de aplicar.");l.addView(status);
  String[] labels={"Consultar EQ","Aplicar perfil Outdoor","Restaurar EQ anterior"};for(int i=0;i<3;i++){final int a=i;Button x=new Button(this);x.setText(labels[i]);x.setOnClickListener(new android.view.View.OnClickListener(){@Override public void onClick(android.view.View v){begin(a);}});l.addView(x);}setContentView(l);}
 void begin(int a){if(BUSY.get())return;for(String p:PERMS)if(checkSelfPermission(p)!=PackageManager.PERMISSION_GRANTED){pending=a;requestPermissions(PERMS,10);return;}start(a);}
 @Override public void onRequestPermissionsResult(int r,String[] p,int[] g){super.onRequestPermissionsResult(r,p,g);if(r==10){for(String s:PERMS)if(checkSelfPermission(s)!=PackageManager.PERMISSION_GRANTED){status.setText("BLOCKED_PERMISSION");return;}start(pending);}}
 void start(int a){if(!BUSY.compareAndSet(false,true))return;status.setText("Executando...");new Thread(new Runnable(){@Override public void run(){MainActivity.this.run(a);}},"JBL4").start();}
 String route()throws IOException{AudioManager a=getSystemService(AudioManager.class);require(a!=null,"audio manager");List<AudioDeviceInfo> ds=a.getAudioDevicesForAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build());require(ds.size()==1&&ds.get(0).getType()==AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,"ambiguous/non-A2DP route");String mac=ds.get(0).getAddress().toUpperCase(Locale.ROOT);require(BluetoothAdapter.checkBluetoothAddress(mac)&&!mac.equals("02:00:00:00:00:00"),"route address unavailable");return mac;}
 static long lastClose;
 Link connect(BluetoothAdapter a,String mac,StringBuilder log)throws Exception{
  Exception last=null;
  for(int attempt=1;attempt<=3;attempt++){
   Thread.sleep(Math.max(0,3500-(SystemClock.elapsedRealtime()-lastClose)));
   Link l=new Link(a,mac);
   try{Identity i=l.identity();require(i.on&&!i.mains,"battery mode required");l.open();log.append("CONNECT_ATTEMPT="+attempt+"\nMTU="+l.mtu+"\nMODEL=STAGE_320\nBATTERY="+i.battery+"\nMAINS="+i.mains+"\n");return l;}
   catch(Exception e){last=e;log.append("CONNECT_ATTEMPT_"+attempt+"="+e.getMessage()+"\n");l.close();}
  }throw new IOException("connection attempts exhausted",last);
 }
 Eq readEq(Link l)throws Exception{return Eq.parse(l.exchange(Eq.QUERY,0xe2).p);}
 void setEq(Link l,byte[] req)throws Exception{
  Identity i=l.identity();require(i.on&&!i.mains,"battery mode changed");
  require(req.length<=l.mtu-3,"MTU insufficient");
  Eq.ack(l.exchange(req,0).p);
 }
 void restoreEq(Link l,Eq old)throws Exception{
  if(old.preset!=Eq.CUSTOM)require(Eq.preset(old.preset).length<=l.mtu-3,"MTU insufficient for preset rollback");
  setEq(l,Eq.custom(old.bands));
  require(readEq(l).same(new Eq(Eq.CUSTOM,old.bands)),"custom restore verification failed");
  if(old.preset!=Eq.CUSTOM)setEq(l,Eq.preset(old.preset));
  require(readEq(l).same(old),"full EQ rollback readback mismatch");
 }
 void run(int action){StringBuilder log=new StringBuilder("JBL320_R4\nACTION="+action+"\n");boolean attempted=false;try{
  BluetoothManager mgr=getSystemService(BluetoothManager.class);require(mgr!=null,"manager unavailable");BluetoothAdapter a=mgr.getAdapter();require(a!=null&&a.isEnabled(),"Bluetooth off");
  String mac=route();SharedPreferences prefs=getSharedPreferences("eq_rollback",MODE_PRIVATE);String key="eq_"+mac;
  try(Link l=connect(a,mac,log)){
   int bassBefore=bass(l.exchange(query(),0x62));Eq old=readEq(l);Eq target=new Eq(Eq.CUSTOM,Eq.TARGET);
   log.append("BASS_BEFORE="+bassBefore+"\nEQ_BEFORE="+old.encode()+"\nBACKUP_PRESENT="+prefs.contains(key)+"\n");
   if(action==1){
    require(bassBefore==2,"Punchy must already be active from R33");
    require(!prefs.contains(key),"existing backup: restore first");
    if(old.same(target)){log.append("RESULT=ALREADY_TARGET\n");}
    else{
     if(old.preset!=Eq.CUSTOM)require(Eq.preset(old.preset).length<=l.mtu-3,"cannot guarantee preset rollback with current MTU");
     require(prefs.edit().putString(key,old.encode()).commit(),"backup commit failed");log.append("BACKUP_COMMITTED=1\nEQ_BACKUP="+old.encode()+"\n");
     attempted=true;setEq(l,Eq.custom(Eq.TARGET));
     require(readEq(l).same(target),"EQ readback mismatch");
     require(bass(l.exchange(query(),0x62))==bassBefore,"bass changed externally");
     log.append("EQ_AFTER="+target.encode()+"\nRESULT=OUTDOOR_EQ_ACK_READBACK_OK\n");
    }
   }else if(action==2){
    require(prefs.contains(key),"no R4 EQ backup");
    Eq prev=Eq.decode(prefs.getString(key,""));attempted=true;restoreEq(l,prev);
    require(prefs.edit().remove(key).commit(),"backup clear failed");log.append("EQ_AFTER="+prev.encode()+"\nRESULT=EQ_ROLLBACK_READBACK_OK\n");
   }else log.append("RESULT=QUERY_OK\n");
  }
 }catch(Exception e){log.append("BLOCKED="+e.getClass().getSimpleName()+": "+e.getMessage()+"\n");if(attempted)log.append("STATE_MAY_HAVE_CHANGED_BACKUP_RETAINED_USE_RESTAURAR\n");else log.append("EQ_WRITE_NOT_ATTEMPTED\n");}
 finally{log.append("VOLUME_WRITES=0\nANDROID_AUDIO_WRITES=0\nULTRADSP_WRITES=0\nR6_WRITES=0\nBASS_WRITES=0\nSPL_MEASURED=0\n");try{try(FileOutputStream o=new FileOutputStream(new File(getFilesDir(),"result.txt"))){o.write(log.toString().getBytes(StandardCharsets.UTF_8));o.getFD().sync();}}catch(Exception e){log.append("PRIVATE_LOG_FAILED\n");}
  try{String name="JBL320_R4_"+System.currentTimeMillis()+".txt";ContentValues v=new ContentValues();v.put(android.provider.MediaStore.MediaColumns.DISPLAY_NAME,name);v.put(android.provider.MediaStore.MediaColumns.MIME_TYPE,"text/plain");v.put(android.provider.MediaStore.MediaColumns.RELATIVE_PATH,Environment.DIRECTORY_DOWNLOADS);v.put(android.provider.MediaStore.MediaColumns.IS_PENDING,1);android.net.Uri uri=getContentResolver().insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI,v);require(uri!=null,"export failed");try{try(OutputStream o=getContentResolver().openOutputStream(uri)){require(o!=null,"export stream");o.write(log.toString().getBytes(StandardCharsets.UTF_8));}ContentValues done=new ContentValues();done.put(android.provider.MediaStore.MediaColumns.IS_PENDING,0);getContentResolver().update(uri,done,null,null);log.append("RELATORIO=Download/"+name+"\n");}catch(Exception e){getContentResolver().delete(uri,null,null);throw e;}}catch(Exception e){log.append("DOWNLOAD_EXPORT_FAILED\n");}String s=log.toString();runOnUiThread(new Runnable(){@Override public void run(){status.setText(s);BUSY.set(false);}});}}
 final class Link implements AutoCloseable{
  final BluetoothAdapter a;final String expected;BluetoothDevice peer;BluetoothGatt g;BluetoothGattCharacteristic tx,rx;
  final BlockingQueue<Integer> conn=new LinkedBlockingQueue<>(),serv=new LinkedBlockingQueue<>(),desc=new LinkedBlockingQueue<>(),wr=new LinkedBlockingQueue<>(),mtus=new LinkedBlockingQueue<>(); final CountDownLatch closed=new CountDownLatch(1); volatile int mtu=23;
  final BlockingQueue<Frame> msgs=new ArrayBlockingQueue<>(64);volatile boolean disconnected,invalid;
  Link(BluetoothAdapter a,String m){this.a=a;expected=m;}
  Identity identity()throws Exception{
   require(route().equals(expected),"route changed");BluetoothLeScanner sc=a.getBluetoothLeScanner();require(sc!=null,"scanner unavailable");ArrayBlockingQueue<ScanResult> found=new ArrayBlockingQueue<>(1);
   ScanCallback cb=new ScanCallback(){@Override public void onScanResult(int type,ScanResult r){try{if(r.getScanRecord()!=null&&new Identity(r.getScanRecord().getServiceData(new ParcelUuid(ADV))).mac.equals(expected))found.offer(r);}catch(Exception ignored){}}};
   sc.startScan(Collections.singletonList(new ScanFilter.Builder().setServiceData(new ParcelUuid(ADV),new byte[]{(byte)0xdd,0x20,1}).build()),new ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(),cb);
   ScanResult hit;try{hit=found.poll(12,TimeUnit.SECONDS);}finally{sc.stopScan(cb);}require(hit!=null,"matching fresh advertisement absent");
   if(g==null)peer=hit.getDevice();else require(peer.getAddress().equals(hit.getDevice().getAddress()),"BLE address changed");
   return new Identity(hit.getScanRecord().getServiceData(new ParcelUuid(ADV)));
  }
  final BluetoothGattCallback cb=new BluetoothGattCallback(){
   @Override public void onConnectionStateChange(BluetoothGatt b,int s,int state){if(s==0&&state==BluetoothProfile.STATE_CONNECTED)conn.offer(0);else{disconnected=true;conn.offer(s==0?-state-1:s);if(state==BluetoothProfile.STATE_DISCONNECTED)closed.countDown();}}
   @Override public void onMtuChanged(BluetoothGatt b,int m,int s){if(s==0&&m>=23)mtu=m;mtus.offer(s);}
   @Override public void onServicesDiscovered(BluetoothGatt b,int s){serv.offer(s);}
   @Override public void onDescriptorWrite(BluetoothGatt b,BluetoothGattDescriptor d,int s){if(d.getUuid().equals(CCC))desc.offer(s);}
   @Override public void onCharacteristicWrite(BluetoothGatt b,BluetoothGattCharacteristic c,int s){if(c.getUuid().equals(TX))wr.offer(s);}
   @Override public void onCharacteristicChanged(BluetoothGatt b,BluetoothGattCharacteristic c,byte[] v){if(c.getUuid().equals(RX))try{for(Frame f:frames(v))if(!msgs.offer(f))invalid=true;}catch(Exception e){invalid=true;}}
  };
  void ok(BlockingQueue<Integer> q,String op)throws Exception{Integer n=q.poll(7,TimeUnit.SECONDS);require(n!=null&&n==0&&!disconnected,op+" failed "+n);}
  void open()throws Exception{require(peer!=null,"peer missing");g=peer.connectGatt(MainActivity.this,false,cb,BluetoothDevice.TRANSPORT_LE);require(g!=null,"connect null");ok(conn,"connect");long when=SystemClock.elapsedRealtime();if(g.requestMtu(185)){Integer m=mtus.poll(7,TimeUnit.SECONDS);require(m!=null&&!disconnected,"MTU callback timeout");}require(g.discoverServices(),"discover rejected");ok(serv,"discover");BluetoothGattService s=g.getService(SVC);require(s!=null,"service missing");tx=s.getCharacteristic(TX);rx=s.getCharacteristic(RX);require(tx!=null&&rx!=null&&(tx.getProperties()&BluetoothGattCharacteristic.PROPERTY_WRITE)!=0&&(rx.getProperties()&BluetoothGattCharacteristic.PROPERTY_NOTIFY)!=0,"properties");BluetoothGattDescriptor d=rx.getDescriptor(CCC);require(d!=null&&g.setCharacteristicNotification(rx,true),"notification setup");require(g.writeDescriptor(d,BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)==BluetoothStatusCodes.SUCCESS,"descriptor rejected");ok(desc,"subscribe");Thread.sleep(Math.max(0,2500-(SystemClock.elapsedRealtime()-when)));}
  Frame exchange(byte[] req,int code)throws Exception{require(g!=null&&!invalid&&!disconnected&&route().equals(expected),"link/route changed");require(Arrays.equals(req,query())||Arrays.equals(req,Eq.QUERY)||(req.length>=4&&u(req[0])==0xaa&&u(req[1])==0xe3&&code==0),"command not allowed");msgs.clear();wr.clear();require(g.writeCharacteristic(tx,req,BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT)==BluetoothStatusCodes.SUCCESS,"write rejected");ok(wr,"write");long end=SystemClock.elapsedRealtime()+6000;while(SystemClock.elapsedRealtime()<end){require(!disconnected&&!invalid,"invalid link");Frame f=msgs.poll(Math.max(1,end-SystemClock.elapsedRealtime()),TimeUnit.MILLISECONDS);if(f==null)break;if(f.cmd==code&&(code!=0||(f.p.length==2&&u(f.p[0])==u(req[1]))))return f;}throw new IOException("response timeout");}
  @Override public void close(){if(g!=null){try{g.disconnect();try{closed.await(3,TimeUnit.SECONDS);}catch(InterruptedException e){Thread.currentThread().interrupt();}}catch(Exception ignored){}finally{try{g.close();}finally{g=null;lastClose=SystemClock.elapsedRealtime();}}}}
 }
}
