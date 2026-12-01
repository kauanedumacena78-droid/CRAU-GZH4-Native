/* Synthetic kernel replies. Production node.c is linked unchanged. */
typedef unsigned long W;
extern int node_main(int,char **);
static int state, written, new_inode, wrong_fs, write_error, short_reply, badflags;
static int write_closed, nreads, fd_kind, wrong_after;
static int eq(const char *x,const char *y) {
    while (*x && *x==*y) { ++x; ++y; }
    return *x==*y;
}
long linux_call(long n,long a,long b,long c,long d,long e,long f) {
    W *info=(W*)b; char *bytes=(char *)b; const char *path=(const char *)b;
    (void)d; (void)e; (void)f;
    switch(n) {
    case 56:
        if ((c & ~1L)!=(0100000|02000000) || a!=-100) { badflags++;return -22; }
        if (eq(path,"/sys/module/rmnet_shs/parameters/DATARMNET58b009b16b")) fd_kind=0;
        else if (eq(path,"/sys/kernel/debug/rmnet_ctl/ipc_log_lvl")) fd_kind=1;
        else if (eq(path,"/sys/kernel/debug/ipa/enable_clock_scaling") ||
                 eq(path,"/sys/kernel/debug/ipa/enable_napi_chain")) fd_kind=1;
        else return -2;
        return (c&1)?11:10;
    case 44: info[0]=wrong_fs?0:(fd_kind?0x64626720:0x62656572);return 0;
    case 80: info[0]=42;info[1]=(new_inode && a==11)?60:59;return 0;
    case 57: if(a==11)write_closed++;return 0;
    case 63: nreads++;bytes[0]=(char)('0'+state);bytes[1]='\n';return short_reply?0:2;
    case 64:
        if(a==1)return c;
        if(a!=11||c!=2||bytes[1]!='\n')return -22;
        if(write_error)return -5;
        written++;if(!wrong_after)state=bytes[0]-'0';return c;
    }
    return -38;
}
static int change(const char *k,const char *a,const char *b,const char *id) {
    char *args[]={"node","change",(char*)k,(char*)a,(char*)b,(char*)id,0};
    return node_main(6,args);
}
int test_main(void) {
    char *args[]={"node","read","ctl-log",0};
    if(node_main(3,args)!=0)return 1;
    state=2;if(change("ctl-log","2","1","42:59")||state!=1||written!=1)return 2;
    if(change("ctl-log","1","2","42:59")||state!=2||written!=2)return 3;
    if(change("ctl-log","2","0","42:59")!=64||written!=2)return 4;
    if(change("ctl-log","2","1","42:12")!=73||written!=2)return 5;
    new_inode=1;if(change("ctl-log","2","1","42:59")!=73||written!=2)return 6;
    new_inode=0;wrong_fs=1;if(change("ctl-log","2","1","42:59")!=69||written!=2)return 7;
    wrong_fs=0;state=1;if(change("shs-stats","1","0","42:59")||state!=0)return 8;
    if(change("shs-stats","0","1","42:59")||state!=1)return 9;
    state=0;if(change("ipa-clock","0","1","42:59")||state!=1)return 10;
    if(change("ipa-napi","1","0","42:59")||state!=0)return 11;
    if(change("ipa-clock","1","0","42:59")!=73)return 12;
    short_reply=1;if(change("ipa-clock","0","1","42:59")!=69)return 13;
    short_reply=0;write_error=1;if(change("ipa-clock","0","1","42:59")!=74)return 14;
    write_error=0;wrong_after=1;if(change("ipa-clock","0","1","42:59")!=74)return 15;
    if(change("/sys/other","1","0","42:59")!=64 || change("ipa-napi","","0","42:59")!=64)return 16;
    return badflags||!write_closed||!nreads?17:0;
}
#ifdef HOST_TEST
int main(void) { return test_main(); }
#endif
#ifndef HOST_TEST
void *memset(void *p,int v,unsigned long n) {
    volatile unsigned char *b=p;
    while (n--) *b++=(unsigned char)v;
    return p;
}
#endif
