// Verilated -*- C++ -*-
// DESCRIPTION: Verilator output: Design internal header
// See Vtop.h for the primary calling header

#ifndef VERILATED_VTOP___024ROOT_H_
#define VERILATED_VTOP___024ROOT_H_  // guard

#include "verilated.h"


class Vtop__Syms;

class alignas(VL_CACHE_LINE_BYTES) Vtop___024root final : public VerilatedModule {
  public:

    // DESIGN SPECIFIC STATE
    // Anonymous structures to workaround compiler member-count bugs
    struct {
        VL_IN8(clk,0,0);
        VL_IN8(il,0,0);
        VL_OUT8(ce_pix,0,0);
        VL_OUT8(hs,0,0);
        VL_OUT8(vs,0,0);
        VL_OUT8(de,0,0);
        VL_OUT8(f1,0,0);
        VL_OUT8(r,7,0);
        VL_OUT8(g,7,0);
        VL_OUT8(b,7,0);
        VL_OUT8(lcd_ra,6,0);
        VL_IN8(lcd_rd,7,0);
        CData/*0:0*/ top__DOT__v__DOT__hs_c;
        CData/*0:0*/ top__DOT__v__DOT__vs_c;
        CData/*0:0*/ top__DOT__v__DOT__de_c;
        CData/*0:0*/ top__DOT__v__DOT__frame_end;
        CData/*4:0*/ top__DOT__v__DOT__lamp;
        CData/*3:0*/ top__DOT__v__DOT__d1;
        CData/*3:0*/ top__DOT__v__DOT__d0;
        CData/*4:0*/ top__DOT__v__DOT__cc_;
        CData/*2:0*/ top__DOT__v__DOT__cd;
        CData/*1:0*/ top__DOT__v__DOT__cs;
        CData/*3:0*/ top__DOT__v__DOT__rd;
        CData/*0:0*/ top__DOT__v__DOT__row;
        CData/*1:0*/ top__DOT__v__DOT__rs;
        CData/*0:0*/ top__DOT__v__DOT__vin;
        CData/*0:0*/ top__DOT__v__DOT__pup;
        CData/*7:0*/ top__DOT__v__DOT__lch;
        CData/*4:0*/ top__DOT__v__DOT__fq;
        CData/*0:0*/ top__DOT__v__DOT__in_lcd;
        CData/*0:0*/ top__DOT__v__DOT__bezel;
        CData/*0:0*/ top__DOT__v__DOT__dot;
        CData/*0:0*/ top__DOT__v__DOT__on;
        CData/*0:0*/ top__DOT__v__DOT__tag;
        CData/*0:0*/ top__DOT__v__DOT__bar_l;
        CData/*0:0*/ top__DOT__v__DOT__bar_r;
        CData/*0:0*/ top__DOT__v__DOT__bar_bg;
        CData/*0:0*/ top__DOT__v__DOT__lampa;
        CData/*7:0*/ top__DOT__v__DOT__yl1;
        CData/*7:0*/ top__DOT__v__DOT__yr1;
        CData/*0:0*/ top__DOT__v__DOT__tr_l;
        CData/*0:0*/ top__DOT__v__DOT__tr_r;
        CData/*6:0*/ top__DOT__v__DOT__sc;
        CData/*2:0*/ top__DOT__v__DOT__sp;
        CData/*0:0*/ top__DOT__v__DOT__sbar;
        CData/*0:0*/ top__DOT__v__DOT__spk;
        CData/*0:0*/ top__DOT__v__DOT__frame;
        CData/*0:0*/ top__DOT__v__DOT__grid;
        CData/*7:0*/ top__DOT__v__DOT__unnamedblk2__DOT__q;
        CData/*2:0*/ top__DOT__v__DOT__timing__DOT__div;
        CData/*0:0*/ top__DOT__v__DOT__timing__DOT__odd;
        CData/*0:0*/ top__DOT__v__DOT__timing__DOT__il_q;
        CData/*7:0*/ top__DOT__v__DOT__param_display__DOT__tq;
        CData/*6:0*/ top__DOT__v__DOT__param_display__DOT__c;
        CData/*6:0*/ top__DOT__v__DOT__param_display__DOT__v;
        CData/*7:0*/ top__DOT__v__DOT__param_display__DOT__age;
        CData/*5:0*/ top__DOT__v__DOT__param_display__DOT__n;
        CData/*2:0*/ top__DOT__v__DOT__param_display__DOT__ph;
        CData/*0:0*/ top__DOT__v__DOT__param_display__DOT__busy;
        CData/*0:0*/ top__DOT__v__DOT__param_display__DOT__pend;
        CData/*7:0*/ top__DOT__v__DOT__param_display__DOT__nq;
        CData/*0:0*/ top__DOT__v__DOT__param_display__DOT__use_s;
        CData/*5:0*/ top__DOT__v__DOT__param_display__DOT__sidx;
        CData/*0:0*/ top__DOT__v__DOT__param_display__DOT__h;
    };
    struct {
        CData/*3:0*/ top__DOT__v__DOT__param_display__DOT__t;
        CData/*3:0*/ top__DOT__v__DOT__param_display__DOT__u;
        CData/*3:0*/ top__DOT__v__DOT__param_display__DOT__p;
        CData/*7:0*/ top__DOT__v__DOT__param_display__DOT__sg;
        CData/*7:0*/ top__DOT__v__DOT__param_display__DOT__vch;
        CData/*0:0*/ top__DOT__v__DOT__waveform__DOT__show;
        CData/*0:0*/ top__DOT__v__DOT__waveform__DOT__full;
        CData/*0:0*/ top__DOT__v__DOT__spectrum__DOT__we;
        CData/*0:0*/ top__DOT__v__DOT__spectrum__DOT____Vcellinp__work__we_b;
        CData/*1:0*/ top__DOT__v__DOT__spectrum__DOT__st;
        CData/*2:0*/ top__DOT__v__DOT__spectrum__DOT__ph;
        CData/*3:0*/ top__DOT__v__DOT__spectrum__DOT__stage;
        CData/*6:0*/ top__DOT__v__DOT__spectrum__DOT__c;
        CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT__lg;
        CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT__best;
        CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT__pfall;
        CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT__nbar;
        CData/*0:0*/ top__DOT__v__DOT__spectrum__DOT____Vlvbound_ha87ba326__0;
        CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT____Vlvbound_h5e27c528__0;
        CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT____Vlvbound_h2f920703__0;
        CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT____Vlvbound_h021f9475__0;
        CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT____Vlvbound_hcb9a55f2__0;
        CData/*0:0*/ __Vfunc_top__DOT__v__DOT__trace__0__Vfuncout;
        CData/*7:0*/ __Vfunc_top__DOT__v__DOT__trace__0__ya;
        CData/*7:0*/ __Vfunc_top__DOT__v__DOT__trace__0__yb;
        CData/*0:0*/ __Vfunc_top__DOT__v__DOT__trace__0__first;
        CData/*0:0*/ __Vfunc_top__DOT__v__DOT__trace__1__Vfuncout;
        CData/*7:0*/ __Vfunc_top__DOT__v__DOT__trace__1__ya;
        CData/*7:0*/ __Vfunc_top__DOT__v__DOT__trace__1__yb;
        CData/*0:0*/ __Vfunc_top__DOT__v__DOT__trace__1__first;
        CData/*0:0*/ __VstlFirstIteration;
        CData/*0:0*/ __Vtrigprevexpr___TOP__clk__0;
        CData/*0:0*/ __VactContinue;
        SData/*9:0*/ top__DOT__v__DOT__h;
        SData/*9:0*/ top__DOT__v__DOT__v;
        SData/*15:0*/ top__DOT__v__DOT__pl;
        SData/*15:0*/ top__DOT__v__DOT__pr;
        SData/*9:0*/ top__DOT__v__DOT__unnamedblk2__DOT__dy;
        SData/*9:0*/ top__DOT__v__DOT__timing__DOT__ln;
        SData/*9:0*/ top__DOT__v__DOT__timing__DOT__last;
        SData/*11:0*/ top__DOT__v__DOT__param_display__DOT__ta;
        SData/*15:0*/ top__DOT__v__DOT__waveform__DOT__q;
        SData/*9:0*/ top__DOT__v__DOT__spectrum__DOT__tw_a;
        SData/*10:0*/ top__DOT__v__DOT__spectrum__DOT__sb_wp;
        SData/*10:0*/ top__DOT__v__DOT__spectrum__DOT__sb_ra;
        SData/*15:0*/ top__DOT__v__DOT__spectrum__DOT__sb_q;
        SData/*10:0*/ top__DOT__v__DOT__spectrum__DOT__aa;
        SData/*10:0*/ top__DOT__v__DOT__spectrum__DOT__ab;
        SData/*11:0*/ top__DOT__v__DOT__spectrum__DOT__n;
        SData/*10:0*/ top__DOT__v__DOT__spectrum__DOT__base;
        SData/*10:0*/ top__DOT__v__DOT__spectrum__DOT__lowm;
        SData/*10:0*/ top__DOT__v__DOT__spectrum__DOT__k;
        SData/*10:0*/ top__DOT__v__DOT__spectrum__DOT__top;
        SData/*9:0*/ top__DOT__v__DOT__spectrum__DOT__bin;
        SData/*9:0*/ top__DOT__v__DOT__spectrum__DOT__bend;
        SData/*10:0*/ __Vfunc_top__DOT__v__DOT__trace__0__c;
        SData/*10:0*/ __Vfunc_top__DOT__v__DOT__trace__1__c;
        IData/*26:0*/ top__DOT__v__DOT__spectrum__DOT__are;
        IData/*26:0*/ top__DOT__v__DOT__spectrum__DOT__aim;
        IData/*26:0*/ top__DOT__v__DOT__spectrum__DOT__bre;
        IData/*26:0*/ top__DOT__v__DOT__spectrum__DOT__bim;
        IData/*26:0*/ top__DOT__v__DOT__spectrum__DOT__tre;
        IData/*26:0*/ top__DOT__v__DOT__spectrum__DOT__tim;
        IData/*18:0*/ top__DOT__v__DOT__spectrum__DOT__win;
    };
    struct {
        IData/*26:0*/ top__DOT__v__DOT__spectrum__DOT__ma;
        IData/*26:0*/ top__DOT__v__DOT__spectrum__DOT__mi;
        IData/*27:0*/ top__DOT__v__DOT__spectrum__DOT__mag;
        IData/*31:0*/ __VactIterCount;
        QData/*35:0*/ top__DOT__v__DOT__spectrum__DOT__tw_q;
        QData/*53:0*/ top__DOT__v__DOT__spectrum__DOT__da;
        QData/*53:0*/ top__DOT__v__DOT__spectrum__DOT__db;
        QData/*53:0*/ top__DOT__v__DOT__spectrum__DOT__qa;
        QData/*53:0*/ top__DOT__v__DOT__spectrum__DOT__qb;
        QData/*44:0*/ top__DOT__v__DOT__spectrum__DOT__p0;
        QData/*44:0*/ top__DOT__v__DOT__spectrum__DOT__p1;
        QData/*44:0*/ top__DOT__v__DOT__spectrum__DOT__p2;
        QData/*44:0*/ top__DOT__v__DOT__spectrum__DOT__p3;
        QData/*34:0*/ top__DOT__v__DOT__spectrum__DOT__wp_;
        VlUnpacked<CData/*4:0*/, 1024> top__DOT__v__DOT__font;
        VlUnpacked<CData/*7:0*/, 3072> top__DOT__v__DOT__param_display__DOT__txt;
        VlUnpacked<CData/*7:0*/, 32> top__DOT__v__DOT__param_display__DOT__line;
        VlUnpacked<SData/*15:0*/, 2048> top__DOT__v__DOT__waveform__DOT__mem;
        VlUnpacked<QData/*35:0*/, 1024> top__DOT__v__DOT__spectrum__DOT__tw;
        VlUnpacked<SData/*15:0*/, 2048> top__DOT__v__DOT__spectrum__DOT__sb;
        VlUnpacked<CData/*7:0*/, 96> top__DOT__v__DOT__spectrum__DOT__bars;
        VlUnpacked<CData/*7:0*/, 96> top__DOT__v__DOT__spectrum__DOT__peaks;
        VlUnpacked<QData/*53:0*/, 2048> top__DOT__v__DOT__spectrum__DOT__work__DOT__mem;
    };
    VlTriggerVec<1> __VstlTriggered;
    VlTriggerVec<1> __VactTriggered;
    VlTriggerVec<1> __VnbaTriggered;

    // INTERNAL VARIABLES
    Vtop__Syms* const vlSymsp;

    // CONSTRUCTORS
    Vtop___024root(Vtop__Syms* symsp, const char* v__name);
    ~Vtop___024root();
    VL_UNCOPYABLE(Vtop___024root);

    // INTERNAL METHODS
    void __Vconfigure(bool first);
};


#endif  // guard
