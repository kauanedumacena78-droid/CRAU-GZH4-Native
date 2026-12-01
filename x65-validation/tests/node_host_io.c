/* Linux-only integration fixture. Maps release syscall numbers to files in a
 * temporary directory. The release does not contain these hooks. */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#include <errno.h>

extern int node_main(int,char **);
static char key[32];
static int magic;
static int fault(const char *base,const char *flag) {
    char p[2048]; snprintf(p,sizeof p,"%s/%s.%s",base,flag,key);
    return access(p,F_OK)==0;
}
long linux_call(long n,long a,long b,long c,long d,long e,long f) {
    const char *base=getenv("X65_FIX"); char p[2048];
    struct stat s; unsigned long *buf=(unsigned long*)b;
    (void)d;(void)e;(void)f;
    if(!base)return -22;
    switch(n) {
    case 56: {
        const char *path=(const char*)b;
        if(!strcmp(path,"/sys/module/rmnet_shs/parameters/DATARMNET58b009b16b")) strcpy(key,"shs-stats");
        else if(strstr(path,"/rmnet_ctl/ipc_log_lvl"))strcpy(key,"ctl-log");
        else if(strstr(path,"/ipa/enable_clock_scaling"))strcpy(key,"ipa-clock");
        else if(strstr(path,"/ipa/enable_napi_chain"))strcpy(key,"ipa-napi");
        else return -2;
        if((c&~1L)!=(0100000|02000000))return -22;
        magic=!strcmp(key,"shs-stats")?0x62656572:0x64626720;
        snprintf(p,sizeof p,"%s/nodes/%s",base,key);
        return open(p,(c&1?O_WRONLY:O_RDONLY)|O_NOFOLLOW|O_CLOEXEC);}
    case 44: buf[0]=fault(base,"wrongfs")?0:(unsigned long)magic;return 0;
    case 80: if(fstat((int)a,&s))return -errno;buf[0]=s.st_dev;buf[1]=s.st_ino;return 0;
    case 57: return close((int)a);
    case 63: return read((int)a,(void*)b,(size_t)c);
    case 64:
        if(a!=1 && fault(base,"fail"))return -5;
        return write((int)a,(void*)b,(size_t)c);
    default: return -38;
    }
}
int main(int argc,char **argv) { return node_main(argc,argv); }
