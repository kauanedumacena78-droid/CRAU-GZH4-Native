import android.media.audiofx.AudioEffect;
import android.media.audiofx.DynamicsProcessing;
import android.os.SystemClock;
import java.io.*;
import java.util.UUID;
public final class JblR5 {
 static void check(boolean x,String s){if(!x)throw new IllegalStateException(s);}
 static void eq(float a,float b,String n){check(Math.abs(a-b)<0.05f,n+" expected="+b+" got="+a);}
 static final float[] C={70f,180f,2000f,20000f};
 static final float[] G={-6f,-1.5f,0f,0f}, T={-18f,-12f,-8f,-8f}, R={2f,1.6f,1.3f,1.3f};
 static final float[] A={12f,12f,8f,6f}, REL={180f,150f,110f,100f};
 static DynamicsProcessing.Config config(){
  DynamicsProcessing.Config c=new DynamicsProcessing.Config.Builder(DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,2,true,4,true,4,false,0,true).setPreferredFrameDuration(40f).build();
  c.setInputGainAllChannelsTo(-1.5f);
  for(int i=0;i<4;i++){
   c.setPreEqBandAllChannelsTo(i,new DynamicsProcessing.EqBand(true,C[i],G[i]));
   c.setMbcBandAllChannelsTo(i,new DynamicsProcessing.MbcBand(true,C[i],A[i],REL[i],R[i],T[i],3f,-90f,1f,0f,0f));
  }
  c.setLimiterAllChannelsTo(new DynamicsProcessing.Limiter(true,true,0,1f,100f,10f,-1.5f,0f));
  return c;
 }
 static void verify(DynamicsProcessing d){
  check(d.hasControl()&&d.getChannelCount()==2,"control or channel count");
  DynamicsProcessing.Config c=d.getConfig();
  check(c.isPreEqInUse()&&c.getPreEqBandCount()==4&&c.isMbcInUse()&&c.getMbcBandCount()==4&&!c.isPostEqInUse()&&c.isLimiterInUse(),"architecture");
  for(int k=0;k<2;k++){
   eq(d.getInputGainByChannelIndex(k),-1.5f,"input");
   check(d.getPreEqByChannelIndex(k).isEnabled()&&d.getMbcByChannelIndex(k).isEnabled(),"stage disabled");
   for(int i=0;i<4;i++){
    DynamicsProcessing.EqBand e=d.getPreEqBandByChannelIndex(k,i);check(e.isEnabled(),"eq band disabled");eq(e.getCutoffFrequency(),C[i],"eq cutoff");eq(e.getGain(),G[i],"eq gain");
    DynamicsProcessing.MbcBand b=d.getMbcBandByChannelIndex(k,i);check(b.isEnabled(),"mbc disabled");eq(b.getCutoffFrequency(),C[i],"mbc cutoff");eq(b.getRatio(),R[i],"ratio");eq(b.getThreshold(),T[i],"threshold");eq(b.getAttackTime(),A[i],"attack");eq(b.getReleaseTime(),REL[i],"release");eq(b.getKneeWidth(),3f,"knee");eq(b.getNoiseGateThreshold(),-90f,"gate");eq(b.getExpanderRatio(),1f,"expander");eq(b.getPreGain(),0f,"preGain");eq(b.getPostGain(),0f,"postGain");
   }
   DynamicsProcessing.Limiter l=d.getLimiterByChannelIndex(k);check(l.isEnabled()&&l.getLinkGroup()==0,"limiter disabled/link");eq(l.getAttackTime(),1f,"lim attack");eq(l.getReleaseTime(),100f,"lim release");eq(l.getRatio(),10f,"lim ratio");eq(l.getThreshold(),-1.5f,"lim threshold");eq(l.getPostGain(),0f,"lim makeup");
  }
 }
 static long lease(File f)throws Exception{try(BufferedReader b=new BufferedReader(new FileReader(f))){return Long.parseLong(b.readLine());}}
 static boolean alive(File f,File stop){try{long age=SystemClock.elapsedRealtime()/1000-lease(f);return !stop.exists()&&age>=0&&age<=5;}catch(Exception e){return false;}}
 public static void main(String[] argv)throws Exception{
  check(argv.length==2,"arguments");int session=Integer.parseInt(argv[0]);check(session>0,"global session forbidden");
  File root=new File(argv[1]),permit=new File(root,"permit"),stop=new File(root,"stop"),heartbeat=new File(root,"heartbeat");
  DynamicsProcessing d=null;boolean enabled=false;int rc=0;
  try{
   check(alive(heartbeat,stop),"lease missing");
   int count=0;AudioEffect.Descriptor desc=null;
   for(AudioEffect.Descriptor x:AudioEffect.queryEffects())if(AudioEffect.EFFECT_TYPE_DYNAMICS_PROCESSING.equals(x.type)){count++;desc=x;}
   check(count==1,"unique DynamicsProcessing implementation required: "+count);
   System.out.println("FACTORY_UUID="+desc.uuid);
   d=new DynamicsProcessing(0,session,config());check(d.hasControl()&&!d.getEnabled(),"effect not exclusively disabled");
   verify(d);System.out.println("EFFECT_ID="+d.getId());System.out.println("CONFIG_READBACK_OK=1");System.out.flush();
   long deadline=SystemClock.elapsedRealtime()+12000;
   while(!permit.exists()&&alive(heartbeat,stop)&&SystemClock.elapsedRealtime()<deadline)Thread.sleep(100);
   check(permit.exists()&&alive(heartbeat,stop),"enable gate refused");
   check(d.setEnabled(true)==AudioEffect.SUCCESS&&d.getEnabled(),"enable failed");enabled=true;verify(d);System.out.println("ENABLED=1");System.out.flush();
   long next=SystemClock.elapsedRealtime()+5000;
   while(alive(heartbeat,stop)){check(d.hasControl()&&d.getEnabled(),"control lost");if(SystemClock.elapsedRealtime()>=next){verify(d);next=SystemClock.elapsedRealtime()+5000;}Thread.sleep(100);}
  }catch(Throwable t){System.out.println("ERROR="+t);rc=1;}
  finally{if(d!=null){try{if(d.hasControl()){int x=d.setEnabled(false);System.out.println("DISABLE_OK="+(x==AudioEffect.SUCCESS&&!d.getEnabled()?1:0));}else System.out.println("DISABLE_OK=0");}catch(Throwable t){System.out.println("DISABLE_OK=0 "+t);rc=1;}finally{try{d.release();System.out.println("RELEASED=1");}catch(Throwable t){System.out.println("RELEASED=0");rc=1;}}}}
  System.exit(rc);
 }
}
