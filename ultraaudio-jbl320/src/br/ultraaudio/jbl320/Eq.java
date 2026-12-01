package br.ultraaudio.jbl320.r4;
import java.io.IOException;
import java.util.Arrays;
public final class Eq {
 public static final int CUSTOM=0xc1;
 static final byte[] QUERY={(byte)0xaa,(byte)0xe1,0,0};
 static final int[] TARGET={-3,0,0,0,0};
 static void check(boolean v,String s)throws IOException{if(!v)throw new IOException(s);}
 static int u(byte b){return b&255;}
 final int preset;final int[] bands;
 Eq(int p,int[] b)throws IOException{check(p==CUSTOM||presetPayload(p)!=null,"unsupported EQ preset");check(b.length==5,"invalid bands");for(int v:b)check(v>=-6&&v<=6,"invalid EQ gain");preset=p;bands=b.clone();}
 static Eq parse(byte[] p)throws IOException{
  check(p.length==14&&u(p[1])==CUSTOM&&p[2]==6&&p[3]==5,"unexpected EQ payload");
  int[] b=new int[5];boolean[] seen=new boolean[5];for(int i=4;i<14;i+=2){int n=u(p[i])-1;check(n>=0&&n<5&&!seen[n],"invalid EQ band ID");seen[n]=true;b[n]=p[i+1];}
  return new Eq(u(p[0]),b);
 }
 static byte[] hex(String s){byte[] b=new byte[s.length()/2];for(int i=0;i<b.length;i++)b[i]=(byte)Integer.parseInt(s.substring(2*i,2*i+2),16);return b;}
 // Preset definitions from public Stage 320 protocol documentation; no invented coefficients.
 static byte[] presetPayload(int p){switch(p){case 0x06:return hex("06050000bb80010000000042c800003f8000000100000000447a00003f800000010000000044fa00003f800000010000000045dac0003f8000000100000000461c40003f800000");case 0x0A:return hex("0a050000bb800040800000431600003f3333330100000000437a00003f800000014040000044fa00003f8000000240000000459c40003f3333330100000000461c40003f800000");case 0x03:return hex("03050000bb8000c0a0000042a000003f0000000140800000447a00003f8000000140800000457a00003f80000001c0000000460ca0003f3333330300000000460ca0003f333333");case 0x0B:return hex("0b050000bb8000c0800000434800003f0000000100000000447a00003f80000001c040000044bb80003f80000002c040000045bb80003f0000000300000000461c40003f333333");default:return null;}}
 static byte[] frame(byte[] p){byte[] a=new byte[p.length+4];a[0]=(byte)0xaa;a[1]=(byte)0xe3;a[2]=(byte)(p.length>>8);a[3]=(byte)p.length;System.arraycopy(p,0,a,4,p.length);return a;}
 static byte[] custom(int[] b)throws IOException{new Eq(CUSTOM,b);byte[] p=new byte[13];p[0]=(byte)CUSTOM;p[1]=6;p[2]=5;for(int i=0;i<5;i++){p[3+2*i]=(byte)(i+1);p[4+2*i]=(byte)b[i];}return frame(p);}
 static byte[] preset(int p)throws IOException{byte[] a=presetPayload(p);check(a!=null,"unsupported preset");return frame(a);}
 String encode(){StringBuilder s=new StringBuilder().append(preset);for(int v:bands)s.append(',').append(v);return s.toString();}
 static Eq decode(String s)throws IOException{try{String[] a=s.split(",",-1);check(a.length==6,"backup format");int[] b=new int[5];for(int i=0;i<5;i++)b[i]=Integer.parseInt(a[i+1]);return new Eq(Integer.parseInt(a[0]),b);}catch(NumberFormatException e){throw new IOException("invalid backup",e);}}
 boolean same(Eq o){return preset==o.preset&&Arrays.equals(bands,o.bands);}
 static void ack(byte[] p)throws IOException{check(p.length==2&&u(p[0])==0xe3&&p[1]==0,"EQ ACK failed");}
 public static void main(String[] args)throws Exception{
  Eq e=parse(hex("c1c1060501fd0200030004000500"));check(e.same(new Eq(CUSTOM,TARGET)),"parse");
  check(Arrays.equals(custom(TARGET),hex("aae3000dc1060501fd0200030004000500")),"custom frame");
  check(e.same(decode(e.encode())),"backup roundtrip");ack(hex("e300"));
  for(int p:new int[]{6,10,3,11}){byte[] a=preset(p);check(a.length==75&&u(a[4])==p,"preset frame");}
  boolean fail=false;try{parse(hex("c1c1060501fd0100030004000500"));}catch(IOException ex){fail=true;}check(fail,"duplicate band rejected");
  fail=false;try{ack(hex("e3ff"));}catch(IOException ex){fail=true;}check(fail,"bad ack rejected");
  System.out.println("EQ_CODEC_TEST=PASS");
 }
}
