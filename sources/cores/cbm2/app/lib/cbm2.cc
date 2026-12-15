// SPDX-License-Identifier: GPL-3.0-or-later
// Full-core CBM-II loader. No machine ROMs are embedded in the application.
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "libapi.h"
#include "libfmt.h"
#include "core_hooks.h"
#include "svc_io.h"
#include "svc_ctx.h"
#include "svc_settings.h"
#include "svc_board.h"
namespace {
const LibApi *api;
const unsigned CTRL=0xA0, INDEX=0x100, DATA=0x104, CFG=0x108, READY=0x109, CFG_EXT=0x125,
               DRIVE=0x110, MOUNT=0x111, SIZE=0x114,
               REV=0x10A, FAULT=0x10B, FLAGS=0x10C, TARGET=0x10D, EXEC=0x112;
char boot_status[160]="Boot has not been attempted";
// v0.1.9: use file actions and saved reports as a second diagnostic path.
// Host reset is independent of the CBM-II register reset bit.
bool memory_checked=false;
unsigned checked_layout=0xFF;
uint8_t scratch[4096];
uint32_t image_size[2];
bool image_4040;
char names[2][256];
char status_text[64];
char cart_name[256],kernal_name[2][256];
uint8_t kernal_image[2][8192],rom_stage[8192];
char charrom_name[3][256];
uint8_t charrom_image[3][4096];
char report_status_text[160]="Not saved",vector_text[100]="Not loaded";
char hw_text[100],cpu_text[120],led_text[100];
unsigned active_profile=0xFF;
bool drive_led_enabled=true;

void wr(unsigned r,uint8_t v){api->io->wr(r,v);}
uint8_t rd(unsigned r){return api->io->rd(r);}
void index(uint32_t v){for(int i=0;i<3;i++)wr(INDEX+i,(uint8_t)(v>>(8*i)));}
void put(uint32_t a,const uint8_t *p,uint32_t n){index(a);for(uint32_t i=0;i<n;i++)wr(DATA,p[i]);}
void poke(uint32_t a,uint8_t v){put(a,&v,1);}
bool bus_ok(){return rd(FAULT)==0;}
uint32_t rd32(unsigned a){uint32_t v=0;for(unsigned i=0;i<4;i++)v|=uint32_t(rd(a+i))<<(8*i);return v;}
void get(uint32_t a,uint8_t *p,uint32_t n){index(a);for(uint32_t i=0;i<n;i++)p[i]=rd(DATA);}
void wr32(unsigned a,uint32_t v){for(int i=0;i<4;i++)wr(a+i,(uint8_t)(v>>(8*i)));}
int reason(char *msg,int n,const char *s){snprintf(msg,n,"%s",s);return 1;}
int fail(OpOut &o,const char *s){reason(o.msg,o.msglen,s);return OPE_FAILED;}
bool folder(char *p,int n){return api->ctx && api->ctx->core_folder("roms",p,n);}
bool gfx_enabled(){return !(rd(CFG)&16) && (rd(CFG)&1) && (rd(CFG_EXT)&16);}
unsigned family(){return (rd(CFG)&16)?1:0;}
unsigned charrom_slot(){return family()?0:(rd(CFG)&1)?2:1;}
unsigned bank_count(){static const unsigned count[]={2,4,8,14};return count[rd(CFG_EXT)&3];}
unsigned program_bank(){return family()?0:1;}
unsigned ram_layout(){return (family()<<2)|(rd(CFG_EXT)&3);}
unsigned ramc_mode(){return gfx_enabled()?2:family()?0:((rd(CFG_EXT)>>2)&3);}
bool selected_p_series(){
    // Include a pending Series change before the next guest reset.
    int series=api->settings && api->settings->cfg_value?api->settings->cfg_value("Series",-1):-1;
    return series>=0?series==0:family()!=0;
}
const char *gfx_lock(CoreCtx *){
    int series=api->settings && api->settings->cfg_value?api->settings->cfg_value("Series",-1):-1;
    bool high=series>=0?series==2:!family() && (rd(CFG)&1);
    return high?"":"Off";
}
bool selected_gfx(){
    int series=api->settings && api->settings->cfg_value?api->settings->cfg_value("Series",-1):-1;
    bool high=series>=0?series==2:!family() && (rd(CFG)&1);
    int on=api->settings && api->settings->cfg_value?api->settings->cfg_value("GFX Engine",(rd(CFG_EXT)>>4)&1):(rd(CFG_EXT)>>4)&1;
    return high && on;
}
const char *ramc_lock(CoreCtx *){return selected_p_series()?"Char ROM":selected_gfx()?"Colors":"";}
const char *cpu_speed_lock(CoreCtx *){
    // Keep the stored B-series speed so switching back restores that choice.
    return selected_p_series()?"1 MHz":"";
}
const char *joysticks_lock(CoreCtx *){
    if(selected_p_series() || selected_gfx())return "";
    int swapped=(rd(CFG)>>7)&1;
    if(api->settings && api->settings->cfg_value)
        swapped=api->settings->cfg_value("P500 joysticks",swapped);
    return swapped?"Swapped":"Default";
}
const char *system_rom(){return family()?"boot0.rom":(rd(CFG)&1)?"boot2.rom":"boot1.rom";}
const char *basename_of(const char *p){const char *slash=strrchr(p,'/');return slash?slash+1:p;}
// Direct host windows are available in the 0.3.1 SDK. Preserve the other LED.
volatile uint8_t *host_window(const char *name){
    if(api->io->size < offsetof(SvcIo,window)+sizeof(api->io->window) || !api->io->window)return nullptr;
    uint32_t n=0;volatile uint8_t *p=api->io->window(name,&n);return n>=1?p:nullptr;
}
bool drive_led_on(){
    return api->settings && api->settings->cfg_value?
        api->settings->cfg_value("Drive power LED",drive_led_enabled?1:0)!=0:drive_led_enabled;
}
bool apply_led(bool on){
    volatile uint8_t *sel=host_window("host_case_led"),*bling=host_window("host_bling_enable");
    if(!sel || !bling || !api->board ||
       api->board->size<offsetof(SvcBoard,case_led_select)+sizeof(api->board->case_led_select) ||
       !api->board->case_led_select)return false;
    const unsigned source=on?4:1; // 4 = drive activity; 1 = off (0 means always on).
    // Use the SDK selector service, the same CoreIo path as C264's led.load.
    // The explicit read window lets us retain the other case LED's selection.
    api->board->case_led_select((*sel&0xF0)|source);
    if(on)*bling=0xB1; // Never disable the shared keyboard-lighting chain.
    return (*sel&15)==source;
}
bool enable_led(){return apply_led(drive_led_on());}
int led_set(CoreCtx *,const OpArgs &a,OpOut &o){
    drive_led_enabled=a.i(0)!=0;
    if(!apply_led(drive_led_enabled))return fail(o,"Host LED control unavailable");
    snprintf(o.msg,o.msglen,"Drive power LED: %s",drive_led_enabled?"On":"Off");
    return OPE_OK;
}
int led_enable(CoreCtx *,const OpArgs &,OpOut &o){
    drive_led_enabled=true;
    if(!apply_led(true))return fail(o,"Host LED control unavailable; select Drive A activity in host settings");
    return OPE_OK;
}
bool upload_verified(uint32_t address,const uint8_t *data,unsigned size){
    put(address,data,size);index(address);
    for(unsigned i=0;i<size;i++)if(rd(DATA)!=data[i])return false;
    return bus_ok();
}
void snapshot_vectors(){
    uint8_t v[6];get(0x109FFA,v,6);
    snprintf(vector_text,sizeof vector_text,"NMI=%04X RESET=%04X IRQ=%04X",v[0]|(v[1]<<8),v[2]|(v[3]<<8),v[4]|(v[5]<<8));
}
void blank_frames(){
    memset(scratch,0,sizeof scratch);
    for(uint32_t b=0;b<4;b++)for(uint32_t a=0;a<720*400*4;a+=sizeof scratch){
        uint32_t count=720*400*4-a;if(count>sizeof scratch)count=sizeof scratch;
        api->io->ddr_write(0x800000+b*0x120000+a,scratch,count);
    }
}
int set_video_geometry(char *msg,int n){
    unsigned cfg=rd(CFG),w,h;
    if(cfg&16){w=(cfg&4)?408:384;h=(cfg&4)?250:270;}
    else {w=(cfg&1)?720:640;h=400;}
    if(!api->ops || !api->ops->call)return reason(msg,n,"Video geometry service unavailable; rebuild generic application");
    OpIn in[]={in_int("width",w),in_int("height",h)};OpResult r={};
    int rc=api->ops->call("video.geometry",in,2,&r);
    if(rc!=OPE_OK){snprintf(msg,n,"Video geometry %ux%u failed; updated SDK required (%s)",w,h,r.msg);return 1;}
    // Nominal MDA PAR for B-High: 720x350 active pixels form a 4:3 picture.
    // The 720x400 capture also includes borders. Only Fit uses this correction.
    bool high=!(cfg&16) && (cfg&1);
    OpIn aspect[]={in_int("x",high?35:1),in_int("y",high?54:1)};
    rc=api->ops->call("video.fit_aspect",aspect,2,&r);
    if(rc!=OPE_OK){snprintf(msg,n,"Video Fit aspect failed; updated SDK required (%s)",r.msg);return 1;}
    return 0;
}
// Check both drive files before modifying either ROM bank.
SvcFile *open_rom(const char *name,uint32_t size,char *msg,int n){
    char dir[256],path[320];
    if(!folder(dir,sizeof dir)){reason(msg,n,"No core ROM folder");return nullptr;}
    snprintf(path,sizeof path,"%s/%s",dir,name);
    SvcFile *f=api->fs->open(path,false);
    if(!f){
        const char *alias=nullptr,*old=nullptr;
        if(!strcmp(name,"dos4040.rom")){alias="dos4040-901468-14-16.bin";old="dos4040";}
        if(!strcmp(name,"dos8250.rom")){alias="dos1001-901887+8-01.bin";old="dos1001";}
        if(alias){snprintf(path,sizeof path,"%s/%s",dir,alias);f=api->fs->open(path,false);}
        if(!f && old){snprintf(path,sizeof path,"%s/%s",dir,old);f=api->fs->open(path,false);}
    }
    if(!f){snprintf(msg,n,"Missing %s (put it in %s)",name,dir);return nullptr;}
    uint64_t actual=api->fs->fsize(f);
    if(actual!=size && !(size==2048 && actual==1024)){
        api->fs->close(f);snprintf(msg,n,"%s: expected %lu%s bytes, found %llu",name,(unsigned long)size,size==2048?" or 1024":"",(unsigned long long)actual);return nullptr;
    }
    return f;
}
int check_rom(const char *name,uint32_t size,char *msg,int n){
    SvcFile *f=open_rom(name,size,msg,n);if(!f)return 1;api->fs->close(f);return 0;
}
void hold_reset(){
    snprintf(vector_text,sizeof vector_text,"Not loaded");
    wr(CTRL,rd(CTRL)|1);
    if(api->io->mode_reset)api->io->mode_reset(true);
    wr(READY,0);
}
int boot_fail(char *msg,int n,const char *what){
    hold_reset();
    snprintf(boot_status,sizeof boot_status,"%s",what);
    return reason(msg,n,boot_status);
}
// A cold boot may destroy guest RAM. Check all byte lanes in two distinct
// lines per installed bank, and cross-check host bulk writes vs guest aperture.
int test_memory(char *msg,int n){
    uint8_t pattern[16],got[16];
    unsigned banks=bank_count();
    for(unsigned b=family()?0:1;b<(family()?banks:banks+1);b++)for(unsigned l=0;l<2;l++){
        uint32_t a=(b<<16)+(l?0xFFE0:0x0100);
        for(unsigned i=0;i<16;i++)pattern[i]=uint8_t(0x53 ^ (b*29) ^ (l*117) ^ (i*19));
        api->io->ddr_write(a,pattern,16);
    }
    // Separate write and read passes detect bank and line aliasing.
    for(unsigned b=family()?0:1;b<(family()?banks:banks+1);b++)for(unsigned l=0;l<2;l++){
        uint32_t a=(b<<16)+(l?0xFFE0:0x0100);
        for(unsigned i=0;i<16;i++)pattern[i]=uint8_t(0x53 ^ (b*29) ^ (l*117) ^ (i*19));
        get(a,got,16);
        if(!bus_ok()){snprintf(msg,n,"DDR2 read timeout at $%05lX; reload core",(unsigned long)a);return 1;}
        if(memcmp(pattern,got,16)){snprintf(msg,n,"DDR2 host/guest mismatch at $%05lX",(unsigned long)a);return 1;}
        for(unsigned i=0;i<16;i++)pattern[i]^=0xFF;
        put(a,pattern,16);get(a,got,16);
        if(!bus_ok() || memcmp(pattern,got,16)){snprintf(msg,n,"DDR2 masked write/read failed at $%05lX",(unsigned long)a);return 1;}
    }
    return 0;
}
// ROM layout is the upstream boot1/boot2 file, Basic128+Basic256+Kernal+chargen.
int load_rom(const char *name,uint32_t address,uint32_t size,char *msg,int n){
    SvcFile *f=open_rom(name,size,msg,n);
    if(!f)return 1;
    // A 1 KiB RRIOT controller ROM is mirrored in the 2 KiB FPGA aperture.
    bool mirror=size==2048 && api->fs->fsize(f)==1024;
    if(mirror)size=1024;
    for(uint32_t off=0;off<size;){
        uint32_t count=size-off;if(count>sizeof scratch)count=sizeof scratch;
        if(!api->fs->read(f,off,scratch,count)){api->fs->close(f);snprintf(msg,n,"Could not read %s",name);return 1;}
        put(address+off,scratch,count);
        if(mirror)put(address+1024+off,scratch,count);
        if(!bus_ok()){api->fs->close(f);snprintf(msg,n,"Loader timeout writing %s; reload core",name);return 1;}
        if(address<0x120000){
            index(address+off);
            for(uint32_t i=0;i<count;i++)if(rd(DATA)!=scratch[i]){
                api->fs->close(f);snprintf(msg,n,"%s read-back failed at offset $%lX",name,(unsigned long)(off+i));return 1;
            }
        }
        if(!bus_ok()){api->fs->close(f);return reason(msg,n,"ROM read-back timeout; reload core");}
        off+=count;
    }
    api->fs->close(f);return 0;
}
int cold(char *,int);
int init(char *msg,int n){return cold(msg,n);}
void remount_images(){
    // The IEEE wrapper accepts one mount pulse at a time. A drive reset
    // affects both subunits, so replay both mounted images sequentially.
    api->io->delay_us(2000);
    for(unsigned u=0;u<2;u++)if(image_size[u]){
        wr(MOUNT,rd(MOUNT)^(1u<<u));api->io->delay_us(2000);
    }
}
int release(char *msg,int n){
    hold_reset();
    if(rd(REV)!=0xB9)return boot_fail(msg,n,"Wrong gateware revision; rebuild FPGA (do not resume old DCP)");
    if(!memory_checked)return boot_fail(msg,n,"DDR2 test not passed; use Reset (Hard)");
    char detail[320];
    // The SDK may commit saved reset settings after init() and before release().
    // Verify and clear the final RAM layout, not just the power-on defaults.
    if(checked_layout!=ram_layout()){
        if(test_memory(detail,sizeof detail)){memory_checked=false;return boot_fail(msg,n,detail);}
        memset(scratch,0,sizeof scratch);
        for(uint32_t a=0;a<0x100000;a+=sizeof scratch)api->io->ddr_write(a,scratch,sizeof scratch);
        // Clear captured frames when a reset changes the installed-RAM layout.
        if(gfx_enabled())blank_frames();
        checked_layout=ram_layout();
    }
    if(load_rom(system_rom(),0x100000,45056,detail,sizeof detail))return boot_fail(msg,n,detail);
    unsigned fam=family();
    if(kernal_name[fam][0] && !upload_verified(0x108000,kernal_image[fam],8192))
        return boot_fail(msg,n,"Replacement Kernal verification failed");
    unsigned chr=charrom_slot();
    if(charrom_name[chr][0] && !upload_verified(0x10A000,charrom_image[chr],4096))
        return boot_fail(msg,n,"Replacement Char ROM verification failed");
    snapshot_vectors();
    if(!bus_ok())return boot_fail(msg,n,"ROM vector read failed");
    // A family switch may change picture size, so clear residual frame pixels.
    if(active_profile!=(rd(CFG)&0x15)){
        blank_frames();active_profile=rd(CFG)&0x15;
        if(fam)wr(CFG,rd(CFG)|0x40);
    }
    if(set_video_geometry(detail,sizeof detail))return boot_fail(msg,n,detail);
    // Settings can rewrite config: reconcile the runtime cart mount bit.
    wr(CFG,(rd(CFG)&~0x20u)|(cart_name[0]?0x20:0));
    if(fam && (rd(CFG)&0x40)){
        api->io->delay_us(2000);wr(CFG,rd(CFG)&~0x40u);
    }
    enable_led(); // also available explicitly from the menu if host reapplies its settings
    wr(READY,1);
    if(!rd(READY))return boot_fail(msg,n,"Loader refused ROM ready; reload core");
    // The host also drives core_reset_req. Clearing CTRL alone cannot release it.
    if(!api->io->mode_reset)return boot_fail(msg,n,"Host mode_reset service unavailable");
    api->io->mode_reset(false);
    wr(CTRL,rd(CTRL)&~1u);
    // Wait for the synchronized guest flags, not merely the CTRL register.
    unsigned f=0;
    for(unsigned i=0;i<100;i++){
        f=rd(FLAGS);
        if((f&0x4E)==0x46)break; // DDR calibrated, PLL locked, ROM ready, reset inactive
        api->io->delay_us(1000);
    }
    if((f&0x4E)!=0x46){
        snprintf(detail,sizeof detail,"Guest reset/ready check failed: F=%02X CTRL=%02X READY=%u",f,rd(CTRL),rd(READY));
        return boot_fail(msg,n,detail);
    }
    remount_images();
    snprintf(boot_status,sizeof boot_status,"%s verified; DDR2 test passed; reset released (F=%02X)",system_rom(),f);
    return 0;
}
int cold(char *msg,int n){
    hold_reset();memory_checked=false;
    if(rd(REV)!=0xB9)return boot_fail(msg,n,"Wrong gateware revision; rebuild FPGA (do not resume old DCP)");
    char detail[320];
    if(check_rom(system_rom(),45056,detail,sizeof detail))return boot_fail(msg,n,detail);
    // Give guest PLL/reset and the host's DDR initialization time to settle.
    for(unsigned i=0;i<500 && (rd(FLAGS)&0x44)!=0x44;i++)api->io->delay_us(1000);
    if(!(rd(FLAGS)&4))return boot_fail(msg,n,"Guest PLL is not locked");
    if(!(rd(FLAGS)&0x40))return boot_fail(msg,n,"Host DDR2 calibration is not complete");
    if(test_memory(detail,sizeof detail))return boot_fail(msg,n,detail);
    memory_checked=true;checked_layout=ram_layout();
    memset(scratch,0,sizeof scratch);
    // Guest DDR memory, never the application's RAM or the frame buffers.
    for(uint32_t a=0;a<0x100000;a+=sizeof scratch)api->io->ddr_write(a,scratch,sizeof scratch);
    put(0x0F0000,scratch,2048);put(0x0FD000,scratch,2048);
    if(!bus_ok()){memory_checked=false;return boot_fail(msg,n,"Local RAM clear timed out; reload core");}
    blank_frames();active_profile=rd(CFG)&0x15;
    if(family())wr(CFG,rd(CFG)|0x40);
    snprintf(boot_status,sizeof boot_status,"DDR2 test passed; awaiting ROM upload/release");
    return 0;
}
int warm(char *msg,int n){
    hold_reset();api->io->delay_us(20000);
    return release(msg,n);
}
int load_prg_common(const OpArgs &a,OpOut &o,bool run){
    SvcFile *f=api->fs->open(a.s(0),false);
    if(!f)return fail(o,"Could not open PRG");
    uint64_t size=api->fs->fsize(f);uint8_t h[2];
    if(size<3 || size>65538 || !api->fs->read(f,0,h,2)){api->fs->close(f);return fail(o,"Invalid PRG");}
    uint32_t start=h[0]|((uint32_t)h[1]<<8),end=start+(uint32_t)size-2;
    if(start<3 || end>65536){api->fs->close(f);return fail(o,"PRG does not fit in program bank");}
    // Freeze is established by the operation executor/menu before this handler.
    if(rd(REV)!=0xB9 || !rd(READY) || (rd(0xA4)&3)!=2 || (rd(FLAGS)&0x5F)!=0x47 || !bus_ok()){api->fs->close(f);return fail(o,"Boot and freeze the CBM-II before loading a PRG");}
    if(rd(EXEC)){api->fs->close(f);return fail(o,"Previous execution request is pending");}
    const unsigned bank=program_bank();
    if(run && start==3){
        // VICE cbm2.c: 10-byte buffer at bank 15:$03AB, count $D1.
        uint8_t count;get(0x0F00D1,&count,1);
        if(!bus_ok() || count){api->fs->close(f);return fail(o,"BASIC keyboard buffer busy; retry at READY");}
    }
    for(uint32_t off=2;off<size;){
        uint32_t count=(uint32_t)size-off;if(count>sizeof scratch)count=sizeof scratch;
        if(!api->fs->read(f,off,scratch,count)){api->fs->close(f);return fail(o,"PRG read failed");}
        api->io->ddr_write((bank<<16)+start+off-2,scratch,count);off+=count;
    }
    api->fs->close(f);
    // BASIC LOAD state, matching the upstream CBM-II loader (segment 15).
    // Retain the existing load-only pointer behavior. For machine-code run,
    // avoid changing the BASIC workspace; transfer control to the load address.
    if(!run || start==3){
        poke(0x0F002D,start);poke(0x0F002E,start>>8);
        poke(0x0F0099,start);poke(0x0F009A,start>>8);poke(0x0F009B,bank);
        poke(0x0F002F,end);poke(0x0F0030,end>>8);
        poke(0x0F0096,end);poke(0x0F0097,end>>8);poke(0x0F0098,bank);
    }else{
        // An aperture read invalidates the guest DDR cache after bulk writes.
        uint8_t byte;get(0x0F00D1,&byte,1);
    }
    if(!bus_ok())return fail(o,"PRG loader timeout; reload core");
    if(run && start==3){
        const uint8_t cmd[]={0x52,0x55,0x4E,0x0D}; // PETSCII RUN + RETURN
        put(0x0F03AB,cmd,sizeof cmd);
        if(!bus_ok())return fail(o,"PRG RUN keyboard buffer write failed");
        poke(0x0F00D1,sizeof cmd);
        if(!bus_ok())return fail(o,"PRG RUN keyboard count write failed");
        snprintf(o.msg,o.msglen,"Loaded BASIC; RUN queued");
    }else if(run){
        wr(TARGET,start);wr(TARGET+1,start>>8);wr(TARGET+2,bank);wr(EXEC,1);
        unsigned pending=0;
        for(unsigned i=0;i<4;i++){pending=rd(EXEC);if(pending)break;api->io->delay_us(100);}
        if(!pending)return fail(o,"PRG execution request was not accepted");
        snprintf(o.msg,o.msglen,"Loaded; executes at bank %u $%04X",bank,(unsigned)start);
    }else snprintf(o.msg,o.msglen,"Loaded in bank %u at $%04X",bank,(unsigned)start);
    return OPE_OK;
}
int load_prg(CoreCtx *,const OpArgs &a,OpOut &o){return load_prg_common(a,o,false);}
int run_prg(CoreCtx *,const OpArgs &a,OpOut &o){return load_prg_common(a,o,true);}
int reset_soft(CoreCtx *,const OpArgs &,OpOut &o){
    // No cold() call: preserve DDR and local RAM, reload ROMs and pulse reset.
    if(warm(o.msg,o.msglen))return OPE_FAILED;
    return OPE_OK;
}
// USBKAV CBM2 file format: no global header; little-endian chunks, optional
// CRC-16/CCITT-FALSE before payload. Execution is a direct CPU handoff after
// the menu releases Freeze, not a keyboard/KBLOAD transfer.
uint16_t crc16(uint16_t crc,const uint8_t *p,uint32_t n){
    while(n--){crc^=uint16_t(*p++)<<8;for(unsigned b=0;b<8;b++)crc=uint16_t((crc<<1)^((crc&0x8000)?0x1021:0));}return crc;
}
bool valid_range(unsigned bank,uint32_t start,uint32_t len){
    if(bank==0 && gfx_enabled())return (start==0x0201 && len==1) || (start>=0x0300 && start<0x10000 && len<=0x10000-start);
    if(start<2 || start+len>65536)return false;
    unsigned banks=bank_count();
    if(family()?bank<banks:(bank>=1 && bank<=banks))return true;
    if(bank!=15)return false;
    return ((ramc_mode()==1 || ramc_mode()==2) && start>=0xC000 && start+len<=0xD000) ||
           (start<0x800 && start+len<=0x800) || (start>=0xD000 && start+len<=(family()?0xD400:0xD800));
}
bool valid_entry(unsigned bank,uint32_t start){
    if(bank==0 && gfx_enabled() && start<0x0300)return false;
    return valid_range(bank,start,1) || (bank==15 && ((start>=0x8000 && start<0xC000)||(family() && start>=0xC000 && start<0xD000)||start>=0xE000||((rd(CFG)&0x20) && start>=0x2000 && start<0x4000)));
}
int cbm2_pass(SvcFile *f,uint64_t size,bool write, uint32_t &target,bool &execute,OpOut &o,bool check_mapping=true){
    uint64_t off=0;execute=false;target=0;
    while(off<size){
        uint8_t h[7];
        if(size-off<5 || !api->fs->read(f,off,h,5))return fail(o,"CBM2: truncated chunk header");
        unsigned flags=h[0],bank=flags&15;
        uint32_t start=h[1]|(uint32_t(h[2])<<8),len=h[3]|(uint32_t(h[4])<<8);
        off+=5;
        if(flags&0x60)return fail(o,"CBM2: reserved flag bits set");
        uint16_t expected=0;
        if(flags&0x80){if(size-off<2 || !api->fs->read(f,off,h+5,2))return fail(o,"CBM2: missing CRC16");expected=h[5]|(uint16_t(h[6])<<8);off+=2;}
        if(len>65534 || uint64_t(len)>size-off)return fail(o,"CBM2: invalid or truncated payload length");
        if((!len || (flags&0x10)) && off+len!=size)return fail(o,"CBM2: executable/zero-length chunk must be last");
        if(check_mapping && len && !valid_range(bank,start,len)){snprintf(o.msg,o.msglen,"CBM2: bank %u $%04lX length %lu is outside writable RAM",bank,(unsigned long)start,(unsigned long)len);return OPE_FAILED;}
        if(check_mapping && (flags&0x10) && !valid_entry(bank,start))return fail(o,"CBM2: execution address is not mapped RAM/ROM");
        uint16_t crc=0xFFFF;
        for(uint32_t done=0;done<len;){
            uint32_t count=len-done;if(count>sizeof scratch)count=sizeof scratch;
            if(!api->fs->read(f,off+done,scratch,count))return fail(o,"CBM2: payload read failed");
            crc=crc16(crc,scratch,count);
            if(write){
                // Same aperture for BRAM and DDR2: invalidates the guest cache.
                put((bank<<16)+start+done,scratch,count);
                if(!bus_ok())return fail(o,"CBM2: memory write timeout; reload core");
            }
            done+=count;
        }
        if(len && (flags&0x80) && crc!=expected)return fail(o,"CBM2: CRC16 mismatch");
        off+=len;
        if(flags&0x10){execute=true;target=(bank<<16)|start;}
    }
    return OPE_OK;
}
int load_cbm2(CoreCtx *,const OpArgs &a,OpOut &o){
    const unsigned rev=rd(REV), ready=rd(READY), status=rd(0xA4), flags=rd(FLAGS), fault=rd(FAULT);
    // machine.status only includes the software reset bit and ROM ready;
    // FLAGS bit 3 reports the actual synchronized guest reset, including host reset.
    if(rev!=0xB9 || !ready || (status&3)!=2 || (flags&0x5F)!=0x47 || fault){
        snprintf(o.msg,o.msglen,"CBM2 not running/frozen: REV=%02X READY=%u ST=%02X FLAGS=%02X FAULT=%u",rev,ready,status,flags,fault);
        return OPE_FAILED;
    }
    if(rd(EXEC))return fail(o,"Previous execution request is still pending; resume or reset first");
    SvcFile *f=api->fs->open(a.s(0),false);if(!f)return fail(o,"Could not open CBM2 file");
    uint64_t size=api->fs->fsize(f);uint32_t target=0;bool execute=false;
    if(!size){api->fs->close(f);return fail(o,"Empty CBM2 file");}
    int rc=cbm2_pass(f,size,false,target,execute,o);
    if(rc==OPE_OK)rc=cbm2_pass(f,size,true,target,execute,o);
    api->fs->close(f);if(rc!=OPE_OK)return rc;
    if(execute){
        for(unsigned i=0;i<3;i++)wr(TARGET+i,uint8_t(target>>(8*i)));
        wr(EXEC,1);
        // Read-only retries allow the status synchronizer to settle. Never
        // write a second request: an already-consumed toggle must not be retried.
        unsigned pending=0;
        for(unsigned i=0;i<4;i++) { pending=rd(EXEC); if(pending)break; api->io->delay_us(100); }
        if(!pending){
            const unsigned f=rd(FLAGS),st=rd(0xA4),ctl=rd(CTRL),fault_now=rd(FAULT);
            const uint32_t actual=uint32_t(rd(TARGET+2)&15)<<16 | uint32_t(rd(TARGET+1))<<8 | rd(TARGET);
            snprintf(o.msg,o.msglen,"CBM2 exec not pending: target=%05lX read=%05lX CTRL=%02X ST=%02X F=%02X err=%u",(unsigned long)target,(unsigned long)actual,ctl,st,f,fault_now);
            return OPE_FAILED;
        }
        snprintf(o.msg,o.msglen,"Loaded; executes at bank %u $%04X when menu closes",(unsigned)(target>>16),(unsigned)(target&65535));
    }else snprintf(o.msg,o.msglen,"CBM2 loaded (no execution requested)");
    return OPE_OK;
}
// The menu uses live state rows; these helpers format the text report.
int validate_boot(OpOut &o){
    // Use the same SDK reset path as the working Reset (Hard) menu entry:
    // reset-time settings and the SDK's reset delay are applied between hooks.
    // Calling cold/release directly here bypassed that lifecycle.
    int rc=OPE_FAILED;
    if(!api->ops || !api->ops->call)snprintf(o.msg,o.msglen,"Hard reset service unavailable");
    else {
        OpResult result={};
        rc=api->ops->call("machine.cold_reset",nullptr,0,&result);
        if(rc!=OPE_OK)snprintf(o.msg,o.msglen,"%s",result.msg[0]?result.msg:"Hard reset failed");
        else if(!memory_checked || !rd(READY) || (rd(FLAGS)&0x4E)!=0x46 || !bus_ok()) {
            // SDK 0.6.3 does not propagate every hook failure. Never report
            // PASS merely because its generic reset operation returned OK.
            rc=fail(o,boot_status);
        } else snprintf(o.msg,o.msglen,"PASS: %s ROM and DDR2 verified; reset released. Close menu to run.",system_rom());
    }
    snprintf(report_status_text,sizeof report_status_text,"%s%s",rc==OPE_OK?"":"FAIL: ",o.msg);
    return rc;
}
// Reset & Load reproduces a hard reset followed by loading at BASIC READY.
// The menu stays visible while the guest boots, then the normal frozen loader
// checks the new RAM layout and uploads it. Only an execute flag starts code.
int reset_load_cbm2(CoreCtx *ctx,const OpArgs &a,OpOut &o){
    if(!api->io->stop)return fail(o,"Reset & Load: guest stop service unavailable");
    // Refuse missing, truncated or corrupt files before resetting the guest.
    // Mapping is checked after reset-time settings have been committed.
    SvcFile *f=api->fs->open(a.s(0),false);
    if(!f)return fail(o,"Could not open CBM2 file");
    uint64_t size=api->fs->fsize(f);uint32_t target=0;bool execute=false;
    int rc=size?cbm2_pass(f,size,false,target,execute,o,false):fail(o,"Empty CBM2 file");
    api->fs->close(f);if(rc!=OPE_OK)return rc;
    if(validate_boot(o)!=OPE_OK)return OPE_FAILED;
    // cold_reset leaves the menu's halt asserted. Release it long enough for
    // the ROM to initialize zero page, IRQ vectors and the BASIC workspace.
    api->io->stop(false);
    const uint8_t ready_text[]={0x12,0x05,0x01,0x04,0x19,0x2E}; // screen codes: READY.
    bool ready=false;
    const unsigned cols=family()?40:80, cells=cols*25;
    for(unsigned tick=0;tick<300 && !ready;tick++){
        api->io->delay_us(50000);
        get(0x0FD000,scratch,cells);
        if(!bus_ok())break;
        for(unsigned pos=0;pos+sizeof ready_text<=cells;pos++){
            if(pos%cols+sizeof ready_text>cols)continue;
            unsigned i=0;while(i<sizeof ready_text && (scratch[pos+i]&0x7F)==ready_text[i])i++;
            if(i==sizeof ready_text){ready=true;break;}
        }
    }
    // Restore the menu's halt even on timeout; never upload into a running CPU.
    api->io->stop(true);
    for(unsigned i=0;i<200;i++){
        if((rd(0xA4)&3)==2 && (rd(FLAGS)&0x5F)==0x47)break;
        api->io->delay_us(1000);
    }
    if(!ready)return fail(o,bus_ok()?"Reset & Load: BASIC did not reach READY within 15 seconds":"Reset & Load: boot screen read failed");
    return load_cbm2(ctx,a,o);
}
int boot(CoreCtx *,const OpArgs &,OpOut &o){
    // The executor returns the status to the menu. No modal UI call from the
    // operation task; Diagnostics result also retains the result.
    return validate_boot(o);
}
int diagnostics(CoreCtx *,const OpArgs &,OpOut &o){
    const unsigned f=rd(FLAGS),st=rd(0xA4),ctrl=rd(CTRL),ready=rd(READY),rev=rd(REV),fault=rd(FAULT);
    snprintf(o.msg,o.msglen,"REV=%02X CTRL=%02X ST=%02X READY=%u F=%02X ERR=%u CFG=%02X",rev,ctrl,st,ready,f,fault,rd(CFG));
    return OPE_OK;
}
int diagnostics_cpu(CoreCtx *,const OpArgs &,OpOut &o){
    const uint32_t pc=uint32_t(rd(0x11E)&15)<<16 | uint32_t(rd(0x11D))<<8 | rd(0x11C);
    const uint32_t fetches=rd32(0x120),frames=rd32(0xA8);
    snprintf(o.msg,o.msglen,"PC=%05lX OP=%02X FETCH=%lu FRAME=%lu FB=%02X SEQ=%u EXEC=%u",
        (unsigned long)pc,rd(0x113),(unsigned long)fetches,(unsigned long)frames,rd(0xC0),rd(0xC1),rd(EXEC));
    return OPE_OK;
}
int diagnostics_rom(CoreCtx *,const OpArgs &,OpOut &o){
    if(rd(REV)!=0xB9 || !rd(READY) || !bus_ok()){
        snprintf(o.msg,o.msglen,"ROM not ready: %s",boot_status);return OPE_FAILED;
    }
    // Read back the six actual vector bytes in the uploaded Kernal BRAM.
    uint8_t v[6];get(0x109FFA,v,6);
    if(!bus_ok())return fail(o,"ROM vector read timed out; reload core");
    const unsigned nmi=v[0]|(unsigned(v[1])<<8),reset=v[2]|(unsigned(v[3])<<8),irq=v[4]|(unsigned(v[5])<<8);
    if(reset>=0xE000){
        uint8_t op[4];get(0x108000+reset-0xE000,op,reset<=0xFFFC?4:1);
        if(!bus_ok())return fail(o,"ROM entry read timed out; reload core");
        if(reset>0xFFFC) snprintf(o.msg,o.msglen,"%s NMI=%04X RESET=%04X IRQ=%04X ENTRY=%02X",system_rom(),nmi,reset,irq,op[0]);
        else snprintf(o.msg,o.msglen,"%s NMI=%04X RESET=%04X IRQ=%04X ENTRY=%02X %02X %02X %02X",system_rom(),nmi,reset,irq,op[0],op[1],op[2],op[3]);
    }else snprintf(o.msg,o.msglen,"%s NMI=%04X RESET=%04X IRQ=%04X",system_rom(),nmi,reset,irq);
    return OPE_OK;
}
int diagnostics_boot_status(CoreCtx *,const OpArgs &,OpOut &o){
    snprintf(o.msg,o.msglen,"%s",boot_status);return OPE_OK;
}
// The file browser already displayed CBM2 loader errors on the board.
// These actions also write a plain text sidecar, so the result does not depend
// on whether this SDK's menu renders the operation-result text. They never
// modify the selected input file. A subsequent report replaces its sidecar.
int save_report(const OpArgs &a,OpOut &o,const char *kind,const char *result,bool menu=false){
    char hw[160],cpu[160],rom[160],saved[1600],path[512];
    OpOut local=o;local.msg=hw;local.msglen=sizeof hw;
    diagnostics(nullptr,a,local);
    local.msg=cpu;local.msglen=sizeof cpu;diagnostics_cpu(nullptr,a,local);
    local.msg=rom;local.msglen=sizeof rom;
    if((rd(FLAGS)&1) && rd(READY) && bus_ok())diagnostics_rom(nullptr,a,local);
    else snprintf(rom,sizeof rom,"ROM vectors not read (guest not halted/ready or loader fault)");
    volatile uint8_t *sel=host_window("host_case_led");
    unsigned chr=charrom_slot();
    int n=snprintf(saved,sizeof saved,"CBM-II v0.1.9 %s\n%s\n%s\n%s\nLast boot: %s\n%s\nDrive LED register: %02X, host selector: %02X\nChar ROM: %s\n",kind,result?result:"",hw,cpu,boot_status,rom,rd(0x124),sel?*sel:255,charrom_name[chr][0]?charrom_name[chr]:"Default");
    if(n<0 || n>=int(sizeof saved))return fail(o,"Diagnostic report formatting failed");
    const char *input=menu?nullptr:a.s(0);
    int pn;
    if(input)pn=snprintf(path,sizeof path,"%s.%s.txt",input,kind);
    else {
        // Keep menu reports in debug/, relative to the loaded core's folder.
        char dir[256];pn=-1;
        if(api->ctx && api->ctx->core_folder("debug",dir,sizeof dir) &&
           api->fs->mkdir && api->fs->mkdir(dir))
            pn=snprintf(path,sizeof path,"%s/cbm2-diagnostics.txt",dir);
    }
    if(pn>=0 && pn<int(sizeof path) && api->fs->save && api->fs->save(path,saved,(uint32_t)n)){
        snprintf(report_status_text,sizeof report_status_text,"Saved: %s",basename_of(path));
        snprintf(o.msg,o.msglen,"v0.1.9 report saved. %s",hw);return OPE_OK;
    }
    snprintf(report_status_text,sizeof report_status_text,"Save failed");
    snprintf(o.msg,o.msglen,"v0.1.9 report save failed. %s",hw);return OPE_FAILED;
}
int save_diagnostics(CoreCtx *,const OpArgs &a,OpOut &o){return save_report(a,o,"diagnostics",nullptr,true);}
int diagnostics_file(CoreCtx *,const OpArgs &a,OpOut &o){return save_report(a,o,"diagnostics",nullptr);}
int boot_file(CoreCtx *c,const OpArgs &a,OpOut &o){
    char result[240];OpOut local=o;local.msg=result;local.msglen=sizeof result;
    int rc=validate_boot(local);
    int saved=save_report(a,o,"boot",result);
    return rc==OPE_OK?saved:rc;
}
int mount(CoreCtx *,const OpArgs &a,OpOut &o){
    unsigned unit=(unsigned)a.i(1);if(unit>1)return fail(o,"Invalid disk unit");
    SvcFile *f=api->fs->open(a.s(0),false);if(!f)return fail(o,"Could not open disk image");
    uint64_t sz=api->fs->fsize(f);
    bool d64=sz==174848;
    if(!d64 && sz!=533248 && sz!=1066496){api->fs->close(f);return fail(o,"Expected a standard D64, D80 or D82 image without error bytes");}
    if(image_size[unit^1] && image_4040!=d64){api->fs->close(f);return fail(o,"Both units must use the same drive type; eject the other unit first");}
    const char *dos=d64?"dos4040.rom":"dos8250.rom",*ctl=d64?"ctl4040.rom":"ctl8250.rom";
    if(check_rom(dos,d64?12288:16384,o.msg,o.msglen) || check_rom(ctl,2048,o.msg,o.msglen)){api->fs->close(f);return OPE_FAILED;}
    // Disable the drive before changing its image or ROMs. Existing media is read only.
    uint8_t old_ctl=rd(DRIVE);wr(DRIVE,0);
    if(d64){memset(scratch,0,sizeof scratch);put(0x128000,scratch,sizeof scratch);}
    if(load_rom(d64?"dos4040.rom":"dos8250.rom",0x120000+(d64?0x9000:0),d64?12288:16384,o.msg,o.msglen) ||
       load_rom(d64?"ctl4040.rom":"ctl8250.rom",0x124000+(d64?0x8000:0),2048,o.msg,o.msglen)){
        api->fs->close(f);wr(DRIVE,0);return OPE_FAILED;
    }
    uint32_t base=unit?0x600000:0x400000;
    for(uint32_t off=0;off<sz;){
        uint32_t count=(uint32_t)sz-off;if(count>sizeof scratch)count=sizeof scratch;
        if(!api->fs->read(f,off,scratch,count)){api->fs->close(f);wr32(SIZE+4*unit,0);image_size[unit]=0;wr(DRIVE,old_ctl);return fail(o,"Disk read failed; target unit was ejected");}
        api->io->ddr_write(base+off,scratch,count);off+=count;
    }
    api->fs->close(f);image_size[unit]=(uint32_t)sz;image_4040=d64;
    snprintf(names[unit],sizeof names[unit],"%s",a.s(0));
    wr32(SIZE+4*unit,(uint32_t)sz);wr(DRIVE,1|(d64?2:0));
    // The drive remains in reset for at least the synchronizer/ROM startup.
    remount_images();
    snprintf(o.msg,o.msglen,"Mounted read-only in device 8, unit %u",unit);return OPE_OK;
}
int eject(CoreCtx *,const OpArgs &a,OpOut &o){
    unsigned u=(unsigned)a.i(0);if(u>1)return fail(o,"Invalid disk unit");
    wr32(SIZE+4*u,0);wr(MOUNT,rd(MOUNT)^(1u<<u));image_size[u]=0;names[u][0]=0;return OPE_OK;
}
// Raw external ROM at segment 15:$2000..$3FFF, not a PRG.
int read_replacement(const char *path,bool exact,OpOut &o){
    SvcFile *f=api->fs->open(path,false);if(!f)return fail(o,"Cannot open ROM image");
    uint64_t size=api->fs->fsize(f);
    if(!size || size>8192 || (exact && size!=8192)){api->fs->close(f);return fail(o,exact?"Kernal must be exactly 8192 bytes":"Cartridge must be 1..8192 raw bytes");}
    memset(rom_stage,0xFF,sizeof rom_stage);
    bool ok=api->fs->read(f,0,rom_stage,(uint32_t)size);api->fs->close(f);
    return ok?OPE_OK:fail(o,"Cannot read ROM image");
}
int load_cart(CoreCtx *,const OpArgs &a,OpOut &o){
    if(read_replacement(a.s(0),false,o)!=OPE_OK)return OPE_FAILED;
    if(rd(REV)!=0xB9 || !(rd(0xA4)&2) || !bus_ok())return fail(o,"Freeze core before loading cartridge");
    wr(CFG,rd(CFG)&~0x20u);cart_name[0]=0;
    if(!upload_verified(0x112000,rom_stage,8192))return fail(o,"Cartridge verification failed; cartridge disabled");
    snprintf(cart_name,sizeof cart_name,"%s",basename_of(a.s(0)));wr(CFG,rd(CFG)|0x20);
    // Boot-time cartridge detection needs cleared guest RAM and a cold boot.
    // Both cold/release preserve the uploaded cart and its runtime mount bit.
    if(cold(o.msg,o.msglen) || release(o.msg,o.msglen))return OPE_FAILED;
    snprintf(o.msg,o.msglen,"Loaded cart @$2000: %s (hard reset)",cart_name);
    return OPE_OK;
}
int eject_cart(CoreCtx *,const OpArgs &,OpOut &){wr(CFG,rd(CFG)&~0x20u);cart_name[0]=0;return OPE_OK;}
int load_kernal(CoreCtx *,const OpArgs &a,OpOut &o){
    if(read_replacement(a.s(0),true,o)!=OPE_OK)return OPE_FAILED;
    if(!memory_checked || !bus_ok())return fail(o,"Boot core before replacing Kernal");
    unsigned f=family();memcpy(kernal_image[f],rom_stage,8192);
    snprintf(kernal_name[f],sizeof kernal_name[f],"%s",basename_of(a.s(0)));
    return warm(o.msg,o.msglen)?OPE_FAILED:OPE_OK;
}
int default_kernal(CoreCtx *,const OpArgs &,OpOut &o){
    kernal_name[family()][0]=0;
    if(warm(o.msg,o.msglen))return OPE_FAILED;
    snprintf(o.msg,o.msglen,"Default Kernal restored from %s",system_rom());
    return OPE_OK;
}
// Only 12 character-address bits are connected in the wrapper. Accept a full
// 8 KiB chip dump too, but use its first 4 KiB, exactly like the boot ROM font.
// The generic menu/file executor freezes the guest; font changes need no reset.
bool charrom_ready(){return memory_checked && rd(READY) && (rd(0xA4)&2) && bus_ok();}
int apply_charrom(OpOut &o){
    if(!charrom_ready())return fail(o,"Boot and freeze core before replacing Char ROM");
    // Retain the actual currently loaded font until replacement verification
    // succeeds. A failed upload must not change the selected filename/cache.
    get(0x10A000,scratch,4096);
    if(!bus_ok())return fail(o,"Could not back up Char ROM");
    if(upload_verified(0x10A000,rom_stage,4096))return OPE_OK;
    put(0x10A000,scratch,4096);
    return fail(o,"Char ROM verification failed; reset if the previous font was not restored");
}
int load_charrom(CoreCtx *,const OpArgs &a,OpOut &o){
    SvcFile *f=api->fs->open(a.s(0),false);
    if(!f)return fail(o,"Cannot open Char ROM image");
    uint64_t size=api->fs->fsize(f);
    if(size!=4096 && size!=8192){api->fs->close(f);return fail(o,"Char ROM must be exactly 4096 or 8192 raw bytes");}
    bool ok=api->fs->read(f,0,rom_stage,4096);api->fs->close(f);
    if(!ok)return fail(o,"Cannot read Char ROM image");
    if(apply_charrom(o)!=OPE_OK)return OPE_FAILED;
    unsigned slot=charrom_slot();memcpy(charrom_image[slot],rom_stage,4096);
    snprintf(charrom_name[slot],sizeof charrom_name[slot],"%s",basename_of(a.s(0)));
    snprintf(o.msg,o.msglen,"Loaded Char ROM: %s%s",charrom_name[slot],size==8192?" (first 4 KB used)":"");
    return OPE_OK;
}
int default_charrom(CoreCtx *,const OpArgs &,OpOut &o){
    SvcFile *f=open_rom(system_rom(),45056,o.msg,o.msglen);
    if(!f)return OPE_FAILED;
    bool ok=api->fs->read(f,0xA000,rom_stage,4096);api->fs->close(f);
    if(!ok)return fail(o,"Cannot read default Char ROM");
    if(apply_charrom(o)!=OPE_OK)return OPE_FAILED;
    charrom_name[charrom_slot()][0]=0;
    snprintf(o.msg,o.msglen,"Default Char ROM restored from %s",system_rom());
    return OPE_OK;
}
// These four settings share CFG with runtime cartridge/color-clear flags.
// Masked operations preserve each other's bits when live/reset settings apply.
int set_ram_size(CoreCtx *,const OpArgs &a,OpOut &){wr(CFG_EXT,(rd(CFG_EXT)&~3u)|(a.i(0)&3));return OPE_OK;}
int set_ramc_mode(CoreCtx *,const OpArgs &a,OpOut &){wr(CFG_EXT,(rd(CFG_EXT)&~12u)|((a.i(0)&3)<<2));return OPE_OK;}
int set_gfx(CoreCtx *,const OpArgs &a,OpOut &o){
    unsigned value=a.i(0)?16:0,old=rd(CFG_EXT);
    if((old&16)==value)return OPE_OK;
    wr(CFG_EXT,(old&~16u)|value);
    bool started=api->ctx && api->ctx->state?(api->ctx->state()&CTX_STARTED)!=0:memory_checked && rd(READY);
    if(!started)return OPE_OK;
    if(!api->ops || !api->ops->call)return fail(o,"Hard reset service unavailable after GFX change");
    OpResult result={};int rc=api->ops->call("machine.cold_reset",nullptr,0,&result);
    if(rc!=OPE_OK){snprintf(o.msg,o.msglen,"GFX reset failed: %s",result.msg);return rc;}
    if(!memory_checked || !rd(READY) || (rd(FLAGS)&0x4E)!=0x46 || !bus_ok())return fail(o,boot_status);
    snprintf(o.msg,o.msglen,"GFX Engine: %s; hard reset complete",a.i(0)?"On":"Off");
    return OPE_OK;
}
int set_region(CoreCtx *,const OpArgs &a,OpOut &){wr(CFG,(rd(CFG)&~4u)|((a.i(0)&1)<<2));return OPE_OK;}
int set_cpu_speed(CoreCtx *,const OpArgs &a,OpOut &){wr(CFG,(rd(CFG)&~8u)|((a.i(0)&1)<<3));return OPE_OK;}
int set_joysticks(CoreCtx *,const OpArgs &a,OpOut &){wr(CFG,(rd(CFG)&~128u)|((a.i(0)&1)<<7));return OPE_OK;}
int set_series(CoreCtx *,const OpArgs &a,OpOut &o){
    static const unsigned bits[]={16,0,1};
    if(a.i(0)<0 || a.i(0)>2)return fail(o,"Invalid Series");
    unsigned cfg=rd(CFG),next=bits[a.i(0)];
    if((cfg&0x11)==next)return OPE_OK;
    wr(CFG,(cfg&~0x11u)|next);
    // Saved settings are applied during startup too. The normal startup
    // sequence releases that machine; only a running machine needs a reset.
    bool started=api->ctx && api->ctx->state?
        (api->ctx->state()&CTX_STARTED)!=0:memory_checked && rd(READY);
    if(!started)return OPE_OK;
    if(!api->ops || !api->ops->call)return fail(o,"Hard reset service unavailable after Series change");
    // Use the normal reset operation so other pending reset settings are
    // committed too. Series is live, so the reset cannot reapply this handler.
    OpResult r={};int rc=api->ops->call("machine.cold_reset",nullptr,0,&r);
    if(rc!=OPE_OK){
        snprintf(o.msg,o.msglen,"Series change reset failed: %s",r.msg);
        snprintf(report_status_text,sizeof report_status_text,"FAIL: %s",o.msg);
        return rc;
    }
    snprintf(o.msg,o.msglen,"Series changed; hard reset complete");
    snprintf(report_status_text,sizeof report_status_text,"%s",o.msg);
    return OPE_OK;
}
const char *cart_state(CoreCtx *){return cart_name[0]?cart_name:"None";}
const char *kernal_state(CoreCtx *){return kernal_name[family()][0]?kernal_name[family()]:"Default";}
const char *charrom_state(CoreCtx *){return charrom_name[charrom_slot()][0]?charrom_name[charrom_slot()]:"Default";}
const char *boot_state(CoreCtx *){return boot_status;}
const char *rom_state(CoreCtx *){return vector_text;}
const char *report_state(CoreCtx *){return report_status_text;}
const char *hw_state(CoreCtx *){
    snprintf(hw_text,sizeof hw_text,"REV=%02X F=%02X CFG=%02X CTRL=%02X ERR=%u",rd(REV),rd(FLAGS),rd(CFG),rd(CTRL),rd(FAULT));return hw_text;
}
const char *cpu_state(CoreCtx *){
    unsigned long pc=(static_cast<unsigned long>(rd(0x11E)&15)<<16)|(unsigned(rd(0x11D))<<8)|rd(0x11C);
    snprintf(cpu_text,sizeof cpu_text,"PC=%05lX OP=%02X Frames=%lu",pc,rd(0x113),(unsigned long)rd32(0xA8));return cpu_text;
}
const char *led_state(CoreCtx *){
    unsigned v=rd(0x124);volatile uint8_t *sel=host_window("host_case_led");
    snprintf(led_text,sizeof led_text,"Live=%u Seen=%u Test=%u Host=%02X",v&3,(v>>2)&3,(v>>4)&1,sel?*sel:255);return led_text;
}
int diagnostics_led(CoreCtx *ctx,const OpArgs &,OpOut &o){snprintf(o.msg,o.msglen,"%s",led_state(ctx));return OPE_OK;}
// The host uses nonempty media state as the mounted flag for drive actions.
const char *disk0(CoreCtx *){return image_size[0]?names[0]:"";}
const char *disk1(CoreCtx *){return image_size[1]?names[1]:"";}
const char *state(CoreCtx *){snprintf(status_text,sizeof status_text,"%s, %u KiB",family()?"P (VIC-II)":(rd(CFG)&1)?"B-High (CRTC)":"B-Low (CRTC)",bank_count()*64);return status_text;}
const ArgSpec path_args[]={ARG_PATH("path")};
const ArgSpec mount_args[]={ARG_PATH("path"),ARG_INT("unit",0,1)};
const ArgSpec unit_args[]={ARG_INT("unit",0,1)};
const ArgSpec onoff_args[]={ARG_INT("value",0,1)};
const ArgSpec ram_size_args[]={ARG_INT("value",0,3)};
const ArgSpec ramc_args[]={ARG_INT("value",0,2)};
const ArgSpec series_args[]={ARG_INT("value",0,2)};
const LibOpDecl ops[]={ {"cbm2.set_gfx",onoff_args,1,set_gfx},{"cbm2.set_ram_size",ram_size_args,1,set_ram_size},{"cbm2.set_ramc_mode",ramc_args,1,set_ramc_mode}, {"cbm2.load_prg",path_args,1,load_prg},{"cbm2.run_prg",path_args,1,run_prg},{"cbm2.reset_soft",nullptr,0,reset_soft},{"cbm2.mount",mount_args,2,mount},{"cbm2.eject",unit_args,1,eject},
    {"cbm2.load_cbm2",path_args,1,load_cbm2},{"cbm2.reset_load_cbm2",path_args,1,reset_load_cbm2},{"cbm2.boot",nullptr,0,boot},{"cbm2.diagnostics",nullptr,0,diagnostics},
    {"cbm2.diagnostics_cpu",nullptr,0,diagnostics_cpu},{"cbm2.diagnostics_rom",nullptr,0,diagnostics_rom},
    {"cbm2.diagnostics_boot_status",nullptr,0,diagnostics_boot_status},
    {"cbm2.diagnostics_file",path_args,1,diagnostics_file},{"cbm2.boot_file",path_args,1,boot_file},
    {"cbm2.save_diagnostics",nullptr,0,save_diagnostics},{"cbm2.led_enable",nullptr,0,led_enable},{"cbm2.led_set",onoff_args,1,led_set},
    {"cbm2.load_cart",path_args,1,load_cart},{"cbm2.eject_cart",nullptr,0,eject_cart},
    {"cbm2.load_kernal",path_args,1,load_kernal},{"cbm2.default_kernal",nullptr,0,default_kernal},
    {"cbm2.load_charrom",path_args,1,load_charrom},{"cbm2.default_charrom",nullptr,0,default_charrom},
    {"cbm2.diagnostics_led",nullptr,0,diagnostics_led},
    {"cbm2.set_series",series_args,1,set_series},{"cbm2.set_region",onoff_args,1,set_region},
    {"cbm2.set_cpu_speed",onoff_args,1,set_cpu_speed},{"cbm2.set_joysticks",onoff_args,1,set_joysticks} };
const LibStateDecl states[]={{"cbm2.gfx_lock",gfx_lock},{"cbm2.model",state},{"cbm2.ramc_lock",ramc_lock},{"cbm2.cpu_speed_lock",cpu_speed_lock},{"cbm2.joysticks_lock",joysticks_lock},{"cbm2.disk0",disk0},{"cbm2.disk1",disk1},
    {"cbm2.cart",cart_state},{"cbm2.kernal",kernal_state},{"cbm2.charrom",charrom_state},{"cbm2.boot_status",boot_state},{"cbm2.rom_status",rom_state},
    {"cbm2.report_status",report_state},{"cbm2.hw_status",hw_state},{"cbm2.cpu_status",cpu_state},{"cbm2.led_status",led_state}};
const CoreHooks hooks={offsetof(CoreHooks,start),init,release,warm,cold,0,0};
const LibExportDecl exports[]={{"corehooks",1,&hooks,(uint32_t)offsetof(CoreHooks,start)}};
}
extern "C" int cbm2_register(const LibApi *a,LibRecord *out){
    if(a->abi_major!=U2A_ABI_MAJOR)return 1;
    api=a;out->ops=ops;out->nops=sizeof ops/sizeof ops[0];out->states=states;out->nstates=sizeof states/sizeof states[0];
    out->export_list=exports;out->nexport_list=1;return 0;
}
