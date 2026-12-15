#include <assert.h>
#include <vector>
#include <string>
#include <map>
#include <cstring>
#include "../app/lib/cbm2.cc"
struct SvcFile {std::vector<uint8_t> data;};
static std::map<std::string,SvcFile> files;
static std::vector<uint8_t> ddr(0x1000000,0xFF),local(0x130000,0);
static uint8_t regs[512]={};
static uint32_t ai=0;
static unsigned ddr_writes=0;
static bool corrupt_ddr=false;
static bool corrupt_charrom=false;
static unsigned charrom_writes=0;
static bool host_reset=true, stuck_host_reset=false, guest_stopped=true;
static unsigned host_reset_calls=0;
static void update_flags(){regs[0x10C]=(regs[0x10C]&~0x0A) | (regs[0x109]?2:0) | ((host_reset || (regs[0xA0]&1) || !regs[0x109])?8:0);}
static void mode_reset_test(bool on){host_reset=on || stuck_host_reset;host_reset_calls++;update_flags();}
static uint8_t read_reg(uint32_t r){
 if(r==0x104){uint32_t a=ai++;if(a<0xF0000)return ddr[a]^(corrupt_ddr?1:0);uint8_t v=a<local.size()?local[a]:0xFF;return corrupt_charrom && a==0x10A000 && v==0x5A?v^1:v;}
 return regs[r];
}
static void write_reg(uint32_t r,uint8_t v){
 if(r>=0x100 && r<=0x102){unsigned sh=8*(r-0x100);ai=(ai&~(255u<<sh))|((uint32_t)v<<sh);}
 else if(r==0x104){if(ai>=0x10A000 && ai<0x10B000)charrom_writes++;if(ai<0xF0000)ddr[ai]=v;else if(ai<local.size())local[ai]=v;ai++;}
 else {regs[r]=v;if(r==0xA0 || r==0x109)update_flags();}
}
static void dwrite(uint32_t a,const void*p,uint32_t n){assert(a+n<=ddr.size());memcpy(ddr.data()+a,p,n);ddr_writes++;}
static SvcFile *fopen_test(const char *p,bool){auto it=files.find(p);return it==files.end()?nullptr:&it->second;}
static bool fread_test(SvcFile*f,uint64_t a,void*p,uint32_t n){if(a+n>f->data.size())return false;memcpy(p,f->data.data()+a,n);return true;}
static uint64_t fsize_test(SvcFile*f){return f->data.size();}
static void fclose_test(SvcFile*){}
static bool debug_dir_created=false;
static bool mkdir_test(const char*p){if(strcmp(p,"/cores/cbm2/debug"))return false;debug_dir_created=true;return true;}
static bool save_test(const char*p,const void*data,uint32_t n){if(!strcmp(p,"/cores/cbm2/debug/cbm2-diagnostics.txt") && !debug_dir_created)return false;const auto*b=static_cast<const uint8_t*>(data);files[p].data.assign(b,b+n);return true;}
static bool core_folder_test(const char*sub,char*p,int n){return snprintf(p,n,"/cores/cbm2/%s",sub)<n;}
static bool simulate_reset_boot=false, boot_timeout=false, freeze_timeout=false;
static unsigned boot_waits=0;
static void stop_test(bool on){guest_stopped=on;}
static void delay_test(uint32_t us){
 if(simulate_reset_boot && !host_reset && !guest_stopped && !(regs[0xA0]&1) && us==50000){
  boot_waits++;
  if(!boot_timeout){const uint8_t text[]={0x12,5,1,4,0x19,0x2E};memcpy(local.data()+0xFD0A0,text,sizeof text);}
 }
 if(simulate_reset_boot){
  bool held=guest_stopped && !freeze_timeout;
  regs[0xA4]=(regs[0xA0]&1)|(held?2:0);
  regs[0x10C]=(regs[0x10C]&~1)|(held?1:0);
 }
}
static int selected_series=-1,selected_joysticks=0;
static int cfg_value_test(const char*key,int fallback){if(!strcmp(key,"Series"))return selected_series;if(!strcmp(key,"P500 joysticks"))return selected_joysticks;return fallback;}
static unsigned notices=0;
static std::string last_notice;
static void notice_test(const char*title,const char*text){assert(!strcmp(title,"Validate ROMs / cold boot"));notices++;last_notice=text;}
static unsigned ctx_flags=0,series_resets=0;
static bool swallow_reset_failure=false;
static unsigned video_width=0,video_height=0,fit_x=0,fit_y=0;
static uint32_t ctx_state_test(){return ctx_flags;}
static int reset_call_test(const char*name,const OpIn*in,int nin,OpResult*r){
 if(!strcmp(name,"video.geometry")){
  assert(nin==2 && !strcmp(in[0].name,"width") && !strcmp(in[1].name,"height"));
  video_width=in[0].i;video_height=in[1].i;return r->code=OPE_OK;
 }
 if(!strcmp(name,"video.fit_aspect")){
  assert(nin==2 && !strcmp(in[0].name,"x") && !strcmp(in[1].name,"y"));
  fit_x=in[0].i;fit_y=in[1].i;return r->code=OPE_OK;
 }
 assert(!strcmp(name,"machine.cold_reset") && nin==0);series_resets++;
 if(simulate_reset_boot)regs[0x112]=0;
 r->code=(cold(r->msg,sizeof r->msg) || release(r->msg,sizeof r->msg))?OPE_FAILED:OPE_OK;
 if(swallow_reset_failure)r->code=OPE_OK;
 return r->code;
}
static uint8_t case_led=0x70,bling=0;
static unsigned led_select_calls=0;
static void select_led_test(uint8_t v){case_led=v;led_select_calls++;}
static volatile uint8_t *window_test(const char*name,uint32_t*n){
 *n=1;if(!strcmp(name,"host_case_led"))return &case_led;
 if(!strcmp(name,"host_bling_enable"))return &bling;
 *n=0;return nullptr;
}
int main(){
 SvcIo io={};io.size=sizeof io;io.window=window_test;io.rd=read_reg;io.wr=write_reg;io.ddr_write=dwrite;io.delay_us=delay_test;io.mode_reset=mode_reset_test;io.stop=stop_test;
 SvcFs fs={};fs.open=fopen_test;fs.read=fread_test;fs.fsize=fsize_test;fs.close=fclose_test;fs.save=save_test;fs.mkdir=mkdir_test;
 SvcCtx ctx={};ctx.core_folder=core_folder_test;ctx.state=ctx_state_test;
 LibApi a={};a.abi_major=U2A_ABI_MAJOR;a.io=&io;a.fs=&fs;a.ctx=&ctx;
 SvcOps service_ops={};service_ops.call=reset_call_test;a.ops=&service_ops;
 SvcBoard board={};board.size=sizeof board;board.case_led_select=select_led_test;a.board=&board;
 SvcDlg dlg={};dlg.message=notice_test;
 LibRecord rec={};assert(cbm2_register(&a,&rec)==0);assert(rec.nops==31 && rec.nstates==16);
 char msg[320];regs[0x108]=1;regs[0x10A]=0xB9;regs[0x10C]=0x44;
 regs[0x10A]=0xB4;assert(init(msg,sizeof msg)!=0 && strstr(msg,"Wrong gateware revision"));
 assert(regs[0x109]==0 && host_reset);regs[0x10A]=0xB9;
 SvcSettings settings={};settings.size=sizeof settings;settings.cfg_value=cfg_value_test;a.settings=&settings;
 assert(!*cpu_speed_lock(nullptr));
 assert(!*ramc_lock(nullptr));
 assert(!strcmp(joysticks_lock(nullptr),"Default"));
 selected_series=0;assert(!strcmp(cpu_speed_lock(nullptr),"1 MHz") && regs[0x108]==1);
 assert(!strcmp(ramc_lock(nullptr),"Char ROM"));
 assert(!*joysticks_lock(nullptr));
 regs[0x108]=0x10;
 for(int series=1;series<=2;series++){selected_series=series;assert(!*cpu_speed_lock(nullptr) && !*ramc_lock(nullptr) && regs[0x108]==0x10);for(int swap=0;swap<=1;swap++){selected_joysticks=swap;assert(!strcmp(joysticks_lock(nullptr),swap?"Swapped":"Default"));}}
 selected_series=-1;assert(!strcmp(cpu_speed_lock(nullptr),"1 MHz"));regs[0x108]=1;
 files["/cores/cbm2/roms/boot2.rom"].data.resize(45056);
 for(unsigned i=0;i<45056;i++)files["/cores/cbm2/roms/boot2.rom"].data[i]=(i*13)^0xA5;
 assert(init(msg,sizeof msg)==0);assert(regs[0x109]==0 && (regs[0xA0]&1));
 assert(ddr[0x10000]==0 && ddr[0xF0000]==0 && ddr[0x800000]==0 && ddr[0xB60000]==0);
 assert(release(msg,sizeof msg)==0);assert(regs[0x109]==1 && !(regs[0xA0]&1));assert(!host_reset && host_reset_calls>=2);
 assert(case_led==0x74 && bling==0xB1 && led_select_calls>0);
 assert(local[0x108123]==files["/cores/cbm2/roms/boot2.rom"].data[0x8123]);
 assert(video_width==720 && video_height==400 && fit_x==35 && fit_y==54);
 regs[0xA4]=2;regs[0x10C]=0x67;
 files["/good.prg"].data={3,0,1,2,3,4};
 OpArgs in={};in.sv[0]="/good.prg";OpOut out={};out.msg=msg;out.msglen=sizeof msg;
 assert(load_prg(nullptr,in,out)==OPE_OK);
 assert(ddr[0x10003]==1 && ddr[0x10006]==4);
 assert(local[0xF002D]==3 && local[0xF002F]==7 && local[0xF0098]==1);
 assert(local[0xF00D1]==0); // load only does not enqueue RUN
 assert(run_prg(nullptr,in,out)==OPE_OK);
 assert(local[0xF00D1]==4 && !memcmp(local.data()+0xF03AB,"RUN\r",4));
 unsigned run_before=ddr_writes;
 assert(run_prg(nullptr,in,out)==OPE_FAILED && ddr_writes==run_before);
 local[0xF00D1]=0;
 files["/code.prg"].data={0,0x20,0x4C,0,0x20};in.sv[0]="/code.prg";
 assert(run_prg(nullptr,in,out)==OPE_OK);
 assert(regs[0x10D]==0 && regs[0x10E]==0x20 && regs[0x10F]==1 && regs[0x112]==1);
 assert(ddr[0x12000]==0x4C);regs[0x112]=0;
 ddr[0x12000]=0xAA;local[0xF0700]=0xBB;
 assert(reset_soft(nullptr,in,out)==OPE_OK && !host_reset);
 assert(ddr[0x12000]==0xAA && local[0xF0700]==0xBB);
 regs[0x10C]=0x67;
 files["/bad.prg"].data={255,255,1,2};in.sv[0]="/bad.prg";
 unsigned before=ddr_writes;assert(load_prg(nullptr,in,out)==OPE_FAILED);assert(ddr_writes==before);
 // CRC16 check vector from the USBKAV specification.
 assert(crc16(0xFFFF,reinterpret_cast<const uint8_t*>("123456789"),9)==0x29B1);
 files["/good.cbm2"].data={0x81,0x00,0x20,9,0,0xB1,0x29,'1','2','3','4','5','6','7','8','9',0x0F,0x00,0xD0,1,0,0x77,0x12,0x34,0x12,0,0};
 in.sv[0]="/good.cbm2";
 // Actual guest reset is not represented in machine.status.
 regs[0x10C]=0x6F;assert(load_cbm2(nullptr,in,out)==OPE_FAILED);assert(strstr(msg,"FLAGS=6F"));
 regs[0x10C]=0x67;assert(load_cbm2(nullptr,in,out)==OPE_OK);
 assert(!memcmp(ddr.data()+0x12000,"123456789",9));assert(local[0xFD000]==0x77);
 assert(regs[0x112]==1 && regs[0x10D]==0x34 && regs[0x10E]==0x12 && regs[0x10F]==2);
 regs[0x112]=0;
 assert(diagnostics(nullptr,in,out)==OPE_OK && strstr(msg,"F=67"));
 assert(diagnostics_cpu(nullptr,in,out)==OPE_OK && strstr(msg,"FETCH="));
 assert(diagnostics_rom(nullptr,in,out)==OPE_OK && strstr(msg,"RESET="));
 assert(diagnostics_boot_status(nullptr,in,out)==OPE_OK && strstr(msg,"verified"));
 assert(diagnostics_file(nullptr,in,out)==OPE_OK && strstr(msg,"report saved"));
 {const auto &r=files["/good.cbm2.diagnostics.txt"].data;std::string report(r.begin(),r.end());assert(report.find("v0.1.9")!=std::string::npos && report.find("F=67")!=std::string::npos && report.find("FETCH=")!=std::string::npos && report.find("Char ROM: Default")!=std::string::npos && report.find("host selector: 74")!=std::string::npos);}
 assert(files["/good.cbm2"].data[0]==0x81);
 files["/bad.cbm2"].data={0x81,0x00,0x20,1,0,0,0,0xDE};in.sv[0]="/bad.cbm2";
 assert(load_cbm2(nullptr,in,out)==OPE_FAILED);assert(strstr(msg,"CRC16"));assert(ddr[0x12000]=='1');
 files["/bad.cbm2"].data={1,0,0x20,1,0,0x99,3,0,0x20,1,0,0x88};
 assert(load_cbm2(nullptr,in,out)==OPE_FAILED);assert(ddr[0x12000]=='1');
 files["/bad.cbm2"].data={0x11,0,0x20,0,0,1,0,0x20,0,0};assert(load_cbm2(nullptr,in,out)==OPE_FAILED);
 files["/bad.cbm2"].data={0x21,0,0x20,1,0,0x55};assert(load_cbm2(nullptr,in,out)==OPE_FAILED);
 files["/bad.cbm2"].data={0x0F,0,0xE0,1,0,0x55};assert(load_cbm2(nullptr,in,out)==OPE_FAILED);
 files["/only.cbm2"].data={0x81,0x34,0x12,0,0,0,0};in.sv[0]="/only.cbm2";assert(load_cbm2(nullptr,in,out)==OPE_OK && regs[0x112]==0);
 regs[0xA4]=0;in.sv[0]="/good.prg";assert(load_prg(nullptr,in,out)==OPE_FAILED);
 files["/disk.d64"].data.resize(174848,0x41);in.sv[0]="/disk.d64";in.iv[1]=0;
 assert(!*disk0(nullptr) && !*disk1(nullptr));
 assert(mount(nullptr,in,out)==OPE_FAILED && strstr(msg,"Missing dos4040.rom"));
 files["/cores/cbm2/roms/dos4040-901468-14-16.bin"].data.resize(12288,0x37);
 assert(mount(nullptr,in,out)==OPE_FAILED && strstr(msg,"Missing ctl4040.rom"));
 files["/cores/cbm2/roms/ctl4040.rom"].data.resize(1024,0x65);
 assert(mount(nullptr,in,out)==OPE_OK);assert(regs[0x110]==3 && ddr[0x400000]==0x41);
 assert(!strcmp(disk0(nullptr),"/disk.d64") && !*disk1(nullptr));
 assert(local[0x129000]==0x37 && local[0x12C000]==0x65 && local[0x12C400]==0x65);
 files["/disk.d80"].data.resize(533248);in.sv[0]="/disk.d80";in.iv[1]=1;
 assert(mount(nullptr,in,out)==OPE_FAILED);
 in.iv[0]=0;assert(eject(nullptr,in,out)==OPE_OK);assert(image_size[0]==0);
 assert(!*disk0(nullptr) && !*disk1(nullptr));
 // Startup DDR mismatch and missing-ROM errors retain reset.
 corrupt_ddr=true;assert(init(msg,sizeof msg)!=0);assert(strstr(msg,"DDR2 host/guest mismatch"));assert(regs[0x109]==0 && (regs[0xA0]&1));
 unsigned validation_resets=series_resets;
 assert(boot(nullptr,in,out)==OPE_FAILED && notices==0 && series_resets==validation_resets+1);
 swallow_reset_failure=true;assert(boot(nullptr,in,out)==OPE_FAILED);swallow_reset_failure=false;
 assert(!strncmp(report_state(nullptr),"FAIL:",5));corrupt_ddr=false;
 assert(init(msg,sizeof msg)==0);files.erase("/cores/cbm2/roms/boot2.rom");
 assert(release(msg,sizeof msg)!=0 && regs[0x109]==0 && (regs[0xA0]&1));
 assert(init(msg,sizeof msg)!=0 && strstr(msg,"Missing boot2.rom"));
 files["/cores/cbm2/roms/boot2.rom"].data.resize(17);assert(init(msg,sizeof msg)!=0 && strstr(msg,"expected 45056"));
 files["/cores/cbm2/roms/boot2.rom"].data.resize(45056);regs[0x10C]=0x67;
 assert(init(msg,sizeof msg)==0);stuck_host_reset=true;
 assert(release(msg,sizeof msg)!=0 && strstr(msg,"Guest reset/ready check failed"));assert(host_reset && !regs[0x109]);
 stuck_host_reset=false;assert(init(msg,sizeof msg)==0);assert(release(msg,sizeof msg)==0 && !host_reset);
 in.sv[0]="/good.cbm2";
 assert(boot_file(nullptr,in,out)==OPE_OK && strstr(msg,"report saved"));
 assert(notices==0); // A file-browser sidecar save remains noninteractive.
 {const auto &r=files["/good.cbm2.boot.txt"].data;std::string report(r.begin(),r.end());assert(report.find("PASS:")!=std::string::npos);}
 a.dlg=&dlg;
 validation_resets=series_resets;
 assert(boot(nullptr,in,out)==OPE_OK && notices==0 && !strncmp(msg,"PASS:",5) && series_resets==validation_resets+1);
 assert(!strcmp(report_state(nullptr),msg) && !host_reset && regs[0x109]==1);
 a.dlg=nullptr;assert(boot(nullptr,in,out)==OPE_OK && !strncmp(report_state(nullptr),"PASS:",5));
 // Saved settings can be committed between init and release. Test expanded
 // RAM after that transition, then restore the normal B-series configuration.
 assert(init(msg,sizeof msg)==0);regs[0x125]=3;
 ddr[0xE2000]=0xBD;assert(release(msg,sizeof msg)==0);
 assert(checked_layout==3 && ddr[0xE2000]==0);
 regs[0x125]=0;assert(init(msg,sizeof msg)==0 && release(msg,sizeof msg)==0);
 // Menu report without an input file, cartridge range/padding, Kernal replacement and P500.
 OpArgs none={};assert(save_diagnostics(nullptr,none,out)==OPE_OK);
 assert(debug_dir_created && files.count("/cores/cbm2/debug/cbm2-diagnostics.txt"));
 assert(!strcmp(cart_state(nullptr),"None") && !strcmp(kernal_state(nullptr),"Default"));
 files["/cart.bin"].data={0xA9,0x42};in.sv[0]="/cart.bin";regs[0xA4]=2;
 ddr[0x12000]=0x5A;unsigned cart_reset_before=host_reset_calls;
 assert(load_cart(nullptr,in,out)==OPE_OK && (regs[0x108]&32));
 assert(!strncmp(msg,"Loaded cart @$2000: cart.bin",27));
 assert(ddr[0x12000]==0 && host_reset_calls>cart_reset_before && !host_reset && regs[0x109]==1);
 assert(local[0x112000]==0xA9 && local[0x112001]==0x42 && local[0x113FFF]==0xFF);
 files["/badcart.rom"].data.resize(8193);in.sv[0]="/badcart.rom";
 cart_reset_before=host_reset_calls;
 assert(load_cart(nullptr,in,out)==OPE_FAILED && (regs[0x108]&32));
 assert(host_reset_calls==cart_reset_before);
 assert(!strcmp(cart_state(nullptr),"cart.bin"));
 files["/kernal.rom"].data.resize(8192,0x69);in.sv[0]="/kernal.rom";
 assert(load_kernal(nullptr,in,out)==OPE_OK && local[0x108000]==0x69 && local[0x109FFF]==0x69);
 assert(!strcmp(kernal_state(nullptr),"kernal.rom"));
 assert(reset_soft(nullptr,in,out)==OPE_OK && local[0x109FFF]==0x69 && (regs[0x108]&32));
 files["/badkernal.rom"].data.resize(8191);in.sv[0]="/badkernal.rom";
 assert(load_kernal(nullptr,in,out)==OPE_FAILED && !strcmp(kernal_state(nullptr),"kernal.rom"));
 files["/cores/cbm2/roms/boot0.rom"].data.resize(45056,0x55);regs[0x108]=0x30;
 assert(init(msg,sizeof msg)==0 && release(msg,sizeof msg)==0);
 assert(!strcmp(system_rom(),"boot0.rom") && !strcmp(kernal_state(nullptr),"Default"));
 assert(local[0x108000]==0x55 && (regs[0x108]&0x20) && !(regs[0x108]&0x40));
 assert(valid_range(0,0x2000,1) && !valid_range(2,0x2000,1) && !valid_range(15,0xD400,1));
 assert(!strcmp(ramc_lock(nullptr),"Char ROM"));
 regs[0xA4]=2;regs[0x10C]=0x67;local[0xF00D1]=0;
 in.sv[0]="/good.prg";assert(run_prg(nullptr,in,out)==OPE_OK);
 assert(ddr[3]==1 && ddr[6]==4 && local[0xF009B]==0 && local[0xF0098]==0);
 assert(local[0xF00D1]==4 && !memcmp(local.data()+0xF03AB,"RUN\r",4));local[0xF00D1]=0;
 in.sv[0]="/code.prg";assert(run_prg(nullptr,in,out)==OPE_OK);
 assert(ddr[0x2000]==0x4C && regs[0x10F]==0);regs[0x112]=0;
 for(unsigned s=0;s<4;s++){
   const unsigned n[]={2,4,8,14};regs[0x125]=s|8;
   for(unsigned b=0;b<15;b++)assert(valid_range(b,0x2000,1)==(b<n[s]));
   assert(!valid_range(15,0xC000,1));
   regs[0x108]=0x21;
   for(unsigned b=0;b<15;b++)assert(valid_range(b,0x2000,1)==(b>=1 && b<=n[s]));
   assert(valid_range(15,0xC000,4096) && !valid_range(15,0xC000,4097));
   assert(!ramc_lock(nullptr)[0]);regs[0x108]=0x30;
 }
 regs[0x125]=0;
 regs[0x108]=0x21;assert(reset_soft(nullptr,in,out)==OPE_OK && local[0x109FFF]==0x69);
 assert(default_kernal(nullptr,none,out)==OPE_OK && !strcmp(kernal_state(nullptr),"Default"));
 assert(local[0x108000]==files["/cores/cbm2/roms/boot2.rom"].data[0x8000]);
 assert(eject_cart(nullptr,none,out)==OPE_OK && !strcmp(cart_state(nullptr),"None") && !(regs[0x108]&32));
 OpArgs led_args={};led_args.iv[0]=0;
 assert(led_set(nullptr,led_args,out)==OPE_OK && case_led==0x71 && bling==0xB1);
 assert(reset_soft(nullptr,none,out)==OPE_OK && case_led==0x71);
 led_args.iv[0]=1;assert(led_set(nullptr,led_args,out)==OPE_OK && case_led==0x74);
 in.sv[0]="/good.cbm2";fs.save=nullptr;assert(diagnostics_file(nullptr,in,out)==OPE_FAILED && strstr(msg,"report save failed"));
 // Startup Series application must not recursively restart the core.
 series_resets=0; // Count Series resets separately from validation resets.
 OpArgs config_args={};config_args.iv[0]=1;
 assert(set_series(nullptr,config_args,out)==OPE_OK && (regs[0x108]&0x11)==0 && series_resets==0);
 config_args.iv[0]=2;assert(set_series(nullptr,config_args,out)==OPE_OK && series_resets==0);
 // A user change invokes one hard reset; reapplying the same value does not.
 ctx_flags=CTX_STARTED|CTX_FROZEN|CTX_MENU_OPEN;
 files["/cores/cbm2/roms/boot1.rom"].data.resize(45056,0x61);
 ddr[0x12000]=0x5A;config_args.iv[0]=1;
 assert(set_series(nullptr,config_args,out)==OPE_OK && series_resets==1 && ddr[0x12000]==0 && !host_reset);
 assert(!strcmp(system_rom(),"boot1.rom") && local[0x108000]==0x61);
 assert(video_width==640 && video_height==400 && fit_x==1 && fit_y==1);
 assert(set_series(nullptr,config_args,out)==OPE_OK && series_resets==1);
 assert(set_region(nullptr,config_args,out)==OPE_OK && set_cpu_speed(nullptr,config_args,out)==OPE_OK && set_joysticks(nullptr,config_args,out)==OPE_OK);
 assert((regs[0x108]&0x11)==0 && (regs[0x108]&0x8C)==0x8C);
 config_args.iv[0]=0;assert(set_series(nullptr,config_args,out)==OPE_OK && series_resets==2 && family()==1);
 assert((regs[0x108]&0x8C)==0x8C && local[0x108000]==0x55);
 assert(video_width==408 && video_height==250 && fit_x==1 && fit_y==1);
 config_args.iv[0]=2;assert(set_series(nullptr,config_args,out)==OPE_OK && series_resets==3 && family()==0);
 // GFX is B-High only; the stored enable does not alter P/Low decoding.
 selected_series=0;assert(!strcmp(gfx_lock(nullptr),"Off"));
 selected_series=1;assert(!strcmp(gfx_lock(nullptr),"Off"));
 selected_series=2;assert(!*gfx_lock(nullptr));selected_series=-1;
 unsigned gfx_resets=series_resets;config_args.iv[0]=1;
 assert(set_gfx(nullptr,config_args,out)==OPE_OK && series_resets==gfx_resets+1);
 assert(!strcmp(ramc_lock(nullptr),"Colors") && !*joysticks_lock(nullptr));
 assert(gfx_enabled() && video_width==720 && video_height==400);
 assert(valid_range(0,0x0201,1) && !valid_entry(0,0x0201));
 assert(valid_range(0,0x0300,768) && !valid_range(0,0x02FF,2));
 assert(valid_range(0,0x0600,63000) && valid_range(0,0xFFFF,1));
 assert(!valid_range(0,0x0200,1) && !valid_range(0,0x02FF,2) && !valid_range(0,0xFFFF,2));
 assert(set_gfx(nullptr,config_args,out)==OPE_OK && series_resets==gfx_resets+1);
 files["/gfx.cbm2"].data={0,0,6,2,0,0xE0,0x03};in.sv[0]="/gfx.cbm2";
 assert(load_cbm2(nullptr,in,out)==OPE_OK && ddr[0x0600]==0xE0 && ddr[0x0601]==0x03);
 files["/gfx.cbm2"].data={0,0,2,1,0,0xFF};assert(load_cbm2(nullptr,in,out)==OPE_FAILED);
 config_args.iv[0]=0;assert(set_ramc_mode(nullptr,config_args,out)==OPE_OK && ramc_mode()==2 && !strcmp(ramc_lock(nullptr),"Colors"));
 selected_series=1;assert(*joysticks_lock(nullptr) && !*ramc_lock(nullptr));selected_series=2;assert(!*joysticks_lock(nullptr) && !strcmp(ramc_lock(nullptr),"Colors"));selected_series=-1;
 config_args.iv[0]=3;assert(set_ram_size(nullptr,config_args,out)==OPE_OK && (regs[0x125]&19)==19);
 config_args.iv[0]=2;assert(set_ramc_mode(nullptr,config_args,out)==OPE_OK && regs[0x125]==27);
 ddr[0x0600]=0x23;ddr[0x800000]=0x77;
 assert(release(msg,sizeof msg)==0 && ddr[0x0600]==0 && ddr[0x800000]==0 && video_width==720 && video_height==400);
 config_args.iv[0]=0;assert(set_gfx(nullptr,config_args,out)==OPE_OK && !gfx_enabled());
 assert((regs[0x125]&15)==11 && video_width==720 && video_height==400 && !valid_range(0,0x0600,1));
 // Char ROM replacement is live, bounded to 4 KiB, and cached per profile.
 regs[0xA4]=2;regs[0x10C]=0x67;
 assert(!strcmp(charrom_state(nullptr),"Default") && charrom_slot()==2);
 files["/font.bin"].data.resize(4096);
 for(unsigned i=0;i<4096;i++)files["/font.bin"].data[i]=(i*7)^0xA5;
 unsigned font_resets=host_reset_calls;
 ddr[0x12000]=0x91;local[0xF0700]=0x83;local[0x10B000]=0xBD;
 in.sv[0]="/font.bin";assert(load_charrom(nullptr,in,out)==OPE_OK);
 assert(!strcmp(charrom_state(nullptr),"font.bin") && strstr(msg,"Loaded Char ROM"));
 assert(!memcmp(local.data()+0x10A000,files["/font.bin"].data.data(),4096));
 assert(host_reset_calls==font_resets && ddr[0x12000]==0x91 && local[0xF0700]==0x83 && local[0x10B000]==0xBD);
 for(unsigned size:{0u,4095u,4097u,8191u,8193u}){
  files["/wrong-font.rom"].data.resize(size,0x19);in.sv[0]="/wrong-font.rom";
  unsigned writes=charrom_writes;
  assert(load_charrom(nullptr,in,out)==OPE_FAILED && strstr(msg,"4096 or 8192"));
  assert(charrom_writes==writes && !strcmp(charrom_state(nullptr),"font.bin"));
 }
 files["/wide.rom"].data.resize(8192,0xC9);
 memset(files["/wide.rom"].data.data(),0x72,4096);in.sv[0]="/wide.rom";
 assert(load_charrom(nullptr,in,out)==OPE_OK && strstr(msg,"first 4 KB used"));
 for(unsigned i=0;i<4096;i++)assert(local[0x10A000+i]==0x72);
 assert(local[0x10B000]==0xBD && !strcmp(charrom_state(nullptr),"wide.rom"));
 assert(host_reset_calls==font_resets);
 files["/corrupt-font.bin"].data.resize(4096,0x5A);in.sv[0]="/corrupt-font.bin";
 corrupt_charrom=true;assert(load_charrom(nullptr,in,out)==OPE_FAILED && strstr(msg,"verification failed"));corrupt_charrom=false;
 assert(!strcmp(charrom_state(nullptr),"wide.rom"));
 for(unsigned i=0;i<4096;i++)assert(local[0x10A000+i]==0x72);
 in.sv[0]="/font.bin";regs[0xA4]=0;unsigned writes=charrom_writes;
 assert(load_charrom(nullptr,in,out)==OPE_FAILED && charrom_writes==writes);regs[0xA4]=2;
 memory_checked=false;assert(load_charrom(nullptr,in,out)==OPE_FAILED && charrom_writes==writes);memory_checked=true;
 assert(cold(msg,sizeof msg)==0 && release(msg,sizeof msg)==0);
 assert(!strcmp(charrom_state(nullptr),"wide.rom") && local[0x10A000]==0x72);
 assert(reset_soft(nullptr,none,out)==OPE_OK && local[0x10AFFF]==0x72);
 {auto original=files["/cores/cbm2/roms/boot2.rom"];files.erase("/cores/cbm2/roms/boot2.rom");
  assert(default_charrom(nullptr,none,out)==OPE_FAILED && !strcmp(charrom_state(nullptr),"wide.rom") && local[0x10A000]==0x72);
  files["/cores/cbm2/roms/boot2.rom"]=original;}
 config_args.iv[0]=1;assert(set_series(nullptr,config_args,out)==OPE_OK);
 assert(charrom_slot()==1 && !strcmp(charrom_state(nullptr),"Default") && local[0x10A000]==0x61);
 files["/low.rom"].data.resize(4096,0x31);in.sv[0]="/low.rom";
 assert(load_charrom(nullptr,in,out)==OPE_OK && local[0x10A000]==0x31);
 config_args.iv[0]=0;assert(set_series(nullptr,config_args,out)==OPE_OK);
 assert(charrom_slot()==0 && !strcmp(charrom_state(nullptr),"Default") && local[0x10A000]==0x55);
 files["/p500.bin"].data.resize(8192,0x99);memset(files["/p500.bin"].data.data(),0x24,4096);in.sv[0]="/p500.bin";
 assert(load_charrom(nullptr,in,out)==OPE_OK && local[0x10A000]==0x24);
 config_args.iv[0]=2;assert(set_series(nullptr,config_args,out)==OPE_OK);
 assert(!strcmp(charrom_state(nullptr),"wide.rom") && local[0x10A000]==0x72);
 font_resets=host_reset_calls;assert(default_charrom(nullptr,none,out)==OPE_OK && !strcmp(charrom_state(nullptr),"Default"));
 assert(!memcmp(local.data()+0x10A000,files["/cores/cbm2/roms/boot2.rom"].data.data()+0xA000,4096));
 assert(host_reset_calls==font_resets);
 config_args.iv[0]=1;assert(set_series(nullptr,config_args,out)==OPE_OK && !strcmp(charrom_state(nullptr),"low.rom") && local[0x10A000]==0x31);
 assert(default_charrom(nullptr,none,out)==OPE_OK && local[0x10A000]==0x61);
 config_args.iv[0]=0;assert(set_series(nullptr,config_args,out)==OPE_OK && !strcmp(charrom_state(nullptr),"p500.bin") && local[0x10A000]==0x24);
 assert(default_charrom(nullptr,none,out)==OPE_OK && local[0x10A000]==0x55);
 // Reset & Load: boot ROM workspace first, then upload into the re-frozen CPU.
 regs[0x108]=1;regs[0x125]=0;regs[0xA0]=0;regs[0xA4]=2;regs[0x10C]=0x67;
 files["/reset.cbm2"].data={0x11,0,0x20,1,0,0x5A};in.sv[0]="/reset.cbm2";
 simulate_reset_boot=true;boot_waits=0;unsigned reset_count=series_resets;
 ddr[0x12000]=0x91;ddr[0x13000]=0x92;
 assert(reset_load_cbm2(nullptr,in,out)==OPE_OK && series_resets==reset_count+1);
 assert(boot_waits>0 && ddr[0x12000]==0x5A && ddr[0x13000]==0);
 assert(guest_stopped && !(regs[0xA0]&1) && regs[0x112]==1 && regs[0x10F]==1 && regs[0x10E]==0x20);
 // Load without an execute flag leaves execution clear.
 files["/reset.cbm2"].data[0]=1;
 assert(reset_load_cbm2(nullptr,in,out)==OPE_OK && regs[0x112]==0);
 reset_count=series_resets;ddr[0x13000]=0xA5;
 in.sv[0]="/missing.cbm2";assert(reset_load_cbm2(nullptr,in,out)==OPE_FAILED && series_resets==reset_count);
 files["/malformed.cbm2"].data={1,0,0x20,2,0,0x99};in.sv[0]="/malformed.cbm2";
 assert(reset_load_cbm2(nullptr,in,out)==OPE_FAILED && series_resets==reset_count && ddr[0x13000]==0xA5);
 files["/malformed.cbm2"].data={0x81,0,0x20,1,0,0,0,0x99};
 assert(reset_load_cbm2(nullptr,in,out)==OPE_FAILED && strstr(msg,"CRC16") && series_resets==reset_count);
 in.sv[0]="/reset.cbm2";io.stop=nullptr;
 assert(reset_load_cbm2(nullptr,in,out)==OPE_FAILED && strstr(msg,"stop service unavailable") && series_resets==reset_count);
 io.stop=stop_test;boot_timeout=true;
 assert(reset_load_cbm2(nullptr,in,out)==OPE_FAILED && strstr(msg,"BASIC did not reach READY") && guest_stopped);
 assert(ddr[0x12000]==0 && regs[0x112]==0);boot_timeout=false;
 freeze_timeout=true;
 assert(reset_load_cbm2(nullptr,in,out)==OPE_FAILED && strstr(msg,"not running/frozen") && ddr[0x12000]==0);
 freeze_timeout=false;
 corrupt_ddr=true;swallow_reset_failure=true;
 assert(reset_load_cbm2(nullptr,in,out)==OPE_FAILED && strstr(msg,"DDR2 host/guest mismatch") && regs[0x109]==0);
 corrupt_ddr=false;swallow_reset_failure=false;simulate_reset_boot=false;
 puts("PASS Reset & Load: reset/READY/freeze/upload order, execution flags, pre-reset file/CRC rejection, boot timeout, freeze timeout and swallowed reset failure");
 assert(diagnostics_led(nullptr,none,out)==OPE_OK && strstr(msg,"Live="));
 puts("PASS Char ROM: 4/8 KiB files, first-half bounds, invalid-size/freeze checks, failed-upload restoration, live load/default without resets, reset persistence and independent P500/B-Low/B-High selections");
 puts("PASS app: DDR2 startup check/mismatch, ROM validation, PRG load/run, soft reset, CBM2 CRC/bounds/flags/execution request, controller ROM mirroring, mount/eject, LED host settings, menu report, cart and Kernal replacement, P500 profile, expanded banks and model-specific PRG");
}
