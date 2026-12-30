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
    CData/*4:0*/ top__DOT__v__DOT__lamp;
    CData/*0:0*/ top__DOT__v__DOT__in_lcd;
    CData/*5:0*/ top__DOT__v__DOT__col;
    CData/*3:0*/ top__DOT__v__DOT__cx;
    CData/*0:0*/ top__DOT__v__DOT__line;
    CData/*4:0*/ top__DOT__v__DOT__ry;
    CData/*2:0*/ top__DOT__v__DOT__dotrow;
    CData/*2:0*/ top__DOT__v__DOT__dr1;
    CData/*3:0*/ top__DOT__v__DOT__cx1;
    CData/*3:0*/ top__DOT__v__DOT__cx2;
    CData/*0:0*/ top__DOT__v__DOT__in1;
    CData/*0:0*/ top__DOT__v__DOT__in2;
    CData/*0:0*/ top__DOT__v__DOT__vis1;
    CData/*0:0*/ top__DOT__v__DOT__vis2;
    CData/*4:0*/ top__DOT__v__DOT__fq;
    CData/*0:0*/ top__DOT__v__DOT__dot;
    CData/*4:0*/ top__DOT__v__DOT__ledn;
    CData/*3:0*/ top__DOT__v__DOT__lx15;
    CData/*0:0*/ top__DOT__v__DOT__in_led;
    CData/*0:0*/ top__DOT__v__DOT__in_midi;
    CData/*4:0*/ top__DOT__v__DOT__unnamedblk1__DOT__y;
    CData/*2:0*/ top__DOT__v__DOT__timing__DOT__div;
    CData/*0:0*/ top__DOT__v__DOT__timing__DOT__odd;
    CData/*0:0*/ top__DOT__v__DOT__timing__DOT__il_q;
    CData/*0:0*/ __VstlFirstIteration;
    CData/*0:0*/ __Vtrigprevexpr___TOP__clk__0;
    CData/*0:0*/ __VactContinue;
    SData/*9:0*/ top__DOT__v__DOT__h;
    SData/*9:0*/ top__DOT__v__DOT__v;
    SData/*9:0*/ top__DOT__v__DOT__unnamedblk1__DOT__dy;
    SData/*9:0*/ top__DOT__v__DOT__unnamedblk1__DOT__m;
    SData/*9:0*/ top__DOT__v__DOT__timing__DOT__ln;
    SData/*9:0*/ top__DOT__v__DOT__timing__DOT__last;
    IData/*31:0*/ __VactIterCount;
    VlUnpacked<CData/*4:0*/, 1024> top__DOT__v__DOT__font;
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
