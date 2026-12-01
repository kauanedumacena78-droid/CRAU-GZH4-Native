/* Offline NEON comparison of the existing V8 lab only.
 * Does not load an effect, modify Android settings or play audio.
 * Compile with -ffp-contract=off; no fast-math. */
#define _POSIX_C_SOURCE 200809L
#include "peq96.c"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#if !defined(__aarch64__)
#error "ARM64 required"
#endif
#include <arm_neon.h>

typedef struct {
 float64x2_t z1[10],z2[10];
 uint64_t clips,invalid;
} neon_state;
static void reset_neon(neon_state *s) {
 for(unsigned i=0;i<10;i++) s->z1[i]=s->z2[i]=vdupq_n_f64(0.0);
 s->clips=s->invalid=0;
}
static double sanitize(neon_state *s,double x) {
 if(!isfinite(x)){s->invalid++;return 0;}
 if(x>1){s->invalid++;return 1;}
 if(x< -1){s->invalid++;return -1;}
 return x;
}
static double finish(neon_state *s,unsigned c,double x) {
 if(!isfinite(x)){
  s->invalid++;
  for(unsigned i=0;i<10;i++){
   double a[2],b[2];
   vst1q_f64(a,s->z1[i]);vst1q_f64(b,s->z2[i]);
   a[c]=b[c]=0;
   s->z1[i]=vld1q_f64(a);s->z2[i]=vld1q_f64(b);
  }
  return 0;
 }
 if(x>1){s->clips++;return 1;}
 if(x< -1){s->clips++;return -1;}
 return x;
}
static float64x2_t tiny_zero(float64x2_t x) {
 return vbslq_f64(vcltq_f64(vabsq_f64(x),vdupq_n_f64(1e-28)),vdupq_n_f64(0),x);
}
static void process_neon(neon_state *s,float *pcm,size_t frames) {
 for(size_t n=0;n<frames;n++){
  double v[2]={sanitize(s,pcm[2*n]),sanitize(s,pcm[2*n+1])};
  float64x2_t x=vmulq_n_f64(vld1q_f64(v),0.42169650342858223);
  for(unsigned i=0;i<10;i++){
   const double *p=coeff[i];
   float64x2_t y=vaddq_f64(vmulq_n_f64(x,p[0]),s->z1[i]);
   s->z1[i]=tiny_zero(vaddq_f64(vsubq_f64(vmulq_n_f64(x,p[1]),vmulq_n_f64(y,p[3])),s->z2[i]));
   s->z2[i]=tiny_zero(vsubq_f64(vmulq_n_f64(x,p[2]),vmulq_n_f64(y,p[4])));
   x=y;
  }
  vst1q_f64(v,x);
  pcm[2*n]=(float)finish(s,0,v[0]);
  pcm[2*n+1]=(float)finish(s,1,v[1]);
 }
}
#define FRAMES 9600
static float original[2*FRAMES],a[2*FRAMES],b[2*FRAMES];
#define REQUIRE(c) do{if(!(c)){fprintf(stderr,"FAIL line %d\n",__LINE__);return 1;}}while(0)
static uint32_t rng=UINT32_C(0x917fc221);
static float sample(void) {
 rng^=rng<<13;rng^=rng>>17;rng^=rng<<5;
 return (float)((double)(rng>>8)/8388608.0-1.0);
}
static uint64_t ns(void){
 struct timespec t;
 if(clock_gettime(CLOCK_THREAD_CPUTIME_ID,&t)!=0){perror("clock_gettime");exit(2);}
 return (uint64_t)t.tv_sec*UINT64_C(1000000000)+(uint64_t)t.tv_nsec;
}
static volatile double guard;
static int compare(unsigned mode){
 udsp_state scalar;neon_state vector;
 udsp_lab_reset(&scalar);reset_neon(&vector);
 for(size_t i=0;i<2*FRAMES;i++) original[i]=sample();
 if(mode==1){memset(original,0,sizeof original);original[0]=1;}
 if(mode==2){original[0]=NAN;original[1]=INFINITY;original[2]=2;original[3]=-2;}
 if(mode==3){for(size_t i=0;i<2*FRAMES;i++) original[i]=(i%4<2)?1.0f:-1.0f;}
 if(mode==4){memset(original,0,sizeof original);original[0]=1e-25f;original[1]=-1e-25f;}
 memcpy(a,original,sizeof a);memcpy(b,original,sizeof b);
 REQUIRE(udsp_lab_process(&scalar,a,FRAMES)==0);
 for(size_t i=0;i<FRAMES;){size_t k=(i%137)+1;if(k>FRAMES-i)k=FRAMES-i;process_neon(&vector,b+2*i,k);i+=k;}
 double maxerr=0;
 for(size_t i=0;i<2*FRAMES;i++){
  REQUIRE(isfinite(a[i])&&isfinite(b[i]));
  REQUIRE(fabsf(b[i])<=1);
  double d=fabs((double)a[i]-b[i]);if(d>maxerr)maxerr=d;
 }
 printf("CASE=%u MAX_ABS_ERROR=%.17g BITWISE_EQUAL=%d CLIPS=%llu INVALID=%llu\n",mode,maxerr,memcmp(a,b,sizeof a)==0,(unsigned long long)vector.clips,(unsigned long long)vector.invalid);
 REQUIRE(maxerr==0&&scalar.clips==vector.clips&&scalar.invalid==vector.invalid);
 if(mode==1)for(size_t i=0;i<FRAMES;i++)REQUIRE(b[2*i+1]==0);
 return 0;
}
int main(int argc,char **argv){
 if(argc>2||(argc==2&&strcmp(argv[1],"--bench")!=0))return 2;
 for(unsigned i=0;i<5;i++)if(compare(i))return 1;
 puts("PASS_NEON_EQUIVALENCE=1");
 if(argc==1)return 0;
 for(size_t i=0;i<2*FRAMES;i++)original[i]=sample();
 /* Interleave measurements; copies and resets excluded from CPU time.
    No speed threshold: the real phone, not an emulator, decides. */
 for(unsigned round=0;round<5;round++){
  uint64_t st=0,vt=0;
  for(unsigned rep=0;rep<20;rep++){
   for(unsigned order=0;order<2;order++){
    unsigned v=(rep+order)&1U;
    memcpy(a,original,sizeof a);
    if(v){neon_state s;reset_neon(&s);uint64_t t=ns();process_neon(&s,a,FRAMES);vt+=ns()-t;}
    else{udsp_state s;udsp_lab_reset(&s);uint64_t t=ns();REQUIRE(udsp_lab_process(&s,a,FRAMES)==0);st+=ns()-t;}
    guard+=a[2*(rep%FRAMES)];
   }
  }
  REQUIRE(st&&vt);
  printf("ROUND=%u SCALAR_CPU_NS=%llu NEON_CPU_NS=%llu SCALAR_OVER_NEON=%.4f\n",round,(unsigned long long)st,(unsigned long long)vt,(double)st/vt);
 }
 puts("SCOPE=LAB_V8_ONLY_NOT_LIVE_DSP_NO_POWER_MEASUREMENT");
 return 0;
}
