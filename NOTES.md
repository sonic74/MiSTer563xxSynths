# m563xx – Virus A on MiSTer — working notes

(Keep this file up to date; it is the hand-over between sessions.)

## Architecture decisions
- Reference: gearmulator (ref/gearmulator). For Virus A/B/C it does NOT emulate the 68331;
  the microcontroller is HLE (`axel/virusLib/microcontroller.cpp`) and talks to the DSP via HDI08/HI08.
- Virus A = DSP56303 (gearmulator: `DspSingle(0x40000, false, nullptr, use56303Peripherals=true)`),
  audio via ESSI0, host via HI08. ESSI clock: ext 4 MHz, samplerate 12 MHz/256 = 46875 Hz.
- Gearmulator memory model for A: P = 0x40000 words; X,Y = 0x20000 each; addresses >= 0x20000
  are bridged (X/Y/P same physical memory).
- ROM: `fw/virus/1.mid` (sector 0 = OS, 0x38000 bytes, padded to 0x40000 with 0xFF)
  is the ROM; v280g. First chunk = DSP boot rom (size, offset, data), rest = command stream fed through HI08.
- Plan: FPGA = DSP56303 core (+HI08, ESSI0, memories). HPS/ARM = HLE microcontroller (port of
  virusLib microcontroller) + MIDI from Linux (ALSA) + ROM loading/boot streaming.
  Audio: core AUDIO_L/R (MiSTer audio out). S/PDIF no longer a goal (removed from AGENTS.md).

## Tools
- Docker image `m563xx-sim` (docker/Dockerfile.sim): verilator, iverilog, arm cross gcc.
- Quartus 17: docker image `ryanfb/quartus-mister:latest`.
- gearmulator native build: `ref/gearmulator/temp/build` (JIT) — virusTestConsole.

## Status / log
- [x] refs cloned (Main_MiSTer, Template_MiSTer, gearmulator), fw unzipped
- [x] tools/vatrace (tools/vatrace/vatrace.cpp; hooks patch tools/gearmulator_trace.patch applied to
      ref/gearmulator dsp56kEmu; build: ref/gearmulator/temp/interp (DSP56K_FORCE_INTERPRETER=ON), target vatrace;
      run: `ref/gearmulator/temp/interp/vatrace/vatrace fw/virus/1.mid out/x.wav 3`)
  Results (3 s, 3-note chord, preset "Overture"):
  - PLL: EXTAL 4 MHz, PCTL=040011 -> 72 MHz core. 1536 clk/sample; gearmulator budget 768 instr/sample.
  - measured 752 instr/sample (incl. WAIT idle), est. 1182 cycles/sample.
  - internal mem used: P 0..0xbcc, X 0..0x800, Y 0..0x800. External (unified P/X/Y) 0x20000..0x3ffff (99K words touched)
  - 42% of executed instructions are fetched from external P. Ext data ~93 accesses/sample.
  - peripherals: HI08 (ffffc2..c7), ESSI0 (ffffb5..bf: TX ffffbc, RX ffffb8, SSISR ffffb7), timers (ffff8x),
    port regs, PLL (fffffd), BCR/AAR (fffff8..fffffb), IPR (ffffff/fffffe).
  - opcode mix: MAC/ADD/TFR/MACR/MPY with parallel moves dominate. Full list: out/vatrace.log
- [x] Fit test: 128Kx24 true-dual-port BRAM (unified external memory) + MiSTer sys = 427/553 M10K (77%). OK.
- [x] DSP core RTL: rtl/dsp/dsp56k_core.sv (+ dsp56k_pkg.sv, generated dsp56k_dec.svh from
      tools/gen/gen_decode.py). 3 stage pipeline F/IQ -> D (decode, AGU, mem read issue) -> E (execute).
      AGU updates computed in D, committed at E (forwarded). Branches/loops/interrupts resolved in E.
- [x] Lockstep co-sim: sim/cosim (cosim.cpp + Makefile). gearmulator interpreter in its own thread streams
      per-instruction register snapshots, peripheral read values and interrupt events; Verilator model replays
      them (peripheral reads served from the log, interrupts forced via irq_pending+dbg_hold).
      Build: `make -C sim/cosim` (verilator runs in docker, output via tar because docker uses userns-remap:
      files written by containers into bind mounts are owned by uid 166536!).
      Run: `ref/gearmulator/temp/interp/cosim/cosim fw/virus/1.mid <maxInstr> [traceFrom]`
      Status: 40M instructions (boot + note on + CC sweep, ~1.1 s audio) match exactly.
- Emulator quirks mirrored: ILLEGAL/TRAP are NOPs; no IPL raise on long interrupts (EMU_COMPAT param);
  REP'd instruction runs inside REP in the emulator (TB skips it).
- [x] Peripherals: rtl/dsp/dsp56303_periph.sv (intc w/ IPRC/IPRP + edge pending latches, HI08 with host FIFOs,
      ESSI0/1, triple timer, misc regs). Memory: rtl/dsp/dsp_mem.sv (+ram.sv). Top: rtl/dsp/dsp56303.sv.
      Firmware uses: ESSI0 rx/tx per slot (2 slots/frame, vectors $30/$36, last slot $34/$3A), timers 0/1 PWM mode
      overflow ints ($26,$2A), HI08 rx/tx ints ($60,$62). IPRP=$30d, IPRC=$e07.
  Important behaviours found:
  - HI08 host flags HF0/HF1 must be ordered with the data stream -> in-band FIFO entries (bit 24 set).
  - HTX: single register in front of the FIFO so that each word gives a new HTDE edge/interrupt.
  - Emulator blocks all interrupts inside a long interrupt (until RTI) instead of raising the IPL -> EMU_COMPAT.
- [x] System sim: sim/sys (systb.cpp): RTL dsp56303 + gearmulator Microcontroller (HLE) through the emulator HDI08
      object used as mailbox. `make -C sim/sys`; run `ref/gearmulator/temp/interp/systb/systb rom.mid out.wav secs`
      (DISASM=<hexaddr> env dumps RTL P memory). Result: boots, preset upgrade handshake OK, plays chord,
      ~795 instr/frame at 96 MHz. ESSI exceptions ($38 x2, $32 x1; emulator $38 x1) only occur during
      boot (up to frame 206, checked at 60/72 MHz). AUDIO NOT VERIFIED against emulator: pitch peaks agree, but envelope and spectral centroid differ
      (e.g. 424 vs 1069 Hz at 0.5 s); systb and vatrace use different note/CC schedules, so this is inconclusive.
      TODO: identical MIDI schedule relative to preset load in both, then compare. ~0.7 M cycles/s sim speed.
- [x] Core v2: 6 stage pipeline F1/F2-D-A-M-X1-X2 (rtl/dsp/dsp56k_core.sv, decoder dsp56k_uop.svh). Standalone Fmax 76.6 MHz
      (slow 100C), 11.5K ALMs, 424 M10K; CPI 1.64. Runs at **72 MHz** (1536 clk/audio frame). Loop ends, jumps, calls and
      returns are predicted in F2; all state commits in X2. Timing run: quartus/dsp_timing/run.sh <newdir> [period].
      Old versions: out/bak.
- [x] Co-sim now includes dsp_mem: sim/run_cosim.sh <instr> [traceFrom] (rebuilds, prints stall statistics).
- [x] Audio check: sim/run_sys.sh <sec> chord|voices runs RTL and emulator with one frame-keyed host schedule.
      chord: 100% BIT-IDENTICAL (lag = different boot time). Lessons:
  - ESSI "last slot" int must be served BEFORE "transmit data" (else L/R swapped); priority order in dsp56303_periph.
  - Emulator budget is 1536 instr/frame (CPI 1); firmware reads its own load (Y:$2e65a) and changes voice handling above
    $80/$c0. voices test (16 notes): not identical because RTL is slower. By load meter: emulator with REFCYCLES=1
    (table cycles, ~real chip) ~ 80% speed, RTL@72MHz ~ 65%. => earlier voice stealing under extreme load. Improve CPI/clock later.
  - tools: cmpwav.py, cmpdump.py (DUMP=frame), cmptrace.py (TRACE=f0,f1), vatrace/dis (disassembler for dumps).
- [x] MiSTer core: VirusA.sv, rtl/virus_core.sv = virus_host.sv (hardware state machine replacing the front panel MCU: boot,
      start-up settings, singles, MIDI, active sensing) + uart_rx + dsp56303. ROM in DDR3 (ddr_rom.sv), image: see virus_host.sv.
      No Linux daemon and no soft CPU needed. Audio = plain AUDIO_L/R like any other core.
      sim/run_core.sh: 100% BIT-IDENTICAL to the emulator (serial MIDI, controllers, program change). sim/ddr: DDR ROM test.
      ./build.sh <newdir>: 18.7K ALMs (45%), 482 M10K (87%), 72 MHz, timing met in all corners.
- [x] HARDWARE TEST 2026-12-26 OK (core in /media/fat/_Other, ROM in games/VirusA): boots, chord,
      CC 40 sweep, program change and note off work; user confirmed sound. tools/mister/play.py (run on the MiSTer) sends MIDI to /dev/ttyS1
      at 31250 baud. Remote control: echo "load_core <rbf>" or "screenshot" > /dev/MiSTer_cmd.
      MIDI keyboard on the MiSTer works too (reported by user). Not tested on hardware yet: OSD options, long runs, high polyphony.
- [x] Core v4 "fast" (releases/VirusA_fast_20261226.rbf, 72 MHz, timing met, 18.9K ALMs): conditional jump prediction (256 x 2 bit),
      exact load-after-store check. Measured against the chip's instruction timing table (sim/run_perf.sh, same instruction stream):
      light playing 95.6% of the chip's cycles (was 104.6%), 16 notes 98.2% (was 109.9%). Lockstep 40M light + 60M heavy OK,
      audio still 100% bit-identical (run_core, run_sys chord). voices test: load meter typically lower than the cycle accurate
      emulator, but the few highest peaks are higher (339 vs 237) - not investigated. Previous version: out/bak/VirusA_v1_hw_ok.rbf, core_v3_hw_ok.sv.
- OSD "T" items: MiSTer sets the status bit and clears it again -> use the rising edge (program stepped by 2 before; fixed in the fast build).
- [x] Display: rtl/waveform.sv (triggered, L cyan / R orange, 25 ms) and rtl/spectrum.sv (2048 point FFT of L+R once per video frame,
      1.3 ms, 96 log columns 30 Hz-20 kHz, 0.75 dB per line, 24 dB grid). Tables: tools/gen/gen_scope.py. Test: sim/run_video.sh in.wav out.png
      (checks the FFT against numpy). Build releases/VirusA_scope_20261226.rbf: 20.5K ALMs, 505 M10K (91%), setup slack +0.77 ns.
      Quartus: implicit .name connections need identical signedness. build.sh takes an output name as 2nd argument.
- build.sh writes no release if timing fails; SEED=n for another fitter seed. Predicted RTS address moved out of the decode path (slack +0.58 ns).
- Program name on screen: virus_host captures preset bytes 240-249 while sending the single; font from MiSTer menu (tools/gen/gen_font.py).
- Program buttons: rtl/prog_buttons.sv (gamepad J1 buttons + d-pad, keyboard arrows / page keys / B, OSD); key and mapped button are merged so
  one press counts once; repeats while held. virus_host loads only the last selected program. Test: sim/buttons.
- [x] Output resampling: rtl/interp8.sv, 8x oversampling (320 taps, tools/gen/gen_interp.py: 90 dB) + linear ramp at 6 MHz in front of MiSTer's
      48 kHz conversion. Measured through the real sys/audio_out.sv (sim/run_audio.sh): aliasing at 1 kHz -52 -> -91 dB, 10 kHz -27 -> -89 dB,
      same as a perfect input. Adds 0.43 ms. Lessons: audio_out takes a value only if it reads it twice in a row (24.576 MHz), so do not change the
      output faster than ~10 MHz; its filter samples with jitter, so avoid big steps. Meters/scope still show the raw 46875 Hz signal.
- [x] Sound files: OSD "Load sounds" (F2, .mid/.syx) -> rtl/file_store.sv + preset_loader.sv: finds single dumps in the byte stream, stores up to
      1024 in DDR3 from ROM image word $18000 (banks C..J). Kept until the core is reloaded. OS 2.80 converts version 0-5 sounds and sends them back,
      takes version >= 6 (B, C, TI) without an answer (sim/sys/presetver.cpp), so virus_host waits a fixed 32 ms for these.
      Test: sim/run_files.sh (damaged files, 130 / 1100 sounds, MIDI bank select, names, audio). Factory B103/B127 are vocoders = silent without input.
      Release name is VirusA again; setup slack +0.21 ns.
- [x] Controller display: rtl/param_display.sv (name, value text, bar for 2.5 s), tables tools/gen/gen_param.py from Access' "Addendum OS28" (parameter list
      of the A, more exact than gearmulator's C list). The OS stores raw values also outside of a parameter's range (sim/sys/ccrange.cpp), only unison is
      limited to 12 voices; the display shows the plain number there. Test: sim/param, CC=n,v sim/run_video.sh.
- [x] Saving sounds, bank U (programs 1280..1407, DDR3 ROM word $38000): rtl/sound_bank.sv, a 64 KB .syx (zeros when new) chosen in the OSD (SC0, remembered in
      config/VirusA.s0; without that MiSTer mounts games/VirusA/boot.vhd), one dump per 512 byte block. Writes only on a save request, one block, skipped if unchanged; read back and compared.
      File is refused unless size and all blocks fit. virus_host keeps the edit buffer: the sound as converted by the OS (answer $F400F4, version 6) +
      controllers (position = number, proven by sim/sys/savecheck.cpp; stored ones: rtl/param_stored.svh). Test: sim/run_files.sh bank.
      Confirmed on hardware 2026-12-29 (saved, core reloaded, sound is there).
      Not saved: page B (arpeggiator etc.), only reachable by SysEx. MIDI: bank select 10.
- [x] Knob modes (OSD "Knobs", status[10:9]): rtl/knob.sv, only for controllers that belong to a sound. "No jump" = value scaling from an absolute knob,
      two relative formats. Parameter ranges: cc_max in rtl/param_stored.svh; switches stored as 127 (many factory sounds) count as "on".
      Test: sim/run_files.sh knob. Made for the user's KOMPLETE KONTROL S25 MK1 (endless knobs, CC 14-29, absolute as far as known).
- [x] LCD like the Virus A (HD44780, 2 x 16): status_video.sv, param_display.sv, font tools/gen/gen_lcd.py. Layout taken from the 8051 front panel code in the
      OS file (flash offset = address): $339A play screen, $3467 channel symbol, $3282 bank letter (lower case if byte 1 of the buffer is set, read as "edited"),
      $32B2 name, $34B9 parameter display, names at $BBC1 (14 characters) and $B7D2 (panel knobs), value lists from $F2D4, custom characters $8140 and $80A8.
      $2EB4 = LCD command, $2EF9 = LCD character. Its knob modes are called Off, Jump, Snap, Rel ($F5B7).
- [x] MIDI output: rtl/sound_send.sv, single dump of the edit buffer (OSD, dump request, optional after every sound change), also meant for MitMIDI
      (~/mitmidi, separate project). Controllers are not echoed. Test: sim/run_files.sh send. Not tried on hardware yet (does midilink pass SysEx on?).
- [x] Demo song: in the second OS file at flash $20002-$29853, behind the ROM sounds. Format as in gearmulator's demoplayback.cpp: packets for the DSP (F0 75 55 .. F7, a multi and
      15 sounds, 3 bytes per word) and MIDI messages, each followed by a delay in ticks; FC = end. F1 EA ED = reload value of timer 2: 4630 us per tick (12 MHz crystal, seen from the baud
      rate setup), 24 ticks = 1/16 at 135 BPM, 170 s. gearmulator uses 54 x 4 samples = 4608 us, by ear. virus_host.sv plays it (states D_*), data in boot.rom (header words 5, 6).
      How the original starts it is unknown. Test: sim/run_demo.sh (all 27705 words and their time against sim/sys/demoref.cpp).
      Played on the hardware by the user 2026-12-31 (songs of both cores). Release VirusA_20261231 = seed 1 (setup slack 0.45 ns, 23.7K ALMs, 517 M10K).
- [x] Multi mode: 128 multis at flash $8000 of the second OS file (boot.rom header words 7, 8). Settings $7A = 2, multi to $116000, sounds of the parts to $10pp00, each confirmed by the DSP
      ($F400F4) within about 1 ms: 50 ms for everything. Part settings: 32 bank, 48 program, 64 channel, 240 flags (bit 6: program change enabled; gearmulator ignores it).
      Test: sim/run_multi.sh (words against the OS files).
      Audio of the whole core cannot be compared bit by bit here: oscillator phases depend on how fast the DSP works while the sounds are loaded, gearmulator deviates from itself with REFSPEED=65/90
      (systb with WORDS=file). Memory after loading: only running counters, phases and the random generator differ. Therefore lockstep: MULTI=file sim/cosim (file from sim/multi/dumps.py).
      This found a DSP bug: ADD/SUB #long did not sign-extend the immediate (only CMP did); negative ones occur at two places of the Virus OS, not in the Microwave's. Fixed
      in dsp56k_uop.svh; multis 0, 10 (50M instructions) and 3, 6, 9, 17, 20, 22 (30M) without a difference.
      sim/core/coretb: EVENTS=file, WLOG=file; sim/sys/replay plays the logged words on gearmulator's DSP (demo song: bit-identical for the first 3 s, then single words fall into other blocks).
- [x] MIDI at the user port, both cores: rtl/midi_merge2.sv puts two inputs together, message by message (running status, SysEx, real time, 0.3 s timeout). Pins checked in the sources of
      AtariST, Minimig, ao486 (sys/mt32pi.sv: midi_rx = USER_IN[0] without an mt32-pi, USER_OUT[1] = midi_tx). Test: sim/run_merge2.sh, PORT2=1 sim/core/coretb (bit-identical).
- [x] Virus: SysEx input (rtl/sysex_in.sv). A dump goes into a buffer, after the checksum to DDR3 (edit buffer slots from word $3c000, or over the bank), then an event in the order of the other
      MIDI events makes virus_host load it. Parameter changes: F4F4<page>, part/parameter/value, as Microcontroller::send. Words checked in sim/multi/check.py, whole way in sim/files/tb.cpp (x).
- [x] Virus: multis can be edited and saved. The program buttons make a page C parameter change (E_SET in virus_host.sv), the same way as received ones; the multi edit buffer follows them like gearmulator's
      applyToMultiEditBuffer. Second instance of sound_bank.sv (dump type 11, DDR3 from word $3d000, 86 words each), second MiSTer image (SC1). Tests: sim/multi/check.py (words and buffer), sim/files/tb.cpp (m).
- [ ] Ideas: UI.
- Test bench pitfalls: pgrep -f in a wait loop matches itself; peripheral reads behind a REP (fixed in cosim.cpp).
- [ ] Older notes:: reference run of Virus A in interpreter; memory heat map, opcode histogram,
      cycles/sample; later instruction traces for RTL compare

## Nord Lead 2x feasibility (measured in gearmulator's interpreter, tools/n2xload, results in out/n2x)
- 2 x DSP56362 at 113.246 MHz, 98304 Hz: 1152 cycles per sample. Always 10 voices per DSP (`do #$a`), load independent of the notes.
- n2xdsp.cpp: one line changed so that interpreter builds do not call the JIT (crash). Program change by MIDI had no effect in the test; use the buttons.
- X data up to $15e3, Y up to $1583 = internal memory. Numbers: see out/n2x/btn.txt and demo.txt.

## Waldorf Microwave II feasibility (tools/xtload, OS 2.33, results in out/xt)
- 1 x DSP56303 at 81.92 MHz (10.24 MHz x 8), 40 kHz: 2048 cycles per sample. Load independent of the notes; it waits for the next sample at $0755-$075b (+ $06ab-$06b3).
- Program and most data in the internal 4K/2K/2K. External Y memory: wavetables at $20000 (8 bit, bits 23-16; 32K words filled in single mode, up to 8 x $4000 for
  the parts), effects at $80000 (32K words, 24 bit). Fits into M10K. BCR: 1 wait state, not modelled by gearmulator. Needs a 68331 (128K RAM, 256K ROM).
- DSP alone built for 82 MHz without changes: 75.1 - 77.9 MHz (4 seeds).
- In gearmulator's memory hooks area 0 = P, 1 = X, 2 = Y.

## Working rules
- Compare with gearmulator bit by bit wherever possible. Say what was only simulated and what was confirmed on hardware.
- Never publish firmware or data derived from it (.gitignore). No release if timing fails (build.sh). Commit after every working step.
- MiSTer: do not disturb a running core without asking, write to the SD card only when necessary (sounds: only when the user saves).
- Decided against: Virus B/C/TI for now, S/PDIF or own Linux audio, controller remapping, a 8051 with the original panel software. Next synth: docs/MICROWAVE.md

## Microwave II / XT core (details: docs/MICROWAVE.md)
- Own CPU32 core (rtl/cpu32, identical with Musashi for 60 M instructions: sim/run_mw_cpu.sh), DSP with DMA and host commands (bit-identical replay:
  sim/run_mw_dsp.sh), 68331 peripherals, front panel, HI08 with bootstrap (rtl/mw), whole core: sim/run_mw_sys.sh, MiSTer: PROJ=MicrowaveXT ./build.sh.
- Firmware: the two flash halves (.bin, 128 KB), chosen in the OSD (FC0, FC1); mw_rom.sv recognises them by the first byte (C0 lower, DE upper) and interleaves them. Both in one file (boot.rom,
  C0 DE) works, too. A half loaded later starts a new pair, because the firmware changes the flash image while it runs. Test: sim/run_mw_rom.sh. The halves are not tried on hardware yet.
- Pitfalls: pkill -f matches the own shell; Quartus 17 does not take localparam in a parameter port list; a .qsf without a newline at the end swallows
  an appended line.

## 15 kHz interlace (both cores)
rtl/vid_timing.sv: progressive 764x524 at 24 MHz pixels, or interlaced 764 x 262.5 at 12 MHz pixels (15.707 kHz). Top field = even lines, 263 lines,
vsync half a line later; bottom field 262 lines. v = 2 * line + field, so the drawing code is shared; per-line counters in status_video and mw_video
are now computed from v. VGA_F1 = 1 in the top field (MiSTer's ascal writes the field with F1 = 0 to the odd lines). OSD O[13] in both cores.
sim/run_video.sh: frame rebuilt from the sync signals equals the progressive one; progressive output byte-identical to the previous version.
1-pixel horizontal lines (Virus scope grid, zero line) will flicker at 30 Hz on a CRT.

Hardware, 2026-12-31: `VirusA_multi_seed1` and `MicrowaveXT_port_seed2` start on the MiSTer, key D starts the demo songs, display, waveform and spectrum are right
(pictures in the README). Still not tried on hardware: user port, SysEx reception, multi editing and saving.

Virus firmware as .mid files (rtl/mid_rom.sv, file_store.sv): OSD entries "FC0" (boot.rom or .mid) and "FC1" (.mid). MiSTer remembers the chosen files and loads them at every start; with a file chosen
under FC0 it does not load boot.rom by itself. The core recognises a .mid file by its first byte and the half by the sector numbers in it, checks every packet's checksum and the number of packets,
and builds the ROM image (virus_host.sv) when both halves are there (0.05 s). Test: `sim/run_mid.sh 1.mid 2.mid`, makes releases/boot.rom for the other tests if it is missing; complete core: `MID1=.. MID2=.. sim/files/tb send`. Not tried on hardware yet.
