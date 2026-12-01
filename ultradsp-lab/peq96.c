/* UltraDSP V8 native PEQ laboratory, 96 kHz coefficient set.
 * Independent benchmark only. Not the live Maximum Immersion 12.5 effect.
 * No Android service, Bluetooth, sysfs or device writes. */
#include <stddef.h>
#include <stdint.h>
static const double coeff[10][5] = {
{0.99844075152564371,-1.9885151933444545,0.99010865566836126,-1.9885000768259529,0.98856452371250669},
{0.99984137382650784,-1.996770981283926,0.99693546236495401,-1.996770981283926,0.99677683619146196},
{0.99783331983331558,-1.9825285532546624,0.98484057059599917,-1.9825285532546624,0.98267389042931474},
{1.0044539747348749,-1.9678712549488429,0.96464242310017367,-1.9678712549488429,0.96909639783504875},
{1.0136632814265727,-1.8703494684072051,0.87457831421804766,-1.8703494684072051,0.88824159564462035},
{1.0075274327502914,-1.8872992323185598,0.94933082853877671,-1.8872992323185598,0.95685826128906804},
{0.97647404325297804,-1.7456254069268284,0.9071581402268284,-1.7456254069268284,0.88363218347965933},
{1.0115356189418372,-1.7595759538685041,0.93025782334449381,-1.7595759538685041,0.94179344228633122},
{0.98847071584572654,-1.5379342731638328,0.77726295466815576,-1.5379342731638328,0.76573367051388253},
{0.93098346108537811,-1.0126244781699372,0.35953810903245564,-1.1237261662664912,0.4016232582143881}};
typedef struct {double z[2][10][2];uint64_t clips,invalid;} udsp_state;
#define API __attribute__((visibility("default")))
API void udsp_lab_reset(udsp_state *s) {
 if(!s)return;
 for(unsigned c=0;c<2;c++)for(unsigned i=0;i<10;i++)s->z[c][i][0]=s->z[c][i][1]=0;
 s->clips=s->invalid=0;
}
static double run(udsp_state *s,unsigned c,double x) {
 if(!__builtin_isfinite(x)){s->invalid++;x=0;}
 if(x>1){s->invalid++;x=1;}else if(x< -1){s->invalid++;x=-1;}
 x*=0.42169650342858223;
 for(unsigned i=0;i<10;i++){
  const double *p=coeff[i];double *z=s->z[c][i];double y=p[0]*x+z[0];
  z[0]=p[1]*x-p[3]*y+z[1];z[1]=p[2]*x-p[4]*y;
  if(z[0]<1e-28&&z[0]>-1e-28)z[0]=0;
  if(z[1]<1e-28&&z[1]>-1e-28)z[1]=0;
  x=y;
 }
 if(!__builtin_isfinite(x)){s->invalid++;for(unsigned i=0;i<10;i++)s->z[c][i][0]=s->z[c][i][1]=0;return 0;}
 if(x>1){s->clips++;x=1;}else if(x< -1){s->clips++;x=-1;}
 return x;
}
API int udsp_lab_process(udsp_state *s,float *pcm,size_t frames) {
 if(!s||!pcm||frames>SIZE_MAX/2)return -1;
 for(size_t n=0;n<frames;n++)for(unsigned c=0;c<2;c++)pcm[2*n+c]=(float)run(s,c,pcm[2*n+c]);
 return 0;
}
#ifdef UDSP_SELFTEST
#include <math.h>
#include <stdio.h>
#include <string.h>
#define N 9600
static float a[N*2],b[N*2];
#define CHECK(x) do{if(!(x)){fprintf(stderr,"FAIL line %d\n",__LINE__);return 1;}}while(0)
int main(void){
 udsp_state s,t;udsp_lab_reset(&s);udsp_lab_reset(&t);
 CHECK(udsp_lab_process(NULL,a,1)==-1);
 for(unsigned n=0;n<N;n++)a[2*n]=(float)((int)(n%31)-15)/32;
 memcpy(b,a,sizeof a);
 CHECK(udsp_lab_process(&s,a,N)==0);
 CHECK(udsp_lab_process(&t,b,137)==0);
 CHECK(udsp_lab_process(&t,b+274,N-137)==0);
 CHECK(memcmp(a,b,sizeof a)==0);
 for(unsigned n=0;n<N;n++){CHECK(isfinite(a[2*n])&&fabsf(a[2*n])<=1);CHECK(a[2*n+1]==0);}
 CHECK(s.clips==0&&s.invalid==0);
 udsp_lab_reset(&s);a[0]=NAN;a[1]=INFINITY;
 CHECK(udsp_lab_process(&s,a,1)==0&&s.invalid==2&&a[0]==0&&a[1]==0);
 puts("PASS: block equivalence, channel isolation, finite output, NaN/Inf handling, no clipping on test signal");
 return 0;
}
#endif
