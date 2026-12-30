// Verilated -*- C++ -*-
// DESCRIPTION: Verilator output: Design implementation internals
// See Vtop.h for the primary calling header

#include "Vtop__pch.h"
#include "Vtop___024root.h"

VL_ATTR_COLD void Vtop___024root___eval_initial__TOP__1(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval_initial__TOP__1\n"); );
    // Init
    IData/*31:0*/ __Vilp;
    // Body
    __Vilp = 0xb99U;
    while ((__Vilp <= 0xbffU)) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__txt[__Vilp] = 0x20U;
        __Vilp = ((IData)(1U) + __Vilp);
    }
}

VL_ATTR_COLD void Vtop___024root___eval_final(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval_final\n"); );
}

#ifdef VL_DEBUG
VL_ATTR_COLD void Vtop___024root___dump_triggers__stl(Vtop___024root* vlSelf);
#endif  // VL_DEBUG
VL_ATTR_COLD bool Vtop___024root___eval_phase__stl(Vtop___024root* vlSelf);

VL_ATTR_COLD void Vtop___024root___eval_settle(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval_settle\n"); );
    // Init
    IData/*31:0*/ __VstlIterCount;
    CData/*0:0*/ __VstlContinue;
    // Body
    __VstlIterCount = 0U;
    vlSelf->__VstlFirstIteration = 1U;
    __VstlContinue = 1U;
    while (__VstlContinue) {
        if (VL_UNLIKELY((0x64U < __VstlIterCount))) {
#ifdef VL_DEBUG
            Vtop___024root___dump_triggers__stl(vlSelf);
#endif
            VL_FATAL_MT("/home/skynet/m563xx/sim/video/top_virus.sv", 1, "", "Settle region did not converge.");
        }
        __VstlIterCount = ((IData)(1U) + __VstlIterCount);
        __VstlContinue = 0U;
        if (Vtop___024root___eval_phase__stl(vlSelf)) {
            __VstlContinue = 1U;
        }
        vlSelf->__VstlFirstIteration = 0U;
    }
}

#ifdef VL_DEBUG
VL_ATTR_COLD void Vtop___024root___dump_triggers__stl(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___dump_triggers__stl\n"); );
    // Body
    if ((1U & (~ (IData)(vlSelf->__VstlTriggered.any())))) {
        VL_DBG_MSGF("         No triggers active\n");
    }
    if ((1ULL & vlSelf->__VstlTriggered.word(0U))) {
        VL_DBG_MSGF("         'stl' region trigger index 0 is active: Internal 'stl' trigger - first iteration\n");
    }
}
#endif  // VL_DEBUG

VL_ATTR_COLD void Vtop___024root___stl_sequent__TOP__0(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___stl_sequent__TOP__0\n"); );
    // Init
    CData/*7:0*/ top__DOT__v__DOT__pch;
    top__DOT__v__DOT__pch = 0;
    IData/*31:0*/ top__DOT__v__DOT__num;
    top__DOT__v__DOT__num = 0;
    CData/*0:0*/ top__DOT__v__DOT__in_d;
    top__DOT__v__DOT__in_d = 0;
    CData/*0:0*/ top__DOT__v__DOT__in_x;
    top__DOT__v__DOT__in_x = 0;
    CData/*0:0*/ top__DOT__v__DOT__in_w;
    top__DOT__v__DOT__in_w = 0;
    CData/*7:0*/ top__DOT__v__DOT__peak;
    top__DOT__v__DOT__peak = 0;
    CData/*0:0*/ top__DOT__v__DOT__in_s;
    top__DOT__v__DOT__in_s = 0;
    CData/*0:0*/ top__DOT__v__DOT____VdfgTmp_h38ec625c__0;
    top__DOT__v__DOT____VdfgTmp_h38ec625c__0 = 0;
    CData/*0:0*/ top__DOT__v__DOT____VdfgTmp_he39faf6b__0;
    top__DOT__v__DOT____VdfgTmp_he39faf6b__0 = 0;
    CData/*0:0*/ top__DOT__v__DOT____VdfgTmp_h08a770c4__0;
    top__DOT__v__DOT____VdfgTmp_h08a770c4__0 = 0;
    IData/*19:0*/ top__DOT__v__DOT__timing__DOT__pos;
    top__DOT__v__DOT__timing__DOT__pos = 0;
    CData/*3:0*/ top__DOT__v__DOT__param_display__DOT__typ;
    top__DOT__v__DOT__param_display__DOT__typ = 0;
    CData/*3:0*/ top__DOT__v__DOT__param_display__DOT__cnt;
    top__DOT__v__DOT__param_display__DOT__cnt = 0;
    CData/*5:0*/ top__DOT__v__DOT__param_display__DOT__first;
    top__DOT__v__DOT__param_display__DOT__first = 0;
    CData/*0:0*/ top__DOT__v__DOT__param_display__DOT__neg;
    top__DOT__v__DOT__param_display__DOT__neg = 0;
    CData/*0:0*/ top__DOT__v__DOT__param_display__DOT__sgn;
    top__DOT__v__DOT__param_display__DOT__sgn = 0;
    CData/*7:0*/ top__DOT__v__DOT__param_display__DOT__num;
    top__DOT__v__DOT__param_display__DOT__num = 0;
    CData/*6:0*/ top__DOT__v__DOT__param_display__DOT__r;
    top__DOT__v__DOT__param_display__DOT__r = 0;
    CData/*0:0*/ top__DOT__v__DOT__param_display__DOT____VdfgExtracted_hc5e5ca37__0;
    top__DOT__v__DOT__param_display__DOT____VdfgExtracted_hc5e5ca37__0 = 0;
    CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT__val;
    top__DOT__v__DOT__spectrum__DOT__val = 0;
    CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT__fall;
    top__DOT__v__DOT__spectrum__DOT__fall = 0;
    CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hee1e5603__0;
    top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hee1e5603__0 = 0;
    CData/*7:0*/ top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hca47d77a__0;
    top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hca47d77a__0 = 0;
    SData/*13:0*/ __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__Vfuncout;
    __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__Vfuncout = 0;
    CData/*6:0*/ __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c;
    __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c = 0;
    SData/*13:0*/ __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__Vfuncout;
    __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__Vfuncout = 0;
    CData/*6:0*/ __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c;
    __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c = 0;
    SData/*13:0*/ __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__Vfuncout;
    __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__Vfuncout = 0;
    CData/*6:0*/ __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c;
    __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c = 0;
    VlWide<3>/*95:0*/ __Vtemp_2;
    VlWide<3>/*95:0*/ __Vtemp_3;
    // Body
    vlSelf->top__DOT__v__DOT__param_display__DOT__p 
        = (0xfU & ((IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__n) 
                   - (IData)(5U)));
    vlSelf->top__DOT__v__DOT__spectrum__DOT__k = (0x7ffU 
                                                  & (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__n));
    vlSelf->top__DOT__v__DOT__spectrum__DOT__lowm = 
        (0x7ffU & (((IData)(1U) << (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__stage)) 
                   - (IData)(1U)));
    vlSelf->f1 = ((~ (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__odd)) 
                  & (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__il_q));
    vlSelf->top__DOT__v__DOT__spectrum__DOT__top = 
        (0x7ffU & (VL_SHIFTL_III(11,11,32, ((~ (((IData)(1U) 
                                                 << (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__stage)) 
                                                - (IData)(1U))) 
                                            & (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__n)), 1U) 
                   | ((IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__n) 
                      & (((IData)(1U) << (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__stage)) 
                         - (IData)(1U)))));
    top__DOT__v__DOT__spectrum__DOT__val = ((0x30U 
                                             < (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__best))
                                             ? (0xffU 
                                                & ((IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__best) 
                                                   - (IData)(0x30U)))
                                             : 0U);
    if ((0x5fU >= (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__c))) {
        top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hca47d77a__0 
            = vlSelf->top__DOT__v__DOT__spectrum__DOT__peaks
            [vlSelf->top__DOT__v__DOT__spectrum__DOT__c];
        top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hee1e5603__0 
            = vlSelf->top__DOT__v__DOT__spectrum__DOT__bars
            [vlSelf->top__DOT__v__DOT__spectrum__DOT__c];
    } else {
        top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hca47d77a__0 = 0U;
        top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hee1e5603__0 = 0U;
    }
    vlSelf->top__DOT__v__DOT__spectrum__DOT____Vcellinp__work__we_b 
        = ((~ (((2U == (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__st)) 
                & ((0U == (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__stage)) 
                   & ((0U == (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__n)) 
                      & (0U == (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__ph))))) 
               | (1U == (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__st)))) 
           & (IData)(vlSelf->top__DOT__v__DOT__spectrum__DOT__we));
    top__DOT__v__DOT__peak = ((0x5fU >= (IData)(vlSelf->top__DOT__v__DOT__sc))
                               ? vlSelf->top__DOT__v__DOT__spectrum__DOT__peaks
                              [vlSelf->top__DOT__v__DOT__sc]
                               : 0U);
    top__DOT__v__DOT__timing__DOT__pos = (((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln) 
                                           << 0xaU) 
                                          | (IData)(vlSelf->top__DOT__v__DOT__h));
    if (vlSelf->top__DOT__v__DOT__timing__DOT__il_q) {
        vlSelf->top__DOT__v__DOT__hs_c = ((0x292U <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & (0x2caU 
                                             > (IData)(vlSelf->top__DOT__v__DOT__h)));
        vlSelf->top__DOT__v__DOT__de_c = ((0x280U > (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & (0xf0U 
                                             > (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln)));
        vlSelf->top__DOT__v__DOT__timing__DOT__last 
            = ((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__odd)
                ? 0x105U : 0x106U);
    } else {
        vlSelf->top__DOT__v__DOT__hs_c = ((0x290U <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & (0x2f0U 
                                             > (IData)(vlSelf->top__DOT__v__DOT__h)));
        vlSelf->top__DOT__v__DOT__de_c = ((0x280U > (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & (0x1e0U 
                                             > (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln)));
        vlSelf->top__DOT__v__DOT__timing__DOT__last = 0x20bU;
    }
    top__DOT__v__DOT__param_display__DOT__first = (0x3fU 
                                                   & (([&]() {
                    __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c 
                        = vlSelf->top__DOT__v__DOT__param_display__DOT__c;
                    __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__Vfuncout 
                        = ((0x40U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                            ? ((0x20U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                ? ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                    ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                        ? 0U : ((4U 
                                                 & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                 ? 
                                                ((2U 
                                                  & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                  ? 
                                                 ((1U 
                                                   & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                   ? 0x400U
                                                   : 0x15e6U)
                                                  : 0U)
                                                 : 0U))
                                    : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0U
                                                    : 0x15e6U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x400U
                                                    : 0U))
                                            : 0U) : 
                                       ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                         ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                             ? 0U : 
                                            ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                              ? 0x16b4U
                                              : 0x400U))
                                         : ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                             ? 0U : 
                                            ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                              ? 0x1c00U
                                              : 0U)))))
                                : ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                    ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0U
                                                    : 0x1665U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x400U
                                                    : 0U))
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0U
                                                    : 0x400U)
                                                : 0x400U))
                                        : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? 0x400U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x2000U
                                                    : 0U))
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x400U
                                                    : 0x1642U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x14b2U
                                                    : 0x15e6U))))
                                    : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0U
                                                    : 0x400U)
                                                : 0x400U)
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? 0x400U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x2000U
                                                    : 0U)))
                                        : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x400U
                                                    : 0x1642U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x14b2U
                                                    : 0x15e6U))
                                            : 0U))))
                            : ((0x20U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                ? ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                    ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0U
                                                    : 0x1000U)
                                                : 0U)
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? 0U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x1000U
                                                    : 0U)))
                                        : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? 0U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x15a4U
                                                    : 0x1564U))
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x1564U
                                                    : 0U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x14f7U
                                                    : 0x400U))))
                                    : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? 0x400U
                                                : 0U)
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? 0U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x400U
                                                    : 0U)))
                                        : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x400U
                                                    : 0U)
                                                : 0U)
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x14d2U
                                                    : 0U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x400U
                                                    : 0x16faU)))))
                                : ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                    ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? 0x400U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x400U
                                                    : 0x14b2U))
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? 0U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x400U
                                                    : 0x1800U)))
                                        : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0U
                                                    : 0x800U)
                                                : 0x400U)
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x1800U
                                                    : 0U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                    ? 0x800U
                                                    : 0U))))
                                    : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                            ? 0U : 
                                           ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                             ? ((1U 
                                                 & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__c))
                                                 ? 0U
                                                 : 0xc00U)
                                             : 0U))
                                        : 0U))));
                }(), (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__3__Vfuncout)) 
                                                      >> 4U));
    top__DOT__v__DOT__pch = vlSelf->top__DOT__v__DOT__param_display__DOT__line
        [((IData)(vlSelf->top__DOT__v__DOT__row) ? 
          (0xfU & (IData)(vlSelf->top__DOT__v__DOT__cc_))
           : (0x10U | (0xfU & ((IData)(vlSelf->top__DOT__v__DOT__cc_) 
                               - (IData)(2U)))))];
    top__DOT__v__DOT__param_display__DOT__cnt = (0xfU 
                                                 & ([&]() {
                __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c 
                    = vlSelf->top__DOT__v__DOT__param_display__DOT__c;
                __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__Vfuncout 
                    = ((0x40U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                        ? ((0x20U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                            ? ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                    ? 0U : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                             ? ((2U 
                                                 & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                 ? 
                                                ((1U 
                                                  & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                  ? 0x400U
                                                  : 0x15e6U)
                                                 : 0U)
                                             : 0U))
                                : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                    ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                        ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                            ? ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0U
                                                : 0x15e6U)
                                            : ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0x400U
                                                : 0U))
                                        : 0U) : ((4U 
                                                  & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                  ? 
                                                 ((2U 
                                                   & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                   ? 0U
                                                   : 
                                                  ((1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                    ? 0x16b4U
                                                    : 0x400U))
                                                  : 
                                                 ((2U 
                                                   & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                   ? 0U
                                                   : 
                                                  ((1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                    ? 0x1c00U
                                                    : 0U)))))
                            : ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                    ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                        ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                            ? ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0U
                                                : 0x1665U)
                                            : ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0x400U
                                                : 0U))
                                        : ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                            ? ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0U
                                                : 0x400U)
                                            : 0x400U))
                                    : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                        ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                            ? 0x400U
                                            : ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0x2000U
                                                : 0U))
                                        : ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                            ? ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0x400U
                                                : 0x1642U)
                                            : ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0x14b2U
                                                : 0x15e6U))))
                                : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                    ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                        ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                            ? ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0U
                                                : 0x400U)
                                            : 0x400U)
                                        : ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                            ? 0x400U
                                            : ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0x2000U
                                                : 0U)))
                                    : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                        ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                            ? ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0x400U
                                                : 0x1642U)
                                            : ((1U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                ? 0x14b2U
                                                : 0x15e6U))
                                        : 0U)))) : 
                       ((0x20U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                         ? ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                             ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                 ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                     ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                         ? ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                             ? 0U : 0x1000U)
                                         : 0U) : ((2U 
                                                   & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                   ? 0U
                                                   : 
                                                  ((1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                    ? 0x1000U
                                                    : 0U)))
                                 : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                     ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                         ? 0U : ((1U 
                                                  & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                  ? 0x15a4U
                                                  : 0x1564U))
                                     : ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                         ? ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                             ? 0x1564U
                                             : 0U) : 
                                        ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                          ? 0x14f7U
                                          : 0x400U))))
                             : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                 ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                     ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                         ? 0x400U : 0U)
                                     : ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                         ? 0U : ((1U 
                                                  & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                  ? 0x400U
                                                  : 0U)))
                                 : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                     ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                         ? ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                             ? 0x400U
                                             : 0U) : 0U)
                                     : ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                         ? ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                             ? 0x14d2U
                                             : 0U) : 
                                        ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                          ? 0x400U : 0x16faU)))))
                         : ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                             ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                 ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                     ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                         ? 0x400U : 
                                        ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                          ? 0x400U : 0x14b2U))
                                     : ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                         ? 0U : ((1U 
                                                  & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                  ? 0x400U
                                                  : 0x1800U)))
                                 : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                     ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                         ? ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                             ? 0U : 0x800U)
                                         : 0x400U) : 
                                    ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                      ? ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                          ? 0x1800U
                                          : 0U) : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                    ? 0x800U
                                                    : 0U))))
                             : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                 ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                     ? 0U : ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                              ? ((1U 
                                                  & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__c))
                                                  ? 0U
                                                  : 0xc00U)
                                              : 0U))
                                 : 0U))));
            }(), (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__4__Vfuncout)));
    top__DOT__v__DOT__in_x = ((0x20U <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                              & (0x260U > (IData)(vlSelf->top__DOT__v__DOT__h)));
    top__DOT__v__DOT__param_display__DOT__typ = (0xfU 
                                                 & (([&]() {
                    __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c 
                        = vlSelf->top__DOT__v__DOT__param_display__DOT__c;
                    __Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__Vfuncout 
                        = ((0x40U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                            ? ((0x20U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                ? ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                    ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                        ? 0U : ((4U 
                                                 & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                 ? 
                                                ((2U 
                                                  & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                  ? 
                                                 ((1U 
                                                   & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                   ? 0x400U
                                                   : 0x15e6U)
                                                  : 0U)
                                                 : 0U))
                                    : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0U
                                                    : 0x15e6U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x400U
                                                    : 0U))
                                            : 0U) : 
                                       ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                         ? ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                             ? 0U : 
                                            ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                              ? 0x16b4U
                                              : 0x400U))
                                         : ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                             ? 0U : 
                                            ((1U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                              ? 0x1c00U
                                              : 0U)))))
                                : ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                    ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0U
                                                    : 0x1665U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x400U
                                                    : 0U))
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0U
                                                    : 0x400U)
                                                : 0x400U))
                                        : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? 0x400U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x2000U
                                                    : 0U))
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x400U
                                                    : 0x1642U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x14b2U
                                                    : 0x15e6U))))
                                    : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0U
                                                    : 0x400U)
                                                : 0x400U)
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? 0x400U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x2000U
                                                    : 0U)))
                                        : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x400U
                                                    : 0x1642U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x14b2U
                                                    : 0x15e6U))
                                            : 0U))))
                            : ((0x20U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                ? ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                    ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0U
                                                    : 0x1000U)
                                                : 0U)
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? 0U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x1000U
                                                    : 0U)))
                                        : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? 0U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x15a4U
                                                    : 0x1564U))
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x1564U
                                                    : 0U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x14f7U
                                                    : 0x400U))))
                                    : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? 0x400U
                                                : 0U)
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? 0U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x400U
                                                    : 0U)))
                                        : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x400U
                                                    : 0U)
                                                : 0U)
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x14d2U
                                                    : 0U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x400U
                                                    : 0x16faU)))))
                                : ((0x10U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                    ? ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? 0x400U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x400U
                                                    : 0x14b2U))
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? 0U
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x400U
                                                    : 0x1800U)))
                                        : ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0U
                                                    : 0x800U)
                                                : 0x400U)
                                            : ((2U 
                                                & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                ? (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x1800U
                                                    : 0U)
                                                : (
                                                   (1U 
                                                    & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                    ? 0x800U
                                                    : 0U))))
                                    : ((8U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                        ? ((4U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                            ? 0U : 
                                           ((2U & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                             ? ((1U 
                                                 & (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__c))
                                                 ? 0U
                                                 : 0xc00U)
                                             : 0U))
                                        : 0U))));
                }(), (IData)(__Vfunc_top__DOT__v__DOT__param_display__DOT__ptype__2__Vfuncout)) 
                                                    >> 0xaU));
    if (vlSelf->top__DOT__v__DOT__timing__DOT__il_q) {
        vlSelf->top__DOT__v__DOT__v = ((0x3feU & ((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln) 
                                                  << 1U)) 
                                       | (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__odd));
        vlSelf->top__DOT__v__DOT__vs_c = ((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__odd)
                                           ? ((0x3d292U 
                                               <= top__DOT__v__DOT__timing__DOT__pos) 
                                              & (0x3de92U 
                                                 > top__DOT__v__DOT__timing__DOT__pos))
                                           : ((0x3d514U 
                                               <= top__DOT__v__DOT__timing__DOT__pos) 
                                              & (0x3e114U 
                                                 > top__DOT__v__DOT__timing__DOT__pos)));
    } else {
        vlSelf->top__DOT__v__DOT__v = vlSelf->top__DOT__v__DOT__timing__DOT__ln;
        vlSelf->top__DOT__v__DOT__vs_c = ((0x1eaU <= (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln)) 
                                          & (0x1ecU 
                                             > (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln)));
    }
    vlSelf->top__DOT__v__DOT__spectrum__DOT__pfall 
        = ((0U == (IData)(top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hca47d77a__0))
            ? 0U : (0xffU & ((IData)(top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hca47d77a__0) 
                             - (IData)(1U))));
    vlSelf->top__DOT__v__DOT__frame_end = ((IData)(vlSelf->ce_pix) 
                                           & ((0x2fbU 
                                               == (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                              & ((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln) 
                                                 >= (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__last))));
    top__DOT__v__DOT__spectrum__DOT__fall = ((3U < (IData)(top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hee1e5603__0))
                                              ? (0xffU 
                                                 & ((IData)(top__DOT__v__DOT__spectrum__DOT____VdfgTmp_hee1e5603__0) 
                                                    - (IData)(3U)))
                                              : 0U);
    top__DOT__v__DOT__num = (0x41000000U | ((0U != (IData)(vlSelf->top__DOT__v__DOT__d1))
                                             ? (0x303020U 
                                                | (((IData)(vlSelf->top__DOT__v__DOT__d1) 
                                                    << 0x10U) 
                                                   | ((IData)(vlSelf->top__DOT__v__DOT__d0) 
                                                      << 8U)))
                                             : (0x302020U 
                                                | ((IData)(vlSelf->top__DOT__v__DOT__d0) 
                                                   << 0x10U))));
    vlSelf->top__DOT__v__DOT__lch = 0x20U;
    if ((0x10U & (IData)(vlSelf->top__DOT__v__DOT__cc_))) {
        if (((~ (IData)(vlSelf->top__DOT__v__DOT__row)) 
             & (2U == (0xeU & (IData)(vlSelf->top__DOT__v__DOT__cc_))))) {
            vlSelf->top__DOT__v__DOT__lch = 0x20U;
        }
    } else if (vlSelf->top__DOT__v__DOT__row) {
        vlSelf->top__DOT__v__DOT__lch = ((0U != (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__age))
                                          ? (IData)(top__DOT__v__DOT__pch)
                                          : 0x20U);
    } else if ((0U == (0xfU & (IData)(vlSelf->top__DOT__v__DOT__cc_)))) {
        vlSelf->top__DOT__v__DOT__lch = 0U;
    } else if ((((0U != (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__age)) 
                 & (IData)(vlSelf->top__DOT__v__DOT__pup)) 
                & (2U <= (0xfU & (IData)(vlSelf->top__DOT__v__DOT__cc_))))) {
        vlSelf->top__DOT__v__DOT__lch = top__DOT__v__DOT__pch;
    } else if ((6U <= (0xfU & (IData)(vlSelf->top__DOT__v__DOT__cc_)))) {
        __Vtemp_2[0U] = 0x6f756e64U;
        __Vtemp_2[1U] = 0x69742053U;
        __Vtemp_2[2U] = 0x496eU;
        VL_SHIFTR_WWI(80,80,7, __Vtemp_3, __Vtemp_2, 
                      (0x78U & (((IData)(0xfU) - (IData)(vlSelf->top__DOT__v__DOT__cc_)) 
                                << 3U)));
        vlSelf->top__DOT__v__DOT__lch = (0xffU & __Vtemp_3[0U]);
    } else if ((2U <= (0xfU & (IData)(vlSelf->top__DOT__v__DOT__cc_)))) {
        vlSelf->top__DOT__v__DOT__lch = (0xffU & (top__DOT__v__DOT__num 
                                                  >> 
                                                  (0x18U 
                                                   & (((IData)(1U) 
                                                       - (IData)(vlSelf->top__DOT__v__DOT__cc_)) 
                                                      << 3U))));
    }
    if ((1U & (((IData)(vlSelf->top__DOT__v__DOT__lch) 
                >> 7U) | ((0x20U > (IData)(vlSelf->top__DOT__v__DOT__lch)) 
                          & (0x10U < (IData)(vlSelf->top__DOT__v__DOT__lch)))))) {
        vlSelf->top__DOT__v__DOT__lch = 0x20U;
    }
    vlSelf->top__DOT__v__DOT__param_display__DOT__sidx = 0U;
    vlSelf->top__DOT__v__DOT__param_display__DOT__use_s = 0U;
    if ((8U & (IData)(top__DOT__v__DOT__param_display__DOT__typ))) {
        if ((1U & (~ ((IData)(top__DOT__v__DOT__param_display__DOT__typ) 
                      >> 2U)))) {
            if ((1U & (~ ((IData)(top__DOT__v__DOT__param_display__DOT__typ) 
                          >> 1U)))) {
                if ((1U & (~ (IData)(top__DOT__v__DOT__param_display__DOT__typ)))) {
                    vlSelf->top__DOT__v__DOT__param_display__DOT__sidx = 9U;
                    vlSelf->top__DOT__v__DOT__param_display__DOT__use_s 
                        = (0U == (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v));
                }
            }
        }
    } else if ((4U & (IData)(top__DOT__v__DOT__param_display__DOT__typ))) {
        if ((2U & (IData)(top__DOT__v__DOT__param_display__DOT__typ))) {
            if ((1U & (IData)(top__DOT__v__DOT__param_display__DOT__typ))) {
                vlSelf->top__DOT__v__DOT__param_display__DOT__sidx 
                    = (0x3fU & ((1U & (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))
                                 ? 0xaU : 9U));
                vlSelf->top__DOT__v__DOT__param_display__DOT__use_s 
                    = (2U > (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v));
            } else {
                vlSelf->top__DOT__v__DOT__param_display__DOT__sidx 
                    = (0x3fU & ((1U & (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))
                                 ? 8U : 7U));
                vlSelf->top__DOT__v__DOT__param_display__DOT__use_s 
                    = (2U > (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v));
            }
        } else if ((1U & (IData)(top__DOT__v__DOT__param_display__DOT__typ))) {
            vlSelf->top__DOT__v__DOT__param_display__DOT__sidx 
                = (0x3fU & ((IData)(top__DOT__v__DOT__param_display__DOT__first) 
                            + (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v)));
            vlSelf->top__DOT__v__DOT__param_display__DOT__use_s 
                = ((IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v) 
                   < (IData)(top__DOT__v__DOT__param_display__DOT__cnt));
        } else {
            vlSelf->top__DOT__v__DOT__param_display__DOT__sidx 
                = (0x3fU & 6U);
            vlSelf->top__DOT__v__DOT__param_display__DOT__use_s 
                = (0x40U == (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v));
        }
    } else if ((2U & (IData)(top__DOT__v__DOT__param_display__DOT__typ))) {
        if ((1U & (IData)(top__DOT__v__DOT__param_display__DOT__typ))) {
            vlSelf->top__DOT__v__DOT__param_display__DOT__sidx 
                = ((0U == (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))
                    ? 3U : ((1U & (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))
                             ? 5U : 4U));
            vlSelf->top__DOT__v__DOT__param_display__DOT__use_s 
                = (((0U == (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v)) 
                    | (0x40U == (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))) 
                   | (0x7fU == (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v)));
        } else {
            vlSelf->top__DOT__v__DOT__param_display__DOT__sidx 
                = ((0U == (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))
                    ? 0U : ((1U & (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))
                             ? 2U : 1U));
            vlSelf->top__DOT__v__DOT__param_display__DOT__use_s 
                = (((0U == (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v)) 
                    | (0x40U == (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))) 
                   | (0x7fU == (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v)));
        }
    }
    top__DOT__v__DOT__param_display__DOT____VdfgExtracted_hc5e5ca37__0 
        = ((1U == (IData)(top__DOT__v__DOT__param_display__DOT__typ)) 
           | ((2U == (IData)(top__DOT__v__DOT__param_display__DOT__typ)) 
              | ((3U == (IData)(top__DOT__v__DOT__param_display__DOT__typ)) 
                 | (4U == (IData)(top__DOT__v__DOT__param_display__DOT__typ)))));
    vlSelf->top__DOT__v__DOT__bezel = ((0x1aU <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                       & ((0x1caU > (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & ((4U <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                             & (0x6eU 
                                                > (IData)(vlSelf->top__DOT__v__DOT__v)))));
    vlSelf->top__DOT__v__DOT__in_lcd = ((0x20U <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                        & ((0x1c4U 
                                            > (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                           & ((0xaU 
                                               <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                              & (0x68U 
                                                 > (IData)(vlSelf->top__DOT__v__DOT__v)))));
    vlSelf->top__DOT__v__DOT__lampa = ((0x1cU <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                       & ((0x2cU > (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                          & ((0x250U 
                                              <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                             & (0x260U 
                                                > (IData)(vlSelf->top__DOT__v__DOT__h)))));
    vlSelf->top__DOT__v__DOT__frame = (((IData)(top__DOT__v__DOT__in_x) 
                                        & ((0x76U == (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                           | ((0x117U 
                                               == (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                              | ((0x11fU 
                                                  == (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                                 | (0x1c0U 
                                                    == (IData)(vlSelf->top__DOT__v__DOT__v)))))) 
                                       | ((((0x76U 
                                             <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                            & (0x117U 
                                               >= (IData)(vlSelf->top__DOT__v__DOT__v))) 
                                           | ((0x11fU 
                                               <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                              & (0x1c0U 
                                                 >= (IData)(vlSelf->top__DOT__v__DOT__v)))) 
                                          & ((0x1fU 
                                              == (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                             | (0x260U 
                                                == (IData)(vlSelf->top__DOT__v__DOT__h)))));
    top__DOT__v__DOT____VdfgTmp_h38ec625c__0 = ((0x46U 
                                                 <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                                & (0x4eU 
                                                   > (IData)(vlSelf->top__DOT__v__DOT__v)));
    top__DOT__v__DOT____VdfgTmp_he39faf6b__0 = ((0x52U 
                                                 <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                                & (0x5aU 
                                                   > (IData)(vlSelf->top__DOT__v__DOT__v)));
    top__DOT__v__DOT__in_d = ((IData)(vlSelf->top__DOT__v__DOT__vin) 
                              & ((0x17U <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                 & ((8U != (IData)(vlSelf->top__DOT__v__DOT__rd)) 
                                    & ((5U != (IData)(vlSelf->top__DOT__v__DOT__cd)) 
                                       & ((3U != (IData)(vlSelf->top__DOT__v__DOT__cs)) 
                                          & ((3U != (IData)(vlSelf->top__DOT__v__DOT__rs)) 
                                             & (0x34U 
                                                <= (IData)(vlSelf->top__DOT__v__DOT__h))))))));
    top__DOT__v__DOT__in_s = ((IData)(top__DOT__v__DOT__in_x) 
                              & ((0x120U <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                 & (0x1c0U > (IData)(vlSelf->top__DOT__v__DOT__v))));
    top__DOT__v__DOT__in_w = ((IData)(top__DOT__v__DOT__in_x) 
                              & ((0x77U <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                 & (0x117U > (IData)(vlSelf->top__DOT__v__DOT__v))));
    vlSelf->top__DOT__v__DOT__spectrum__DOT__nbar = 
        (((IData)(top__DOT__v__DOT__spectrum__DOT__val) 
          > (IData)(top__DOT__v__DOT__spectrum__DOT__fall))
          ? (IData)(top__DOT__v__DOT__spectrum__DOT__val)
          : (IData)(top__DOT__v__DOT__spectrum__DOT__fall));
    top__DOT__v__DOT__param_display__DOT__sgn = 0U;
    top__DOT__v__DOT__param_display__DOT__neg = 0U;
    top__DOT__v__DOT__param_display__DOT__num = vlSelf->top__DOT__v__DOT__param_display__DOT__v;
    if (top__DOT__v__DOT__param_display__DOT____VdfgExtracted_hc5e5ca37__0) {
        top__DOT__v__DOT__param_display__DOT__sgn = 1U;
        top__DOT__v__DOT__param_display__DOT__neg = 
            (1U & (~ ((IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v) 
                      >> 6U)));
        top__DOT__v__DOT__param_display__DOT__num = 
            (0xffU & ((0x40U & (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))
                       ? (0x3fU & (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))
                       : ((IData)(0x40U) - (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))));
    }
    if ((1U & (~ ((IData)(top__DOT__v__DOT__param_display__DOT__typ) 
                  >> 3U)))) {
        if ((4U & (IData)(top__DOT__v__DOT__param_display__DOT__typ))) {
            if ((2U & (IData)(top__DOT__v__DOT__param_display__DOT__typ))) {
                top__DOT__v__DOT__param_display__DOT__num 
                    = (0xffU & ((1U & (IData)(top__DOT__v__DOT__param_display__DOT__typ))
                                 ? ((0xbU < (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))
                                     ? 0xcU : ((IData)(1U) 
                                               + (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v)))
                                 : ((IData)(1U) + (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__v))));
            }
        }
    }
    vlSelf->top__DOT__v__DOT__bar_l = ((IData)(top__DOT__v__DOT____VdfgTmp_h38ec625c__0) 
                                       & ((0x1e0U <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & ((IData)(vlSelf->top__DOT__v__DOT__h) 
                                             < (0x3ffU 
                                                & ((IData)(0x1e0U) 
                                                   + 
                                                   (0x7fU 
                                                    & ((IData)(vlSelf->top__DOT__v__DOT__pl) 
                                                       >> 8U)))))));
    vlSelf->top__DOT__v__DOT__bar_bg = (((IData)(top__DOT__v__DOT____VdfgTmp_h38ec625c__0) 
                                         | (IData)(top__DOT__v__DOT____VdfgTmp_he39faf6b__0)) 
                                        & ((0x1e0U 
                                            <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                           & (0x260U 
                                              > (IData)(vlSelf->top__DOT__v__DOT__h))));
    vlSelf->top__DOT__v__DOT__bar_r = ((IData)(top__DOT__v__DOT____VdfgTmp_he39faf6b__0) 
                                       & ((0x1e0U <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & ((IData)(vlSelf->top__DOT__v__DOT__h) 
                                             < (0x3ffU 
                                                & ((IData)(0x1e0U) 
                                                   + 
                                                   (0x7fU 
                                                    & ((IData)(vlSelf->top__DOT__v__DOT__pr) 
                                                       >> 8U)))))));
    vlSelf->top__DOT__v__DOT__dot = ((IData)(top__DOT__v__DOT__in_d) 
                                     & (0x10U > (IData)(vlSelf->top__DOT__v__DOT__cc_)));
    vlSelf->top__DOT__v__DOT__on = ((IData)(top__DOT__v__DOT__in_d) 
                                    & ((4U >= (7U & 
                                               ((IData)(4U) 
                                                - (IData)(vlSelf->top__DOT__v__DOT__cd)))) 
                                       && (1U & ((IData)(vlSelf->top__DOT__v__DOT__fq) 
                                                 >> 
                                                 (7U 
                                                  & ((IData)(4U) 
                                                     - (IData)(vlSelf->top__DOT__v__DOT__cd)))))));
    top__DOT__v__DOT____VdfgTmp_h08a770c4__0 = ((IData)(top__DOT__v__DOT__in_s) 
                                                & (5U 
                                                   != (IData)(vlSelf->top__DOT__v__DOT__sp)));
    vlSelf->top__DOT__v__DOT__grid = (((IData)(top__DOT__v__DOT__in_w) 
                                       & (0xc6U == (IData)(vlSelf->top__DOT__v__DOT__v))) 
                                      | ((IData)(top__DOT__v__DOT__in_s) 
                                         & (0U == (0x1fU 
                                                   & (- (IData)(vlSelf->top__DOT__v__DOT__v))))));
    vlSelf->top__DOT__v__DOT__tr_l = ((IData)(top__DOT__v__DOT__in_w) 
                                      & ([&]() {
                vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__first 
                    = (0x20U == (IData)(vlSelf->top__DOT__v__DOT__h));
                vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__c 
                    = (0x7ffU & ((IData)(0xc6U) - (IData)(vlSelf->top__DOT__v__DOT__v)));
                vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__yb 
                    = vlSelf->top__DOT__v__DOT__yl1;
                vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__ya 
                    = (0xffU & ((IData)(vlSelf->top__DOT__v__DOT__waveform__DOT__q) 
                                >> 8U));
                vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__Vfuncout 
                    = (((IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__c) 
                        == (0x7ffU & VL_EXTENDS_II(11,8, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__ya)))) 
                       | ((~ (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__first)) 
                          & ((VL_GTS_III(11, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__c), 
                                         (0x7ffU & 
                                          VL_EXTENDS_II(11,8, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__ya)))) 
                              & VL_LTS_III(11, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__c), 
                                           (0x7ffU 
                                            & VL_EXTENDS_II(11,8, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__yb))))) 
                             | (VL_LTS_III(11, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__c), 
                                           (0x7ffU 
                                            & VL_EXTENDS_II(11,8, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__ya)))) 
                                & VL_GTS_III(11, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__c), 
                                             (0x7ffU 
                                              & VL_EXTENDS_II(11,8, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__yb))))))));
            }(), (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__Vfuncout)));
    vlSelf->top__DOT__v__DOT__tr_r = ((IData)(top__DOT__v__DOT__in_w) 
                                      & ([&]() {
                vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__first 
                    = (0x20U == (IData)(vlSelf->top__DOT__v__DOT__h));
                vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__c 
                    = (0x7ffU & ((IData)(0xc6U) - (IData)(vlSelf->top__DOT__v__DOT__v)));
                vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__yb 
                    = vlSelf->top__DOT__v__DOT__yr1;
                vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__ya 
                    = (0xffU & (IData)(vlSelf->top__DOT__v__DOT__waveform__DOT__q));
                vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__Vfuncout 
                    = (((IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__c) 
                        == (0x7ffU & VL_EXTENDS_II(11,8, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__ya)))) 
                       | ((~ (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__first)) 
                          & ((VL_GTS_III(11, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__c), 
                                         (0x7ffU & 
                                          VL_EXTENDS_II(11,8, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__ya)))) 
                              & VL_LTS_III(11, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__c), 
                                           (0x7ffU 
                                            & VL_EXTENDS_II(11,8, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__yb))))) 
                             | (VL_LTS_III(11, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__c), 
                                           (0x7ffU 
                                            & VL_EXTENDS_II(11,8, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__ya)))) 
                                & VL_GTS_III(11, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__c), 
                                             (0x7ffU 
                                              & VL_EXTENDS_II(11,8, (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__yb))))))));
            }(), (IData)(vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__Vfuncout)));
    vlSelf->top__DOT__v__DOT__param_display__DOT__sg 
        = ((IData)(top__DOT__v__DOT__param_display__DOT__sgn)
            ? ((IData)(top__DOT__v__DOT__param_display__DOT__neg)
                ? 0x2dU : 0x2bU) : 0x20U);
    vlSelf->top__DOT__v__DOT__param_display__DOT__h 
        = (0x64U <= (IData)(top__DOT__v__DOT__param_display__DOT__num));
    top__DOT__v__DOT__param_display__DOT__r = (0x7fU 
                                               & ((IData)(top__DOT__v__DOT__param_display__DOT__num) 
                                                  - 
                                                  ((IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__h)
                                                    ? 0x64U
                                                    : 0U)));
    vlSelf->top__DOT__v__DOT__param_display__DOT__t = 0U;
    if ((0xaU <= (IData)(top__DOT__v__DOT__param_display__DOT__r))) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__t = 1U;
    }
    if ((0x14U <= (IData)(top__DOT__v__DOT__param_display__DOT__r))) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__t = 2U;
    }
    if ((0x1eU <= (IData)(top__DOT__v__DOT__param_display__DOT__r))) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__t = 3U;
    }
    if ((0x28U <= (IData)(top__DOT__v__DOT__param_display__DOT__r))) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__t = 4U;
    }
    if ((0x32U <= (IData)(top__DOT__v__DOT__param_display__DOT__r))) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__t = 5U;
    }
    if ((0x3cU <= (IData)(top__DOT__v__DOT__param_display__DOT__r))) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__t = 6U;
    }
    if ((0x46U <= (IData)(top__DOT__v__DOT__param_display__DOT__r))) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__t = 7U;
    }
    if ((0x50U <= (IData)(top__DOT__v__DOT__param_display__DOT__r))) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__t = 8U;
    }
    if ((0x5aU <= (IData)(top__DOT__v__DOT__param_display__DOT__r))) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__t = 9U;
    }
    vlSelf->top__DOT__v__DOT__param_display__DOT__u 
        = (0xfU & ((IData)(top__DOT__v__DOT__param_display__DOT__r) 
                   - (0x7fU & ((IData)(0xaU) * (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__t)))));
    vlSelf->top__DOT__v__DOT__tag = ((IData)(vlSelf->top__DOT__v__DOT__on) 
                                     & ((0x12U <= (IData)(vlSelf->top__DOT__v__DOT__cc_)) 
                                        & (0x14U > (IData)(vlSelf->top__DOT__v__DOT__cc_))));
    vlSelf->top__DOT__v__DOT__spk = ((IData)(top__DOT__v__DOT____VdfgTmp_h08a770c4__0) 
                                     & (((0x3ffU & 
                                          ((IData)(0x1c0U) 
                                           - (IData)(vlSelf->top__DOT__v__DOT__v))) 
                                         == (IData)(top__DOT__v__DOT__peak)) 
                                        & (0U != (IData)(top__DOT__v__DOT__peak))));
    vlSelf->top__DOT__v__DOT__sbar = ((IData)(top__DOT__v__DOT____VdfgTmp_h08a770c4__0) 
                                      & ((0x3ffU & 
                                          ((IData)(0x1c0U) 
                                           - (IData)(vlSelf->top__DOT__v__DOT__v))) 
                                         <= ((0x5fU 
                                              >= (IData)(vlSelf->top__DOT__v__DOT__sc))
                                              ? vlSelf->top__DOT__v__DOT__spectrum__DOT__bars
                                             [vlSelf->top__DOT__v__DOT__sc]
                                              : 0U)));
    vlSelf->top__DOT__v__DOT__param_display__DOT__vch 
        = (((5U <= (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__n)) 
            & (0xeU >= (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__n)))
            ? ((IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__use_s)
                ? (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__tq)
                : ((9U == (0xfU & ((IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__n) 
                                   - (IData)(5U))))
                    ? (0x30U | (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__u))
                    : ((8U == (0xfU & ((IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__n) 
                                       - (IData)(5U))))
                        ? (((IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__h) 
                            | (0U != (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__t)))
                            ? (0x30U | (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__t))
                            : (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__sg))
                        : ((7U == (0xfU & ((IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__n) 
                                           - (IData)(5U))))
                            ? ((IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__h)
                                ? 0x31U : ((0U != (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__t))
                                            ? (IData)(vlSelf->top__DOT__v__DOT__param_display__DOT__sg)
                                            : 0x20U))
                            : 0x20U)))) : 0x20U);
}

VL_ATTR_COLD void Vtop___024root___eval_stl(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval_stl\n"); );
    // Body
    if ((1ULL & vlSelf->__VstlTriggered.word(0U))) {
        Vtop___024root___stl_sequent__TOP__0(vlSelf);
    }
}

VL_ATTR_COLD void Vtop___024root___eval_triggers__stl(Vtop___024root* vlSelf);

VL_ATTR_COLD bool Vtop___024root___eval_phase__stl(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval_phase__stl\n"); );
    // Init
    CData/*0:0*/ __VstlExecute;
    // Body
    Vtop___024root___eval_triggers__stl(vlSelf);
    __VstlExecute = vlSelf->__VstlTriggered.any();
    if (__VstlExecute) {
        Vtop___024root___eval_stl(vlSelf);
    }
    return (__VstlExecute);
}

#ifdef VL_DEBUG
VL_ATTR_COLD void Vtop___024root___dump_triggers__act(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___dump_triggers__act\n"); );
    // Body
    if ((1U & (~ (IData)(vlSelf->__VactTriggered.any())))) {
        VL_DBG_MSGF("         No triggers active\n");
    }
    if ((1ULL & vlSelf->__VactTriggered.word(0U))) {
        VL_DBG_MSGF("         'act' region trigger index 0 is active: @(posedge clk)\n");
    }
}
#endif  // VL_DEBUG

#ifdef VL_DEBUG
VL_ATTR_COLD void Vtop___024root___dump_triggers__nba(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___dump_triggers__nba\n"); );
    // Body
    if ((1U & (~ (IData)(vlSelf->__VnbaTriggered.any())))) {
        VL_DBG_MSGF("         No triggers active\n");
    }
    if ((1ULL & vlSelf->__VnbaTriggered.word(0U))) {
        VL_DBG_MSGF("         'nba' region trigger index 0 is active: @(posedge clk)\n");
    }
}
#endif  // VL_DEBUG

VL_ATTR_COLD void Vtop___024root___ctor_var_reset(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___ctor_var_reset\n"); );
    // Body
    vlSelf->clk = 0;
    vlSelf->il = 0;
    vlSelf->ce_pix = 0;
    vlSelf->hs = 0;
    vlSelf->vs = 0;
    vlSelf->de = 0;
    vlSelf->f1 = 0;
    vlSelf->r = 0;
    vlSelf->g = 0;
    vlSelf->b = 0;
    vlSelf->lcd_ra = 0;
    vlSelf->lcd_rd = 0;
    vlSelf->top__DOT__v__DOT__h = 0;
    vlSelf->top__DOT__v__DOT__v = 0;
    vlSelf->top__DOT__v__DOT__hs_c = 0;
    vlSelf->top__DOT__v__DOT__vs_c = 0;
    vlSelf->top__DOT__v__DOT__de_c = 0;
    vlSelf->top__DOT__v__DOT__frame_end = 0;
    vlSelf->top__DOT__v__DOT__pl = 0;
    vlSelf->top__DOT__v__DOT__pr = 0;
    vlSelf->top__DOT__v__DOT__lamp = 0;
    vlSelf->top__DOT__v__DOT__d1 = 0;
    vlSelf->top__DOT__v__DOT__d0 = 0;
    for (int __Vi0 = 0; __Vi0 < 1024; ++__Vi0) {
        vlSelf->top__DOT__v__DOT__font[__Vi0] = 0;
    }
    vlSelf->top__DOT__v__DOT__cc_ = 0;
    vlSelf->top__DOT__v__DOT__cd = 0;
    vlSelf->top__DOT__v__DOT__cs = 0;
    vlSelf->top__DOT__v__DOT__rd = 0;
    vlSelf->top__DOT__v__DOT__row = 0;
    vlSelf->top__DOT__v__DOT__rs = 0;
    vlSelf->top__DOT__v__DOT__vin = 0;
    vlSelf->top__DOT__v__DOT__pup = 0;
    vlSelf->top__DOT__v__DOT__lch = 0;
    vlSelf->top__DOT__v__DOT__fq = 0;
    vlSelf->top__DOT__v__DOT__in_lcd = 0;
    vlSelf->top__DOT__v__DOT__bezel = 0;
    vlSelf->top__DOT__v__DOT__dot = 0;
    vlSelf->top__DOT__v__DOT__on = 0;
    vlSelf->top__DOT__v__DOT__tag = 0;
    vlSelf->top__DOT__v__DOT__bar_l = 0;
    vlSelf->top__DOT__v__DOT__bar_r = 0;
    vlSelf->top__DOT__v__DOT__bar_bg = 0;
    vlSelf->top__DOT__v__DOT__lampa = 0;
    vlSelf->top__DOT__v__DOT__yl1 = 0;
    vlSelf->top__DOT__v__DOT__yr1 = 0;
    vlSelf->top__DOT__v__DOT__tr_l = 0;
    vlSelf->top__DOT__v__DOT__tr_r = 0;
    vlSelf->top__DOT__v__DOT__sc = 0;
    vlSelf->top__DOT__v__DOT__sp = 0;
    vlSelf->top__DOT__v__DOT__sbar = 0;
    vlSelf->top__DOT__v__DOT__spk = 0;
    vlSelf->top__DOT__v__DOT__frame = 0;
    vlSelf->top__DOT__v__DOT__grid = 0;
    vlSelf->top__DOT__v__DOT__unnamedblk2__DOT__dy = 0;
    vlSelf->top__DOT__v__DOT__unnamedblk2__DOT__q = 0;
    vlSelf->top__DOT__v__DOT__timing__DOT__div = 0;
    vlSelf->top__DOT__v__DOT__timing__DOT__ln = 0;
    vlSelf->top__DOT__v__DOT__timing__DOT__odd = 0;
    vlSelf->top__DOT__v__DOT__timing__DOT__il_q = 0;
    vlSelf->top__DOT__v__DOT__timing__DOT__last = 0;
    for (int __Vi0 = 0; __Vi0 < 3072; ++__Vi0) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__txt[__Vi0] = 0;
    }
    vlSelf->top__DOT__v__DOT__param_display__DOT__ta = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__tq = 0;
    for (int __Vi0 = 0; __Vi0 < 32; ++__Vi0) {
        vlSelf->top__DOT__v__DOT__param_display__DOT__line[__Vi0] = 0;
    }
    vlSelf->top__DOT__v__DOT__param_display__DOT__c = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__v = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__age = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__n = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__ph = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__busy = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__pend = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__nq = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__use_s = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__sidx = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__h = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__t = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__u = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__p = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__sg = 0;
    vlSelf->top__DOT__v__DOT__param_display__DOT__vch = 0;
    for (int __Vi0 = 0; __Vi0 < 2048; ++__Vi0) {
        vlSelf->top__DOT__v__DOT__waveform__DOT__mem[__Vi0] = 0;
    }
    vlSelf->top__DOT__v__DOT__waveform__DOT__show = 0;
    vlSelf->top__DOT__v__DOT__waveform__DOT__full = 0;
    vlSelf->top__DOT__v__DOT__waveform__DOT__q = 0;
    for (int __Vi0 = 0; __Vi0 < 1024; ++__Vi0) {
        vlSelf->top__DOT__v__DOT__spectrum__DOT__tw[__Vi0] = 0;
    }
    vlSelf->top__DOT__v__DOT__spectrum__DOT__tw_a = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__tw_q = 0;
    for (int __Vi0 = 0; __Vi0 < 2048; ++__Vi0) {
        vlSelf->top__DOT__v__DOT__spectrum__DOT__sb[__Vi0] = 0;
    }
    vlSelf->top__DOT__v__DOT__spectrum__DOT__sb_wp = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__sb_ra = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__sb_q = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__we = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__aa = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__ab = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__da = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__db = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__qa = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__qb = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT____Vcellinp__work__we_b = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__st = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__ph = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__n = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__stage = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__base = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__are = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__aim = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__bre = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__bim = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__tre = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__tim = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__p0 = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__p1 = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__p2 = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__p3 = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__win = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__wp_ = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__lowm = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__k = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__top = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__c = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__bin = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__bend = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__ma = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__mi = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__mag = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__lg = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__best = 0;
    for (int __Vi0 = 0; __Vi0 < 96; ++__Vi0) {
        vlSelf->top__DOT__v__DOT__spectrum__DOT__bars[__Vi0] = 0;
    }
    for (int __Vi0 = 0; __Vi0 < 96; ++__Vi0) {
        vlSelf->top__DOT__v__DOT__spectrum__DOT__peaks[__Vi0] = 0;
    }
    vlSelf->top__DOT__v__DOT__spectrum__DOT__pfall = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT__nbar = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT____Vlvbound_ha87ba326__0 = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT____Vlvbound_h5e27c528__0 = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT____Vlvbound_h2f920703__0 = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT____Vlvbound_h021f9475__0 = 0;
    vlSelf->top__DOT__v__DOT__spectrum__DOT____Vlvbound_hcb9a55f2__0 = 0;
    for (int __Vi0 = 0; __Vi0 < 2048; ++__Vi0) {
        vlSelf->top__DOT__v__DOT__spectrum__DOT__work__DOT__mem[__Vi0] = 0;
    }
    vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__Vfuncout = 0;
    vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__ya = 0;
    vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__yb = 0;
    vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__c = 0;
    vlSelf->__Vfunc_top__DOT__v__DOT__trace__0__first = 0;
    vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__Vfuncout = 0;
    vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__ya = 0;
    vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__yb = 0;
    vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__c = 0;
    vlSelf->__Vfunc_top__DOT__v__DOT__trace__1__first = 0;
    vlSelf->__Vtrigprevexpr___TOP__clk__0 = 0;
}
