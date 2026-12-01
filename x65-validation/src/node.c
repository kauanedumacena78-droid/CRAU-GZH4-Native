/* UltraMobile GZH4: fixed sysfs/debugfs controls. Freestanding Linux LP64.
 * No open with O_CREAT/O_TRUNC, no shell, no sockets, no kernel module load.
 * Reopen a read handle for readback: simple_attr files can be nonseekable.
 */
typedef unsigned long Word;
typedef long SWord;
extern SWord linux_call(SWord, SWord, SWord, SWord, SWord, SWord, SWord);
#define CALL3(n,a,b,c) linux_call((n),(SWord)(a),(SWord)(b),(SWord)(c),0,0,0)
enum { OpenAt=56, Close=57, Read=63, Write=64, Fstat=80, Fstatfs=44 };
enum { Invalid=64, Unavailable=69, Changed=73, Uncertain=74 };
enum { Sysfs=0x62656572, Debugfs=0x64626720 };
#define SAFE_OPEN (0100000 | 02000000) /* O_NOFOLLOW | O_CLOEXEC */
struct control { const char *name, *path, *alias; Word magic; unsigned int allowed; };
static const struct control controls[] = {
    {"shs-stats","/sys/module/rmnet_shs/parameters/DATARMNET58b009b16b",0,Sysfs,3},
    {"ctl-log","/sys/kernel/debug/rmnet_ctl/ipc_log_lvl","/d/rmnet_ctl/ipc_log_lvl",Debugfs,15},
    {"ipa-clock","/sys/kernel/debug/ipa/enable_clock_scaling","/d/ipa/enable_clock_scaling",Debugfs,3},
    {"ipa-napi","/sys/kernel/debug/ipa/enable_napi_chain","/d/ipa/enable_napi_chain",Debugfs,3},
};
struct identity { Word dev, ino; };
static int same_string(const char *a,const char *b) {
    while (*a && *a == *b) { ++a; ++b; }
    return *a == *b;
}
static int same_node(struct identity a,struct identity b) {
    return a.dev==b.dev && a.ino==b.ino;
}
static int inspect(int fd,Word magic,struct identity *id) {
    Word buf[32]; /* asm-generic LP64 statfs and stat both fit. */
    if (CALL3(Fstatfs,fd,buf,0)<0 || buf[0]!=magic) return 0;
    if (CALL3(Fstat,fd,buf,0)<0 || !buf[1]) return 0;
    id->dev=buf[0]; id->ino=buf[1]; return 1;
}
static int open_node(const char *path,int write) {
    return (int)linux_call(OpenAt,-100,(SWord)path,SAFE_OPEN | write,0,0,0);
}
static void close_node(int fd) { (void)CALL3(Close,fd,0,0); }
static int read_node(const struct control *c,const char *path,struct identity *id,int *v) {
    char buf[8];
    int fd=open_node(path,0),ok=0;
    if (fd<0) return 0;
    if (inspect(fd,c->magic,id)) {
        SWord n=CALL3(Read,fd,buf,sizeof(buf));
        if ((n==2 && buf[1]=='\n') || n==1) {
            int i=buf[0]-'0';
            if (i>=0 && i<=3 && (c->allowed & (1U<<i))) { *v=i; ok=1; }
        }
    }
    close_node(fd); return ok;
}
static int print_decimal(char *out,Word n) {
    char rev[24]; int used=0,i;
    do { rev[used++]=(char)('0'+n%10); n/=10; } while(n);
    for (i=0;i<used;i++) out[i]=rev[used-i-1];
    return used;
}
static void format_id(char *out,struct identity id) {
    int i=print_decimal(out,id.dev);
    out[i++]=':';
    i+=print_decimal(out+i,id.ino); out[i]=0;
}
static int transition(const struct control *c,int a,int b) {
    if (same_string(c->name,"ctl-log"))
        return (a==1 && (b==2 || b==3)) || ((a==2 || a==3) && b==1);
    return (a==0 && b==1) || (a==1 && b==0);
}
static int digit_arg(const char *s) {
    if (!s[0] || s[1] || s[0]<'0' || s[0]>'3') return -1;
    return s[0]-'0';
}
int node_main(int argc,char **argv) {
    const struct control *c=0; const char *path;
    struct identity orig,writer,check;
    int v,from,to,fd,rc=Changed; Word i;
    char id[54],out[64],bytes[2];
    if (argc!=3 && argc!=6) return Invalid;
    if (!same_string(argv[1],argc==3?"read":"change")) return Invalid;
    for(i=0;i<sizeof(controls)/sizeof(controls[0]);i++)
        if (same_string(argv[2],controls[i].name)) c=&controls[i];
    if (!c) return Invalid;
    path=c->path;
    if (!read_node(c,path,&orig,&v)) {
        path=c->alias;
        if (!path || !read_node(c,path,&orig,&v)) return Unavailable;
    }
    format_id(id,orig);
    if (argc==3) {
        out[0]=(char)('0'+v); out[1]=' ';
        for(i=0;id[i];i++) out[i+2]=id[i];
        out[i+2]='\n';
        return CALL3(Write,1,out,i+3)==(SWord)(i+3)?0:Unavailable;
    }
    from=digit_arg(argv[3]); to=digit_arg(argv[4]);
    if (!transition(c,from,to)) return Invalid;
    if (v!=from || !same_string(id,argv[5])) return Changed;
    fd=open_node(path,1);
    if (fd<0) return Unavailable;
    if (inspect(fd,c->magic,&writer) && same_node(orig,writer) &&
        read_node(c,path,&check,&v) && same_node(writer,check) && v==from) {
        bytes[0]=(char)('0'+to); bytes[1]='\n';
        rc=Uncertain;
        if (CALL3(Write,fd,bytes,2)==2 && read_node(c,path,&check,&v) &&
            same_node(writer,check) && v==to) rc=0;
    }
    close_node(fd);
    return rc;
}
