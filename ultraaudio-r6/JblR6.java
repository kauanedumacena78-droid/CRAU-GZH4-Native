import android.media.audiofx.AudioEffect;
import android.media.audiofx.DynamicsProcessing;
import android.os.SystemClock;
import java.io.*;
import java.util.UUID;
public final class JblR6 {
 static void check(boolean x,String s){if(!x)throw new IllegalStateException(s);}
 static void eq(float a,float b,String n){check(Math.abs(a-b)<0.05f,n+" expected="+b+" got="+a);}
 static final float[] C={50f,100f,2500f,20000f};
 static final float[] G={-6f,-1f,0f,0f};
 static DynamicsProcessing.Config config(){
  DynamicsProcessing.Config c=new DynamicsProcessing.Config.Builder(DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,2,true,4,false,0,false,0,true).setPreferredFrameDuration(40f).build();
  c.setInputGainAllChannelsTo(0f);
  for(int i=0;i<4;i++)c.setPreEqBandAllChannelsTo(i,new DynamicsProcessing.EqBand(true,C[i],G[i]));
  c.setLimiterAllChannelsTo(new DynamicsProcessing.Limiter(true,true,0,1f,100f,10f,-1f,0f));
  return c;
 }
 static void verify(DynamicsProcessing d){
  check(d.hasControl()&&d.getChannelCount()==2,"control or channel count");
  DynamicsProcessing.Config c=d.getConfig();
  check(c.isPreEqInUse()&&c.getPreEqBandCount()==4&&!c.isMbcInUse()&&c.getMbcBandCount()==0&&!c.isPostEqInUse()&&c.isLimiterInUse(),"architecture");
  for(int k=0;k<2;k++){
   eq(d.getInputGainByChannelIndex(k),0f,"input");
   check(d.getPreEqByChannelIndex(k).isEnabled(),"stage disabled");
   for(int i=0;i<4;i++){
    DynamicsProcessing.EqBand e=d.getPreEqBandByChannelIndex(k,i);check(e.isEnabled(),"eq band disabled");eq(e.getCutoffFrequency(),C[i],"eq cutoff");eq(e.getGain(),G[i],"eq gain");
   }
   DynamicsProcessing.Limiter l=d.getLimiterByChannelIndex(k);check(l.isEnabled()&&l.getLinkGroup()==0,"limiter disabled/link");eq(l.getAttackTime(),1f,"lim attack");eq(l.getReleaseTime(),100f,"lim release");eq(l.getRatio(),10f,"lim ratio");eq(l.getThreshold(),-1f,"lim threshold");eq(l.getPostGain(),0f,"lim makeup");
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
   check(count==1,"unique DynamicsProcessing implementation required: "+count);check(desc.uuid.equals(UUID.fromString("e0e6539b-1781-7261-676f-6d7573696340")),"factory changed");
   System.out.println("FACTORY_UUID="+desc.uuid);
   d=new DynamicsProcessing(0,session,config());check(d.hasControl()&&!d.getEnabled(),"effect not exclusively disabled");
   verify(d);System.out.println("EFFECT_ID="+d.getId());System.out.println("CONFIG_READBACK_OK=1");System.out.flush();
   long deadline=SystemClock.elapsedRealtime()+12000;
   while(!permit.exists()&&alive(heartbeat,stop)&&SystemClock.elapsedRealtime()<deadline)Thread.sleep(100);
   check(permit.exists()&&alive(heartbeat,stop),"enable gate refused");
   check(d.setEnabled(true)==AudioEffect.SUCCESS&&d.getEnabled(),"enable failed");enabled=true;verify(d);System.out.println("ENABLED=1");System.out.println("MBC_IN_USE=0 INPUT_GAIN_DB=0 LIMITER_THRESHOLD_DB=-1");System.out.flush();
   long next=SystemClock.elapsedRealtime()+5000;
   while(alive(heartbeat,stop)){check(d.hasControl()&&d.getEnabled(),"control lost");if(SystemClock.elapsedRealtime()>=next){verify(d);next=SystemClock.elapsedRealtime()+5000;}Thread.sleep(100);}
  }catch(Throwable t){System.out.println("ERROR="+t);rc=1;}
  finally{if(d!=null){try{if(d.hasControl()){int x=d.setEnabled(false);System.out.println("DISABLE_OK="+(x==AudioEffect.SUCCESS&&!d.getEnabled()?1:0));}else System.out.println("DISABLE_OK=0");}catch(Throwable t){System.out.println("DISABLE_OK=0 "+t);rc=1;}finally{try{d.release();System.out.println("RELEASED=1");}catch(Throwable t){System.out.println("RELEASED=0");rc=1;}}}}
  System.exit(rc);
 }
}
