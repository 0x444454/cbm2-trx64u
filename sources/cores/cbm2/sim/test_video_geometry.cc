#include <cassert>
#include <map>
#include <cstdio>
#include "video.h"
#include "videomode.h"
struct Px : PxPort {
 std::map<unsigned,unsigned> regs;
 void w32(uint32_t r,uint32_t v) override {regs[r]=v;}
};
int main(){
 VideoDesc d={};d.bpp=4;d.w=720;d.h=400;d.scale=2;d.x0=240;d.y0=140;d.nbuf=4;d.fb_base=0x1800000;d.fb_stride=0x120000;
 Px px;Video v(d,&px,nullptr);v.set_gateware(true);v.set_mode(VID_HDMI_1080P,VID_SYS_PAL50);v.show();
 assert(v.out_w()==1440 && v.out_h()==800);assert((px.regs[PX_CTRL]&15)==5);
 assert(v.set_fit_aspect(35,54));
 assert(v.out_w()==1440 && v.out_h()==800); // Integer unchanged.
 v.set_scale_mode(VID_SCALE_FIT);assert(v.out_w()==1260 && v.out_h()==1080 && v.x0()==330 && v.y0()==0);
 assert(px.regs[PX_OSIZE]==((1080u<<16)|1260));
 v.set_mode(VID_HDMI_720P,VID_SYS_NTSC60);assert(v.out_w()==840 && v.out_h()==720 && v.x0()==220);
 v.set_mode(VID_HDMI_1080P,VID_SYS_PAL50);
 v.set_scale_mode(VID_SCALE_FILL);assert(v.out_w()==1920 && v.out_h()==1080);
 v.set_scale_mode(VID_SCALE_INTEGER);assert(v.out_w()==1440 && v.out_h()==800);
 assert(!v.set_fit_aspect(0,54) && !v.set_fit_aspect(35,0) && !v.set_fit_aspect(256,54));
 assert(v.set_fit_aspect(1,1));
 assert(v.set_geometry(384,270));assert(v.out_w()==1536 && v.out_h()==1080);assert(px.regs[PX_STRIDE]==1536);
 v.set_scale_mode(VID_SCALE_FIT);assert(v.out_w()==1536 && v.out_h()==1080);
 v.set_scale_mode(VID_SCALE_FILL);assert(v.out_w()==1920 && v.out_h()==1080);
 v.set_smoothing(true);
 assert(v.set_geometry(408,250) && v.scale_mode()==VID_SCALE_FILL && v.smoothing());assert(px.regs[PX_STRIDE]==1632);
 v.set_scale_mode(VID_SCALE_FIT);assert(v.out_w()==1762 && v.out_h()==1080);
 v.set_scale_mode(VID_SCALE_INTEGER);assert(v.out_w()==1632 && v.out_h()==1000);
 assert(v.set_geometry(640,400));assert(v.out_w()==1280 && v.out_h()==800);
 v.set_scale_mode(VID_SCALE_FIT);assert(v.out_w()==1728 && v.out_h()==1080);
 v.set_scale_mode(VID_SCALE_FILL);assert(v.out_w()==1920 && v.out_h()==1080);
 assert(!v.set_geometry(728,400) && !v.set_geometry(385,270) && !v.set_geometry(384,0));
 assert(v.source_w()==640 && v.source_h()==400);
 // GFX is composed before scaling and keeps exactly the text geometry.
 assert(v.set_geometry(720,400));assert(v.set_fit_aspect(35,54));assert(px.regs[PX_STRIDE]==2880);
 v.set_scale_mode(VID_SCALE_INTEGER);assert(v.out_w()==1440 && v.out_h()==800);
 v.set_scale_mode(VID_SCALE_FIT);assert(v.out_w()==1260 && v.out_h()==1080);
 assert(v.set_fit_aspect(1,1));assert(v.out_w()==1920 && v.out_h()==1066);
 assert(v.set_fit_aspect(35,54));assert(v.out_w()==1260 && v.out_h()==1080);
 v.set_scale_mode(VID_SCALE_FILL);assert(v.out_w()==1920 && v.out_h()==1080);
 std::puts("PASS runtime framebuffer geometry: Integer/Fit/Fill at 1080p for B-Low, B-High, P500 PAL/NTSC, text/GFX shared geometry; MDA Fit at 1080p/720p, runtime PAR switching, stride, bounds and settings preserved");
}
// The framebuffer-only test has no C64 VIC path.
bool video_gateware_vic_scale(){return false;}
