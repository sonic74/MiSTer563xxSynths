// Verilated -*- C++ -*-
// DESCRIPTION: Verilator output: Design implementation internals
// See Vtop.h for the primary calling header

#include "Vtop__pch.h"
#include "Vtop___024root.h"

void Vtop___024root___eval_act(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval_act\n"); );
}

VL_INLINE_OPT void Vtop___024root___nba_sequent__TOP__0(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___nba_sequent__TOP__0\n"); );
    // Init
    IData/*19:0*/ top__DOT__v__DOT__timing__DOT__pos;
    top__DOT__v__DOT__timing__DOT__pos = 0;
    CData/*4:0*/ __Vdly__top__DOT__v__DOT__lamp;
    __Vdly__top__DOT__v__DOT__lamp = 0;
    CData/*5:0*/ __Vdly__top__DOT__v__DOT__col;
    __Vdly__top__DOT__v__DOT__col = 0;
    CData/*3:0*/ __Vdly__top__DOT__v__DOT__cx;
    __Vdly__top__DOT__v__DOT__cx = 0;
    CData/*4:0*/ __Vdly__top__DOT__v__DOT__ledn;
    __Vdly__top__DOT__v__DOT__ledn = 0;
    CData/*3:0*/ __Vdly__top__DOT__v__DOT__lx15;
    __Vdly__top__DOT__v__DOT__lx15 = 0;
    CData/*2:0*/ __Vdly__top__DOT__v__DOT__timing__DOT__div;
    __Vdly__top__DOT__v__DOT__timing__DOT__div = 0;
    SData/*9:0*/ __Vdly__top__DOT__v__DOT__h;
    __Vdly__top__DOT__v__DOT__h = 0;
    SData/*9:0*/ __Vdly__top__DOT__v__DOT__timing__DOT__ln;
    __Vdly__top__DOT__v__DOT__timing__DOT__ln = 0;
    CData/*0:0*/ __Vdly__top__DOT__v__DOT__timing__DOT__il_q;
    __Vdly__top__DOT__v__DOT__timing__DOT__il_q = 0;
    // Body
    __Vdly__top__DOT__v__DOT__timing__DOT__div = vlSelf->top__DOT__v__DOT__timing__DOT__div;
    __Vdly__top__DOT__v__DOT__cx = vlSelf->top__DOT__v__DOT__cx;
    __Vdly__top__DOT__v__DOT__col = vlSelf->top__DOT__v__DOT__col;
    __Vdly__top__DOT__v__DOT__ledn = vlSelf->top__DOT__v__DOT__ledn;
    __Vdly__top__DOT__v__DOT__lx15 = vlSelf->top__DOT__v__DOT__lx15;
    __Vdly__top__DOT__v__DOT__lamp = vlSelf->top__DOT__v__DOT__lamp;
    __Vdly__top__DOT__v__DOT__h = vlSelf->top__DOT__v__DOT__h;
    __Vdly__top__DOT__v__DOT__timing__DOT__ln = vlSelf->top__DOT__v__DOT__timing__DOT__ln;
    __Vdly__top__DOT__v__DOT__timing__DOT__il_q = vlSelf->top__DOT__v__DOT__timing__DOT__il_q;
    if (vlSelf->ce_pix) {
        if ((0x4fU == (IData)(vlSelf->top__DOT__v__DOT__h))) {
            __Vdly__top__DOT__v__DOT__col = 0U;
            __Vdly__top__DOT__v__DOT__cx = 0U;
            __Vdly__top__DOT__v__DOT__ledn = 0U;
            __Vdly__top__DOT__v__DOT__lx15 = 0U;
        } else {
            if ((0xbU == (IData)(vlSelf->top__DOT__v__DOT__cx))) {
                __Vdly__top__DOT__v__DOT__col = (0x3fU 
                                                 & ((IData)(1U) 
                                                    + (IData)(vlSelf->top__DOT__v__DOT__col)));
                __Vdly__top__DOT__v__DOT__cx = 0U;
            } else {
                __Vdly__top__DOT__v__DOT__cx = (0xfU 
                                                & ((IData)(1U) 
                                                   + (IData)(vlSelf->top__DOT__v__DOT__cx)));
            }
            if ((0xeU == (IData)(vlSelf->top__DOT__v__DOT__lx15))) {
                __Vdly__top__DOT__v__DOT__ledn = (0x1fU 
                                                  & ((IData)(1U) 
                                                     + (IData)(vlSelf->top__DOT__v__DOT__ledn)));
                __Vdly__top__DOT__v__DOT__lx15 = 0U;
            } else {
                __Vdly__top__DOT__v__DOT__lx15 = (0xfU 
                                                  & ((IData)(1U) 
                                                     + (IData)(vlSelf->top__DOT__v__DOT__lx15)));
            }
        }
        if ((0x2fbU == (IData)(vlSelf->top__DOT__v__DOT__h))) {
            __Vdly__top__DOT__v__DOT__h = 0U;
            if (((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln) 
                 >= (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__last))) {
                vlSelf->top__DOT__v__DOT__timing__DOT__odd 
                    = ((IData)(vlSelf->il) & (~ (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__odd)));
                __Vdly__top__DOT__v__DOT__timing__DOT__ln = 0U;
                __Vdly__top__DOT__v__DOT__timing__DOT__il_q 
                    = vlSelf->il;
            } else {
                __Vdly__top__DOT__v__DOT__timing__DOT__ln 
                    = (0x3ffU & ((IData)(1U) + (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln)));
            }
        } else {
            __Vdly__top__DOT__v__DOT__h = (0x3ffU & 
                                           ((IData)(1U) 
                                            + (IData)(vlSelf->top__DOT__v__DOT__h)));
        }
        vlSelf->hs = vlSelf->top__DOT__v__DOT__hs_c;
        vlSelf->vs = vlSelf->top__DOT__v__DOT__vs_c;
        vlSelf->de = vlSelf->top__DOT__v__DOT__de_c;
        vlSelf->b = 0x18U;
        if (vlSelf->top__DOT__v__DOT__in_lcd) {
            vlSelf->b = ((IData)(vlSelf->top__DOT__v__DOT__dot)
                          ? 0x10U : 0x40U);
        }
        if (vlSelf->top__DOT__v__DOT__in_led) {
            vlSelf->b = ((1U & (0x80001235U >> (IData)(vlSelf->top__DOT__v__DOT__ledn)))
                          ? 0x20U : 0x10U);
        }
        vlSelf->g = 0x10U;
        if (vlSelf->top__DOT__v__DOT__in_lcd) {
            vlSelf->g = (0xffU & (((IData)(vlSelf->top__DOT__v__DOT__dot)
                                    ? 0x102010U : 0x80c040U) 
                                  >> 8U));
        }
        if (vlSelf->top__DOT__v__DOT__in_led) {
            vlSelf->g = (0xffU & (((1U & (0x80001235U 
                                          >> (IData)(vlSelf->top__DOT__v__DOT__ledn)))
                                    ? 0xff3020U : 0x301010U) 
                                  >> 8U));
        }
        if (vlSelf->top__DOT__v__DOT__in_midi) {
            vlSelf->b = ((0U != (IData)(vlSelf->top__DOT__v__DOT__lamp))
                          ? 0x20U : 0x10U);
            vlSelf->g = (0xffU & (((0U != (IData)(vlSelf->top__DOT__v__DOT__lamp))
                                    ? 0x20ff20U : 0x103010U) 
                                  >> 8U));
        }
        vlSelf->r = 0x10U;
        if (vlSelf->top__DOT__v__DOT__in_lcd) {
            vlSelf->r = (0xffU & (((IData)(vlSelf->top__DOT__v__DOT__dot)
                                    ? 0x102010U : 0x80c040U) 
                                  >> 0x10U));
        }
        if (vlSelf->top__DOT__v__DOT__in_led) {
            vlSelf->r = (0xffU & (((1U & (0x80001235U 
                                          >> (IData)(vlSelf->top__DOT__v__DOT__ledn)))
                                    ? 0xff3020U : 0x301010U) 
                                  >> 0x10U));
        }
        if (vlSelf->top__DOT__v__DOT__in_midi) {
            vlSelf->r = (0xffU & (((0U != (IData)(vlSelf->top__DOT__v__DOT__lamp))
                                    ? 0x20ff20U : 0x103010U) 
                                  >> 0x10U));
        }
        if ((1U & (~ (IData)(vlSelf->top__DOT__v__DOT__de_c)))) {
            vlSelf->b = 0U;
            vlSelf->g = 0U;
            vlSelf->r = 0U;
        }
        vlSelf->top__DOT__v__DOT__cx2 = vlSelf->top__DOT__v__DOT__cx1;
        vlSelf->top__DOT__v__DOT__in2 = vlSelf->top__DOT__v__DOT__in1;
        vlSelf->top__DOT__v__DOT__vis2 = vlSelf->top__DOT__v__DOT__vis1;
        vlSelf->top__DOT__v__DOT__fq = vlSelf->top__DOT__v__DOT__font
            [((0x3f8U & ((IData)(vlSelf->lcd_rd) << 3U)) 
              | (IData)(vlSelf->top__DOT__v__DOT__dr1))];
        vlSelf->top__DOT__v__DOT__cx1 = vlSelf->top__DOT__v__DOT__cx;
        vlSelf->top__DOT__v__DOT__in1 = vlSelf->top__DOT__v__DOT__in_lcd;
        vlSelf->top__DOT__v__DOT__vis1 = (0x18U > (IData)(vlSelf->top__DOT__v__DOT__ry));
        vlSelf->top__DOT__v__DOT__dr1 = vlSelf->top__DOT__v__DOT__dotrow;
        if ((0U == (IData)(vlSelf->top__DOT__v__DOT__h))) {
            vlSelf->top__DOT__v__DOT__unnamedblk1__DOT__dy 
                = (0x3ffU & ((IData)(vlSelf->top__DOT__v__DOT__v) 
                             - (IData)(0xc8U)));
            vlSelf->top__DOT__v__DOT__unnamedblk1__DOT__y 
                = (0x1fU & ((0x1bU <= (IData)(vlSelf->top__DOT__v__DOT__unnamedblk1__DOT__dy))
                             ? ((IData)(vlSelf->top__DOT__v__DOT__unnamedblk1__DOT__dy) 
                                - (IData)(0x1bU)) : (IData)(vlSelf->top__DOT__v__DOT__unnamedblk1__DOT__dy)));
            vlSelf->top__DOT__v__DOT__unnamedblk1__DOT__m 
                = (0x3ffU & ((IData)(0xbU) * (IData)(vlSelf->top__DOT__v__DOT__unnamedblk1__DOT__y)));
            vlSelf->top__DOT__v__DOT__line = (0x1bU 
                                              <= (IData)(vlSelf->top__DOT__v__DOT__unnamedblk1__DOT__dy));
            vlSelf->top__DOT__v__DOT__ry = vlSelf->top__DOT__v__DOT__unnamedblk1__DOT__y;
            vlSelf->top__DOT__v__DOT__dotrow = (7U 
                                                & ((IData)(vlSelf->top__DOT__v__DOT__unnamedblk1__DOT__m) 
                                                   >> 5U));
        }
    }
    if ((((IData)(vlSelf->ce_pix) & ((0x2fbU == (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                     & ((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln) 
                                        >= (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__last)))) 
         & (0U != (IData)(vlSelf->top__DOT__v__DOT__lamp)))) {
        __Vdly__top__DOT__v__DOT__lamp = (0x1fU & ((IData)(vlSelf->top__DOT__v__DOT__lamp) 
                                                   - (IData)(1U)));
    }
    vlSelf->top__DOT__v__DOT__col = __Vdly__top__DOT__v__DOT__col;
    vlSelf->top__DOT__v__DOT__lx15 = __Vdly__top__DOT__v__DOT__lx15;
    vlSelf->top__DOT__v__DOT__timing__DOT__ln = __Vdly__top__DOT__v__DOT__timing__DOT__ln;
    vlSelf->top__DOT__v__DOT__ledn = __Vdly__top__DOT__v__DOT__ledn;
    vlSelf->top__DOT__v__DOT__lamp = __Vdly__top__DOT__v__DOT__lamp;
    vlSelf->top__DOT__v__DOT__dot = ((IData)(vlSelf->top__DOT__v__DOT__in2) 
                                     & ((IData)(vlSelf->top__DOT__v__DOT__vis2) 
                                        & ((0xaU > (IData)(vlSelf->top__DOT__v__DOT__cx2)) 
                                           & ((4U >= 
                                               (7U 
                                                & ((IData)(4U) 
                                                   - 
                                                   ((IData)(vlSelf->top__DOT__v__DOT__cx2) 
                                                    >> 1U)))) 
                                              && (1U 
                                                  & ((IData)(vlSelf->top__DOT__v__DOT__fq) 
                                                     >> 
                                                     (7U 
                                                      & ((IData)(4U) 
                                                         - 
                                                         ((IData)(vlSelf->top__DOT__v__DOT__cx2) 
                                                          >> 1U)))))))));
    vlSelf->top__DOT__v__DOT__cx = __Vdly__top__DOT__v__DOT__cx;
    vlSelf->top__DOT__v__DOT__h = __Vdly__top__DOT__v__DOT__h;
    vlSelf->lcd_ra = (0x7fU & (((IData)(vlSelf->top__DOT__v__DOT__line)
                                 ? 0x28U : 0U) + (IData)(vlSelf->top__DOT__v__DOT__col)));
    top__DOT__v__DOT__timing__DOT__pos = (((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln) 
                                           << 0xaU) 
                                          | (IData)(vlSelf->top__DOT__v__DOT__h));
    __Vdly__top__DOT__v__DOT__timing__DOT__div = (((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__div) 
                                                   >= 
                                                   ((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__il_q)
                                                     ? 5U
                                                     : 2U))
                                                   ? 0U
                                                   : 
                                                  (7U 
                                                   & ((IData)(1U) 
                                                      + (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__div))));
    vlSelf->ce_pix = (0U == (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__div));
    vlSelf->top__DOT__v__DOT__timing__DOT__div = __Vdly__top__DOT__v__DOT__timing__DOT__div;
    vlSelf->top__DOT__v__DOT__timing__DOT__il_q = __Vdly__top__DOT__v__DOT__timing__DOT__il_q;
    if (vlSelf->top__DOT__v__DOT__timing__DOT__il_q) {
        vlSelf->top__DOT__v__DOT__hs_c = ((0x292U <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & (0x2caU 
                                             > (IData)(vlSelf->top__DOT__v__DOT__h)));
        if (vlSelf->top__DOT__v__DOT__timing__DOT__odd) {
            vlSelf->top__DOT__v__DOT__timing__DOT__last = 0x105U;
            vlSelf->top__DOT__v__DOT__vs_c = ((0x3d292U 
                                               <= top__DOT__v__DOT__timing__DOT__pos) 
                                              & (0x3de92U 
                                                 > top__DOT__v__DOT__timing__DOT__pos));
        } else {
            vlSelf->top__DOT__v__DOT__timing__DOT__last = 0x106U;
            vlSelf->top__DOT__v__DOT__vs_c = ((0x3d514U 
                                               <= top__DOT__v__DOT__timing__DOT__pos) 
                                              & (0x3e114U 
                                                 > top__DOT__v__DOT__timing__DOT__pos));
        }
        vlSelf->top__DOT__v__DOT__de_c = ((0x280U > (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & (0xf0U 
                                             > (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln)));
        vlSelf->top__DOT__v__DOT__v = ((0x3feU & ((IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln) 
                                                  << 1U)) 
                                       | (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__odd));
        vlSelf->f1 = (1U & (~ (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__odd)));
    } else {
        vlSelf->top__DOT__v__DOT__hs_c = ((0x290U <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & (0x2f0U 
                                             > (IData)(vlSelf->top__DOT__v__DOT__h)));
        vlSelf->top__DOT__v__DOT__timing__DOT__last = 0x20bU;
        vlSelf->top__DOT__v__DOT__de_c = ((0x280U > (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                          & (0x1e0U 
                                             > (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln)));
        vlSelf->top__DOT__v__DOT__vs_c = ((0x1eaU <= (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln)) 
                                          & (0x1ecU 
                                             > (IData)(vlSelf->top__DOT__v__DOT__timing__DOT__ln)));
        vlSelf->top__DOT__v__DOT__v = vlSelf->top__DOT__v__DOT__timing__DOT__ln;
        vlSelf->f1 = 0U;
    }
    vlSelf->top__DOT__v__DOT__in_lcd = ((0x50U <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                        & ((0x230U 
                                            > (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                           & ((0xc8U 
                                               <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                              & (0xfeU 
                                                 > (IData)(vlSelf->top__DOT__v__DOT__v)))));
    vlSelf->top__DOT__v__DOT__in_midi = ((0x96U <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                         & ((0xa6U 
                                             > (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                            & ((0x21cU 
                                                <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                               & (0x22cU 
                                                  > (IData)(vlSelf->top__DOT__v__DOT__h)))));
    vlSelf->top__DOT__v__DOT__in_led = ((0x118U <= (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                        & ((0x122U 
                                            > (IData)(vlSelf->top__DOT__v__DOT__v)) 
                                           & ((0x50U 
                                               <= (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                              & ((0x230U 
                                                  > (IData)(vlSelf->top__DOT__v__DOT__h)) 
                                                 & (0xaU 
                                                    > (IData)(vlSelf->top__DOT__v__DOT__lx15))))));
}

void Vtop___024root___eval_nba(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval_nba\n"); );
    // Body
    if ((1ULL & vlSelf->__VnbaTriggered.word(0U))) {
        Vtop___024root___nba_sequent__TOP__0(vlSelf);
    }
}

void Vtop___024root___eval_triggers__act(Vtop___024root* vlSelf);

bool Vtop___024root___eval_phase__act(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval_phase__act\n"); );
    // Init
    VlTriggerVec<1> __VpreTriggered;
    CData/*0:0*/ __VactExecute;
    // Body
    Vtop___024root___eval_triggers__act(vlSelf);
    __VactExecute = vlSelf->__VactTriggered.any();
    if (__VactExecute) {
        __VpreTriggered.andNot(vlSelf->__VactTriggered, vlSelf->__VnbaTriggered);
        vlSelf->__VnbaTriggered.thisOr(vlSelf->__VactTriggered);
        Vtop___024root___eval_act(vlSelf);
    }
    return (__VactExecute);
}

bool Vtop___024root___eval_phase__nba(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval_phase__nba\n"); );
    // Init
    CData/*0:0*/ __VnbaExecute;
    // Body
    __VnbaExecute = vlSelf->__VnbaTriggered.any();
    if (__VnbaExecute) {
        Vtop___024root___eval_nba(vlSelf);
        vlSelf->__VnbaTriggered.clear();
    }
    return (__VnbaExecute);
}

#ifdef VL_DEBUG
VL_ATTR_COLD void Vtop___024root___dump_triggers__nba(Vtop___024root* vlSelf);
#endif  // VL_DEBUG
#ifdef VL_DEBUG
VL_ATTR_COLD void Vtop___024root___dump_triggers__act(Vtop___024root* vlSelf);
#endif  // VL_DEBUG

void Vtop___024root___eval(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval\n"); );
    // Init
    IData/*31:0*/ __VnbaIterCount;
    CData/*0:0*/ __VnbaContinue;
    // Body
    __VnbaIterCount = 0U;
    __VnbaContinue = 1U;
    while (__VnbaContinue) {
        if (VL_UNLIKELY((0x64U < __VnbaIterCount))) {
#ifdef VL_DEBUG
            Vtop___024root___dump_triggers__nba(vlSelf);
#endif
            VL_FATAL_MT("/home/skynet/m563xx/sim/video/top_mw.sv", 1, "", "NBA region did not converge.");
        }
        __VnbaIterCount = ((IData)(1U) + __VnbaIterCount);
        __VnbaContinue = 0U;
        vlSelf->__VactIterCount = 0U;
        vlSelf->__VactContinue = 1U;
        while (vlSelf->__VactContinue) {
            if (VL_UNLIKELY((0x64U < vlSelf->__VactIterCount))) {
#ifdef VL_DEBUG
                Vtop___024root___dump_triggers__act(vlSelf);
#endif
                VL_FATAL_MT("/home/skynet/m563xx/sim/video/top_mw.sv", 1, "", "Active region did not converge.");
            }
            vlSelf->__VactIterCount = ((IData)(1U) 
                                       + vlSelf->__VactIterCount);
            vlSelf->__VactContinue = 0U;
            if (Vtop___024root___eval_phase__act(vlSelf)) {
                vlSelf->__VactContinue = 1U;
            }
        }
        if (Vtop___024root___eval_phase__nba(vlSelf)) {
            __VnbaContinue = 1U;
        }
    }
}

#ifdef VL_DEBUG
void Vtop___024root___eval_debug_assertions(Vtop___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vtop__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vtop___024root___eval_debug_assertions\n"); );
    // Body
    if (VL_UNLIKELY((vlSelf->clk & 0xfeU))) {
        Verilated::overWidthError("clk");}
    if (VL_UNLIKELY((vlSelf->il & 0xfeU))) {
        Verilated::overWidthError("il");}
}
#endif  // VL_DEBUG
