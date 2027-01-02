# m563xx – Virus A and Microwave II / XT on MiSTer — working notes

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

## microQ feasibility (emulator only, 2027-01-01: gearmulator's interpreter, tools/mqload, OS 2.23)
- 1 x DSP56362, PCTL $35000d: 33.8688 MHz x 14 / 4 = 118.54 MHz, 2688 cycles per sample at 44.1 kHz (the 101.6 MHz in gearmulator's doc are for the
  voice expansion). 2024 program words executed, all internal. 68331 with 256 KB RAM and 512 KB flash, 20.97 MHz like the Microwave.
- Works in blocks of 16 samples: 250 cycles per sample without notes, then 120-185 per voice (10 factory sounds, effects included).
- **The firmware adapts to the speed of the DSP**: after each voice it looks whether the time of the block is over and drops the rest of the list
  ($c94-$cbf). Voices rendered with 16-32 notes held: original speed 10-15, 61 % (72 MHz) 5-9 (without A100, which plays 4-6 at both). No late blocks at 61 %.
  Not modelled: 1 wait state per external access (BCR; 150-340 accesses per sample), which costs the original chip voices, too.
  Measured with changed MIDI notes only, single mode, no multi mode, no audio input, no vocoder.
- External memory: X and Y share one window $80000-$bffff (AAR0). Used after boot: $80000-$82fff, $84c80-$9ffff in parts, $a8000-$a9fff, $b0000-$bffff
  (delays, depends on the effect), together up to ~135K words of 24 bits; plus accesses to Y $1c0000-$1c07ff (AAR1, purpose unknown). To be settled first:
  which addresses are the same physical RAM.
- Would need: 68331 RAM in DDR3 behind a cache (no block RAM left next to the DSP's), ESAI, the panel (buttons, encoders, 2 x 20 LCD).
- The firmware image in circulation has its bytes swapped (".232"): `dd conv=swab`. Program change reception is off, mqload switches it on by SysEx.

## Working rules
- Compare with gearmulator bit by bit wherever possible. Say what was only simulated and what was confirmed on hardware.
- Never publish firmware or data derived from it (.gitignore). No release if timing fails (build.sh). Commit after every working step.
- MiSTer: do not disturb a running core without asking, write to the SD card only when necessary (sounds: only when the user saves).
- Decided against: Virus B/C/TI for now, S/PDIF or own Linux audio, controller remapping, a 8051 with the original panel software.

## 15 kHz interlace (both cores)
rtl/vid_timing.sv: progressive 764x524 at 24 MHz pixels, or interlaced 764 x 262.5 at 12 MHz pixels (15.707 kHz). Top field = even lines, 263 lines,
vsync half a line later; bottom field 262 lines. v = 2 * line + field, so the drawing code is shared; per-line counters in status_video and mw_video
are now computed from v. VGA_F1 = 1 in the top field (MiSTer's ascal writes the field with F1 = 0 to the odd lines). OSD O[13] in both cores.
sim/run_video.sh: frame rebuilt from the sync signals equals the progressive one; progressive output byte-identical to the previous version.
1-pixel horizontal lines (Virus scope grid, zero line) will flicker at 30 Hz on a CRT.

## Hardware tests
2026-12-31: `VirusA_multi_seed1` and `MicrowaveXT_port_seed2` start on the MiSTer, key D starts the demo songs, display, waveform and spectrum are right
(pictures in the README). Both cores load their firmware files (.mid, .bin) by themselves after they were chosen once, and saving works on the Microwave (user).
Still not tried on hardware: user port, SysEx reception, multi editing and saving on the Virus.

## Virus firmware as .mid files
(rtl/mid_rom.sv, file_store.sv): OSD entries "FC0" (boot.rom or .mid) and "FC1" (.mid). MiSTer remembers the chosen files and loads them at every start; with a file chosen
under FC0 it does not load boot.rom by itself. The core recognises a .mid file by its first byte and the half by the sector numbers in it, checks every packet's checksum and the number of packets,
and builds the ROM image (virus_host.sv) when both halves are there (0.05 s). Test: `sim/run_mid.sh 1.mid 2.mid`, makes releases/boot.rom for the other tests if it is missing; complete core: `MID1=.. MID2=.. sim/files/tb send`.

## Microwave II / XT core
### Overview
- Own CPU32 core (rtl/cpu32, identical with Musashi for 60 M instructions: sim/run_mw_cpu.sh), DSP with DMA and host commands (bit-identical replay:
  sim/run_mw_dsp.sh), 68331 peripherals, front panel, HI08 with bootstrap (rtl/mw), whole core: sim/run_mw_sys.sh, MiSTer: PROJ=MicrowaveXT ./build.sh.
- Firmware: the two flash halves (.bin, 128 KB), chosen in the OSD (FC0, FC1); mw_rom.sv recognises them by the first byte (C0 lower, DE upper) and interleaves them. Both in one file (boot.rom,
  C0 DE) works, too. A half loaded later starts a new pair, because the firmware changes the flash image while it runs. Test: sim/run_mw_rom.sh.
- Pitfalls: pkill -f matches the own shell; Quartus 17 does not take localparam in a parameter port list; a .qsf without a newline at the end swallows
  an appended line.

No voice expansion (3 DSPs, does not fit). Firmware files (not in Git) for the tests: fw/mw2, *lower* chip first.
Reference: ref/gearmulator/source/waldi/xt/xtLib (xtUc.cpp address map and pins, xtDSP.cpp boot and host port, xtLcd.cpp, xtHardware.cpp timing), built in
ref/gearmulator/temp/xt with the interpreter. tools/xtload shows how to run it.
DSP memory: P 4K, X 2K, Y 2K internal; external Y: wavetables $20000-$3ffff (8 bit, 8 banks of $4000), effects $80000-$97fff (24 bit, 96K words, in DDR3 since 2027-01-01). dsp_mem.sv is made for the Virus and needs parameters.

Shared code: move things out of the Virus files when the Microwave really needs them, not earlier. Reusable as they are: rtl/dsp, uart_rx, ddr_rom, interp8,
spectrum, waveform, knob, prog_buttons. Virus only: virus_host, virus_core, param_display, preset_loader, sound_bank (block access is general), the LCD in status_video.
Every change to rtl/dsp must pass sim/run_cosim.sh, sim/run_core.sh and sim/run_files.sh of the Virus.

### Feasibility (tools/xtload, OS 2.33, results in out/xt)
- 1 x DSP56303 at 81.92 MHz (10.24 MHz x 8), 40 kHz: 2048 cycles per sample. Load independent of the notes; it waits for the next sample at $0755-$075b (+ $06ab-$06b3).
- Program and most data in the internal 4K/2K/2K. External Y memory: wavetables at $20000 (8 bit, bits 23-16; 32K words filled in single mode, up to 8 x $4000 for
  the parts), effects at $80000 (32K words, 24 bit). Fits into M10K. BCR: 1 wait state, not modelled by gearmulator. Needs a 68331 (128K RAM, 256K ROM).
- DSP alone built for 82 MHz without changes: 75.1 - 77.9 MHz (4 seeds).
- In gearmulator's memory hooks area 0 = P, 1 = X, 2 = Y.

### Load (done)
tools/xtload/xtmulti.cpp (build: `make -C ref/gearmulator/temp/xt xtmulti`, run with the two EPROM halves and an output prefix; log in out/xt/multi.log).
The firmware is the XT one ("Waldorf Microwave XT Version 2.33"). Multi mode is switched on with a mode dump `F0 3E 0E 00 17 01 F7`, instruments by multi
parameter changes `F0 3E 0E 00 21 <inst> <idx> <val> F7` (bank 0, sound, channel, status on), sound parameters with `F0 3E 0E 00 20 <part> <idxH> <idxL> <val> F7`.
- The audio does not wait on the ESSI directly: DMA channel 0 moves a ring of 32 words (8 samples x 4 slots, m1 = $801f) to the ESSI, the main loop compares
  DSR0 ($ffffef) with its write pointer y:$22 and calls the sample routine $0100 for every free slot. A late sample can be made up within ~7 sample periods.
  => **the RTL DSP needs DMA** (DCR/DSR/DDR/DCO at $ffffe4-$ffffef, DOR at $fffff0-$fffff3).
- Busy cycles per sample (chip timing table, external wait states not counted), measured per call of $0100 over 0.48 s each:
  single mode (earlier) 1658; multi mode with 8 instruments 1700 mean, median 1678, 99 % 1885, single worst 2086, worst mean over 8 samples 1737.
  All 11 effect types on all parts and all 13 x 2 filter types: worst 1734 needed (filter 1 type 12 with mod delay).
  A queue with 7 samples slack needs 1734 cycles per sample = 69.4 MHz at the chip's timing. **72 MHz (1800) is enough, margin 4 %**,
  if the RTL needs no more cycles than the chip (the Virus code: 95.6-98.2 %). To be checked with the RTL in step 3.
- (An earlier measurement over 1.6 ms windows showed up to 1985; that was an artefact of window boundaries against the emulator's DSP thread.)
- The emulator reports reads from unmapped DSP addresses ($f9e28x, $fab10x) in multi mode; it returns 0 there. Not investigated.

### The 68331 (done)
tools/xtload/xt68k.cpp (hooks: patches/mc68k.patch, Musashi instruction hook + memory access and interrupt acknowledge hooks) runs boot, notes, controllers,
program changes, SysEx requests and multi mode (44 M instructions) and writes out/xt/t_68k.txt.
- Clock: SYNCR $d300 = 20.97 MHz (32768 Hz crystal). Code runs from ROM $100100-$11eb16 (6137 different instructions seen) and a little from RAM.
- Instructions: nearly all plain 68000. Beyond it: **TBLU/TBLS** (CPU32 table lookup, `$f8xx`, ~23 K executions: Musashi in gearmulator has it, its
  disassembler prints "4gen"), **EXTB.L**, **TST.L An**, **scaled index** (`(d8,An,Xn.l*4)`, `(d,PC,Dn.w*2)`) and index modes with 16 bit displacement
  (full extension format, no memory indirection seen). No MOVEC/VBR, no 32 bit MUL/DIV, no LINK/RTD/LPSTOP/BKPT in this run; MOVEP, MOVEM, DIVU/DIVS.W, ABCD-free.
- Address map as in xtUc.cpp: RAM $0-$1ffff, ROM/flash $100000-$13ffff (Am29F010 x 2, sector erase/program), peripherals at $fff000 (mask $fffff):
  - HDI08 A (DSP) at $fe000-$fe007: ICR, CVR (host commands), ISR (polled, 250 K reads), TX/RX as long word at $fe004 and bytes $fe005-7.
    HDI08 B/C ($fc000, $fd000: voice expansion) are written (150 K each) and read once; without expansion they read 0 and ignore writes.
  - SIM: SYNCR, SYPCR, chip selects (only written, can be ignored), port E/F (port F data written 552 times; no PIT).
  - GPT: OC1 (vector $34) and OC2 (vector $35, TOC2 re-armed each time), level 3; TFLG1/TMSK1, port GP.
  - QSM: SCI = MIDI (vector $10, level 4; SCCR1 LSB toggled for the TX interrupt, SCSR+SCDR read as long word), QSPI polled (no interrupt) for the front panel PIC:
    transmit RAM $ffd20-$ffd3f (LCD and LEDs), receive RAM $ffd00-$ffd1f (encoders, buttons, volume), command RAM once.
  - Interrupts seen: level 3 $34 (880), level 3 $35 (1447), level 4 $10 (1206). All vectored by the peripheral, no autovectors.
- Choice of CPU core: no free core does CPU32 (TG68K has the 68020 modes but no TBL and is VHDL, which Verilator cannot run next to Musashi;
  fx68k is a cycle exact 68000 only). **Decision: an own SystemVerilog core** (`rtl/cpu32`): 68000 instruction set plus the CPU32 additions above
  (TBL, EXTB, scaled/full-format index, TST An, and for safety the other CPU32 instructions), checked instruction by instruction against Musashi like the DSP.
  It needs no cycle accuracy: the firmware's timing comes from the GPT, the QSPI and the DSP. Licence: GPL 3 like the rest.

### DSP alone (done)
`sim/run_mw_dsp.sh [seconds]` (needs the recording of tools/xtload/xtdsp, made if missing): rtl/mw/mw_dsp.sv (core with `MW_MAP`, rtl/mw/mw_dsp_mem.sv,
dsp56303_periph with `MW`) replays the host port traffic of gearmulator and compares the four ESSI words of every frame (tools/cmp4.py) and the words sent back.
- New in the RTL: DMA (the three-dimensional request-triggered word mode the firmware uses: ch0/1 X ring -> TX0/TX1, ch2 RX -> Y ring), host commands as in-band
  FIFO entries (bit 25, taken before the words behind them, as the 68331 waits for them), ESSI TX1 and the "transmit enabled -> one slot at once" of gearmulator,
  INSERT (was missing in the core), the Microwave memory map: shared X/Y from $20000, 128K words of RAM at $20000-$27fff and $80000-$97fff (wrong: waves go up to $3ffff, see "Eight wavetable banks").
- The DSP tests its RAM at boot (4 windows: $20000-$5ffff, $80000-$9ffff, $400000-$400fff, pseudo random pattern $789123 + n * $10305, result x:$12 sent to the
  68331 by host command $86). Afterwards it uses only the RAM above, but reads test pattern words in multi mode. mw_dsp_mem answers the rest of the windows with
  the pattern, so the test passes and the emulator's values come back. Everything else reads 0 as in gearmulator.
- Exact replay: events are keyed to the number of calls of the sample routine $0100 and the instructions since (outside of interrupts and the wait loop);
  the test bench holds the core (dbg_hold) at that instruction until the interrupt is taken. Messages are handled in the wait loop ($06ab), so the number of times
  through it and the place of words arriving in it are steered too (reads of DMA DSR0 are replaced, dbg_dsr0_ovr).
- Result (single mode, boot, chord, filter sweep, program changes, 4.2 s): all 78905 host events at their place, the 170 words back identical,
  **162409 frames BIT-IDENTICAL** (62598 not silent). Where the steering ends the wait loop by force but the DMA has not moved on, the core is held at the
  check, otherwise it overwrites the slot that is being sent.
- Virus regression with the changed rtl/dsp: run_cosim 40M instructions 0 errors, run_core bit-identical, run_files all correct.

### CPU alone (done, continuing)
rtl/cpu32/cpu32.sv + cpu32_exec.svh, own core. `sim/run_mw_cpu.sh [instructions] [seconds]`: gearmulator (Musashi) and the RTL core in lockstep in one program
(sim/mw_cpu/mwcpu.cpp), registers compared at every instruction, every data access compared, interrupts given where Musashi took them.
- Musashi details that matter: MOVE.L and MOVEM.L to -(An) write the low word first, then the high word (two word accesses); interrupt: vector read before the
  frame, other exceptions after; 68020 frames (format 0 / 2); TBL with Musashi's flag bugs; LPSTOP is an illegal instruction there.
- **60 M instructions identical** (35.5 M data accesses, 4448 interrupts; boot, notes, controllers, program changes, SysEx, multi mode). 9.8 clocks per
  instruction without wait states (7.4 MIPS at 72 MHz).

### Whole core and MiSTer
- rtl/mw/mw_core.sv: cpu32, 64 KB RAM (the firmware uses $0-$ffff and a few bytes at $10000 at boot, for code that reprograms the chip selects),
  ROM port (16 bit words), mw_uc_periph (SIM, GPT, QSM after gearmulator's models, interrupts level sensitive), mw_pic (front panel controller on
  the QSPI: LCD 2 x 40, LEDs, buttons and encoders), mw_hdi (the 68331 side of the HI08 with the DSP bootstrap: length, address, program) and mw_dsp.
  The DSP is reset by port QS bit 3; as input it reads 1 (gearmulator: "DSP booted").
- DSP to 68331: no FIFO, a word that was not taken is replaced by the next one (as gearmulator's HOTX); otherwise the 68331 reads stale echoes of the
  DSP's loader and reports "DSP RAM Error 1,2,3".
- `sim/run_mw_sys.sh <seconds> [out.wav] ["t:90,3c,64 ..."]`: the whole core in Verilator. Boots like the emulator (LCD: "Checking XT", version,
  "10 Voices ~~~", "Init Multi V1.0"), a MIDI note sounds as in gearmulator (same pitch, level within 2 % over the first second). Not bit-identical:
  the timing between the processors differs.
- MiSTer top MicrowaveXT.sv (`PROJ=MicrowaveXT ./build.sh`): ROM image (the two flash halves interleaved) in DDR3, read through a
  direct mapped 8 KB cache (rtl/mw/mw_rom.sv, test sim/mw_rom), LCD screen (rtl/mw/mw_video.sv), MIDI in and out on the UART, audio 40 kHz through
  interp8 (now with a parameter for the rate).
- Size: the first CPU32 had 17.9 K ALMs (loops of the shift function, register file written from everywhere). Shifts now one bit per clock, the
  register file has two write ports: about 7 K ALMs, still identical with Musashi for 60 M instructions. Whole core 29.9 K ALMs (71 %).
  Block RAM was 617 of 553: 68331 RAM 64 KB, ROM cache 8 KB, MiSTer options DISABLE_ADAPTIVE/YC/ALSA, wave memory 8 bit + flag (the DSP test
  replay is still bit-identical with it) -> 490. The fitter still fails on single LAB inputs; trying seeds and aggressive routability.
- Timing met at 72 MHz (seed 1, 30.1 K ALMs, 490 M10K): the CPU32 steps on every second clock (multicycle paths in MicrowaveXT.sdc), the screen
  counts characters instead of dividing, DMA register writes reach the DMA one clock later. releases/MicrowaveXT_20261230.rbf.
- **HARDWARE TEST 2026-12-30: plays** (core in _Other, boot.rom in games/MicrowaveXT, MIDI from a USB keyboard through MidiLink; user confirmed sound).
- Open: buttons and encoders (mw_pic has the inputs), saving to flash (Am29F010 commands), MIDI out not tried, multi/single mode choice in the OSD,
  the whole-core simulation with the half rate CPU not rerun yet.
- CPU32 at the full 72 MHz again: operand of the effective address registered (state ST_OPV), condition registered, register file writes one clock
  later, TBL in three steps: 89 MHz alone, lockstep 60 M identical. The memory bus of mw_core needs one clock less per access. About 3.1-3.9 M
  instructions per second in the whole core (gearmulator's 68331: about 4.4 M by Musashi's 68020 timing); after the boot the firmware no longer reaches
  its wait-for-tick loops in the core (in gearmulator's profile they are the hottest code, so the core's CPU is still slower than the emulated one - wrong, see the last entries: these loops belong to the boot). Timing met with seed 4.
- Sound selection: rtl/mw/mw_prog.sv (bank select CC 32 + program change, mode dump for single / multi from the OSD, sent once 4 s after the start),
  rtl/mw/mw_midi_merge.sv puts these between whole messages of the MIDI input, at MIDI speed, running status sent again (test sim/mw_merge).
  The firmware changes sounds by program change only in single mode (tools/xtload/xtprog.cpp); CC 32 selects bank A / B.
- tools/Native Instruments/make_mw_nckk.py: Komplete Kontrol template from the Virus one, controller numbers from gearmulator's list (the firmware updates the DSP
  for each of them; whether each one does what its name says is not checked).
- Knob modes (OSD "Knobs": direct, no jump, relative 1/127, 65/63) with rtl/knob.sv of the Virus core: rtl/mw/mw_knobs.sv keeps the edit buffer
  (single dump `F0 3E 0E 00 00 20 00 F7`, requested 5 s after the start and 100 ms after each program change / bank select that reaches the firmware;
  the answer is taken out of the MIDI output), controller -> parameter table rtl/mw/mw_cc_tab.svh from tools/gen/gen_mw_cc.py (gearmulator's list).
  rtl/mw/mw_midi.sv: the whole MIDI path; sim/mw_sys now simulates it too (top.sv; SINGLE=1 KNOB=n FWLOG=1). Test: cutoff 127 from the dump, knob
  40 46 50 7f 00 40 -> 7f 7f 7f 7f 00 40. Timing met with seeds 1, 3, 4.
- CPU32 three clocks shorter in many instructions: no state ST_OPV any more (a register operand is taken in the step itself, a memory operand when the
  bus delivers it), register direct needs no address step, the opcode goes straight into IR. Lockstep 60 M identical, 8.84 clocks per instruction.
  Timing met with seeds 1-4 (core clock setup slack 0.44-0.69 ns), 32.7 K ALMs, 492 M10K. Not tried on hardware yet.
- sim/mw_sys reads the firmware through mw_rom and a DDR3 model (DDRLAT=clocks, default 16), prints where the CPU's clocks go, and PROF=seconds
  profiles instructions and states from then on. With 4 notes: 4.25 M instructions per second (DDRLAT=30: 4.23 M), cache misses 0.3 %, but still
  no time in the wait-for-tick loops (they belong to the boot, see below). 57 % of the clocks are bus accesses (ROM hits 32 %, RAM 11 %): the next gain is a faster ROM hit or prefetch.
- Instruction buffer in mw_rom: the current 8 byte line and the next one, fetched ahead from the cache; a word or long in it is acknowledged in one
  clock, a long within one cache line needs one access instead of two. Test: `sim/run_mw_rom.sh` (0 errors in 1.2 M reads). Whole core, 4 notes:
  4.14 -> 4.99 M instructions per second. Timing met with seeds 1-3 (core clock setup slack 0.42 / 0.97 / 0.54 ns; seed 3 has the best worst case),
  32.9 K ALMs, 492 M10K. Not tried on hardware yet.
- **The CPU has plenty of time.** The loops counted as "waiting for the tick" ($1004b0, $105abc) are only used while booting. Afterwards the firmware
  runs the main loop $10051c, which polls the MIDI queue ($2b00) without pause. Empty passes (about 107 instructions) are 79 % of all instructions,
  the same with 0, 4 and 10 held notes (simulated; streams of controllers and multi mode with many parts not measured).
  A larger cache or a faster CPU is therefore not needed for held notes.
- sim/run_mw_sys.sh compiles in parallel and with a profile (about 3 times faster in total); it prints main loop passes per second, PROF=s also the
  hottest addresses, PCDUMP=file all of them. OBJ=dir for several versions side by side.
- The version with the instruction buffer runs on hardware (2026-12-30: boots, display, single mode; program changes seen by the user).
- Edit buffer requests only when the knob mode is not "direct" (the original firmware shows "[Dumping Sound ...]" for each, which stays visible in the
  other modes on purpose), and once when "direct" is left. Tests: `sim/run_mw_midi.sh` (70 s), whole core with a program change in modes 0 and 1.
  Timing met with seeds 1-3, seed 1 best (setup slack 0.44 ns). This change is not tried on hardware yet.
- Screen: LCD at the top (y 20..82), LEDs below, no MIDI lamp any more, waveform and spectrum as in the Virus core: shared layer rtl/scope_view.sv
  (parameter FS40K selects the frequency columns for 40 kHz, table from tools/gen/gen_scope.py). `sim/run_video.sh` now also plays 1 kHz / 4 kHz and
  checks the columns; the Virus picture is identical to before. 34.5 K ALMs (82 %), 515 M10K (93 %), timing met with seeds 1-3 (seed 1: setup
  slack 0.29 ns). Not tried on hardware yet.

### Saving sounds
- What the firmware does (tools/xtload/xtflash.cpp, gearmulator with the access hook): the sounds are in a file system in the last three 32 KB sectors,
  $128000-$13ffff. A single dump for a bank place (`F0 3E 0E 00 10 <bank> <prog> ...`) programs about 96 words; after about 50 of them all three sectors are
  erased and rewritten. No flash access at boot, for program changes or controllers. The routines run from RAM ($200-$2c4, original at $100540): commands as words
  AAAA -> $10AAAA, 5555 -> $105554, A0A0 / 8080 / 3030, then polling of bits 15 and 7. A place must be blank (FFFF) before it is programmed.
- rtl/mw/mw_flash.sv carries the commands out in DDR3 (memory port of mw_rom, which drops the cache line and the instruction buffer); the CPU waits, at most
  0.23 ms for a sector. Outside the file system changes work but are not kept. Sound file: 193 blocks, block 0 = "MWXT FLASH 1", the rest the 96 KB;
  loaded with the synthesizer in reset, header of a new file written last, changed blocks written a second after the last change and read back.
- rtl/mw/mw_save.sv: "Save sound" = request the edit buffer, send it back as a dump for its place. The place is read from the LCD text
  "[Dumping Sound A005]" (counted from 0), as the core does not know the program after the start. Given up if a program change gets in between.
- Tests: `sim/run_mw_flash.sh` (model, random commands, SD errors, wrong files; 4 seeds). Whole core with the firmware: `SAV=file SAVE=3.0 sim/run_mw_sys.sh 4.9 x.wav
  "1.8:f0,3e,0e,00,17,00,f7 2.3:c0,05 2.7:b0,32,63"`: sound A006 with cutoff 99 is saved (1 block), gearmulator reads it from the file (xtflash with image_in).
- Restart in the core with the saved file: A006 "NotchSyncArp WMF" dumps cutoff 99, nothing written. 35.5 K ALMs (85 %), 517 M10K (93 %), timing met with
  seeds 1-3 (seed 1: setup slack 0.31 ns). Not tried on hardware yet.

### Format of the sound memory (tools/mister/microwave_export.sh)
- $128000: 256 sounds of 188 bytes, then 128 multis of 136 bytes ($133c00), 32 x 128 bytes ($138000), 250 x 64 bytes ($139000), global data ($13ce80).
  Addresses and sizes: tables $1146e8, $114728. $13d000-$13fff8: list of changes, each: offset of the next one (word, from $13d000; FFFF = end), kind (byte: 0-4 =
  whole item, 8-12 = single bytes), number (byte), then the item, or a count (word) and pairs of position and value. Applied in order ($112bd8).
- A sound is 256 bit fields, most significant bit first, all bits inverted. Field widths: $114b48, or $114c48 if the first field is 0 (older format, converted
  when read, $113084). The script takes the widths from the firmware files, it contains no data of the firmware.
- Test: tools/xtload/xtdump.cpp lets the firmware store random sounds and dump all 256, xtdump_check.py compares: 16 images equal byte for byte, among them
  reorganised ones, one with 256 sounds in the old format, and a collection played back with 0.161 s between the dumps (all 256 stored).
- Waldorf's collections: type 0 (some 1), bank A, bank B, then multis, waves; 0.04 to 0.25 s between the dumps; single sounds for the edit buffer (20 00).

### Demo song
- In the firmware ($119278 start, $1192f8 player, event list $118600: delta time and MIDI messages, FF + text = display). Demo mode: hold Play, press Power
  ($1071e4 toggles $3c24; found with tools/xtload/xtdemo.cpp, which tries all pairs of buttons). The song starts when multi 003 is reached with the big dial
  (encoder 4) in multi mode. Power stops it, Play + Power leaves the demo mode (back in single mode, A001). Flash not touched.
- The dial is accelerated ($1005f2: sum of the last movements) and ignored while the song plays; the display follows up to 0.9 s later.
- rtl/mw/mw_demo.sv does this with the buttons and the dial of mw_pic and reads the display. Test: `sim/run_mw_demo.sh`, with the firmware
  `DEMO="2.3 7.5" sim/run_mw_sys.sh 9.6 x.wav "1.8:f0,3e,0e,00,17,00,f7"`.
- Whole core with the firmware: song starts 2.6 s after switching on, stops 0.2 s after switching off, nothing written to the sound file. 35.5 K ALMs (85 %), 517 M10K,
  timing met with seeds 1 (0.37 ns) and 3; seed 2 failed by 0.009 ns in the HDMI clock of the MiSTer framework. Not tried on hardware yet.
- Umlauts in the credits (Müller, Düren, Fornoff, Hüttner) are HD44780 codes ($f5 = ü): rtl/mw/lcd_font_256.svh has all 256 characters (tools/gen/gen_lcd.py).
  The first build (2026-12-30) showed no normal text on the hardware: the table was in two initial blocks, Quartus uses only one per memory and sets the rest to 0; the simulation
  runs both. build.sh now refuses memories with missing contents. Second build: 35.5 K ALMs, 518 M10K, timing met with seeds 1-3 (seed 2: 0.37 ns); on the MiSTer as MicrowaveXT_20261231, user content 2026-12-31.

### Selecting multis with the keys
- Program changes select multis only if the global parameter 5 (program change mode) is not 0 (`F0 3E 0E 00 24 05 01 F7`; the factory setting is 0), and then on every channel.
  Multi recall (`41`) does nothing. So the program keys turn the big dial (encoder 4) in multi mode instead, in rtl/mw/mw_demo.sv: relative to the multi on the display, no setting changed.
  In gearmulator the number followed exactly for steps of 1 and 10, 0.06 to 0.5 s apart (no acceleration there). Steps wait until the dial was read, so none gets lost.
- Whole core with the firmware: `MULTI=1.8 STEPS="2.5:1 2.9:1 3.05:1 3.5:10 3.9:-1 4.3:-10" sim/run_mw_sys.sh 4.8`: 002 003 005 015 014 004; single mode as before. Not tried on hardware yet.

### Front panel on the keyboard
- rtl/mw/mw_panel.sv: Shift = button 0 (Play/Shift), F1-F5 = 1-5, U = 5, dials 0-3 and the big dial (4, through mw_demo). LED 0 = MIDI (green on the original), found with tools/xtload/xtpanel.cpp,
  which operates the panel in gearmulator and prints display and LEDs.
- Shift + Store: dial 3 (the fourth) chooses the place, dial 1 or the big dial what is stored (Sound, All Edits); Shift + Store confirms. Whole core: stored in A107, on the card 0.9 s later, still there after a restart with this sound file.
- Three buttons of the XT that gearmulator does not have, found by inverting bits (xtpanel x<word>:<mask>); sent as 1 when pressed: word 12 bit 6 Glide (LED 11), bit 7 Filter Amplifier
  (LEDs 12, 16, 17, 18 in turn: what the envelope dials at the addresses $58-$5F edit), word 13 bit 4 Osc 2 Sync (LED 4). Page LEDs: 1-3, 8, 9, 10. LEDs 7 and 15 are always on.
- Menu of Shift + Utility: dump sound, all sounds, all multis, waves, global, everything, controller data, system, Reorganize Memory, Randomize, Init Sound. The big dial scrolls, Shift + Utility confirms.
  A program change closes it, therefore the program keys turn the dial there (recognised by the first characters of the display).
- Tests: sim/run_mw_panel.sh, whole core: KEYS (PS/2 codes) for sim/run_mw_sys.sh.
- Installed 2026-12-31: seed 1, slack 0.160 ns, 35,850 ALMs (86 %), 520 M10K, 52 DSP. Level meter seen on hardware (screenshots of the demo song), Randomizer by the keys tested on hardware (user).

### Tried and left out: smaller memories for spectrum and audio filter (2026-12-31)
All variants are bit-identical to the released modules (old and new in lockstep, 60 M clocks, both sample rates, also with irregular strobes). Microwave, setup slack of the core clock:

| Variant | Timing met | Core clock | ALMs | M10K |
|---|---|---|---|---|
| released | 2 of 3 seeds (the failure: HDMI clock) | 0.38 to 0.64 ns | 35.8-36.0 K | 520 |
| sine table of the spectrum halved (second half by rotation), multiplier inputs of interp8 held between the phases | 4 of 4 | 0.12 to 0.22 ns | 36.1-36.4 K | 518 |
| the same, and history of interp8 in MLABs | 1 of 7 | -0.49 to 0.04 ns | 36.0-36.4 K | 516 |

- The slowest paths of the failed builds that were examined are in the DSP core, not in the changed modules: the design gets harder to place. The Virus meets the timing with all of them.
- Block RAM is not short (33 free), margin and logic of the Microwave are. If it gets short: halve the sine table first, keep the history of interp8 in M10K.

### Less logic and more timing margin, both cores (2027-01-01)
Simulated and built only, not tried on hardware yet. Three rounds of builds, each on top of the one before; setup slack in ns, worst corner:

| Build | 1: core | 1: HDMI | 2: core | 2: HDMI | 3: core | 3: HDMI |
|---|---|---|---|---|---|---|
| Microwave seed 1 | 0.054 | **-0.111** | 0.858 | **-0.254** | 0.996 | 0.264 |
| Microwave seed 3 | **-0.467** | 0.197 | 0.827 | 0.189 | 0.657 | **-0.108** |
| Microwave seed 4 | 0.186 | 0.393 | 0.795 | 0.310 | 1.035 | 0.199 |
| Microwave seed 5 | 0.225 | 0.096 | 0.687 | **-0.065** | 1.137 | 0.200 |
| Virus seed 1 | 0.987 | 0.676 | 0.886 | 0.448 | 0.191 | 0.495 |
| Virus seed 2 | 0.748 | 0.747 | 0.607 | 0.480 | 0.685 | 0.453 |

Size: Microwave 35,850 -> about 33,200 ALMs (86 -> 79 %), 522 M10K; Virus 25,500 -> about 24,250 (61 -> 58 %), 523 M10K.
1. Knob values (`mw_knobs.sv`) and spectrum bars (`spectrum.sv`) in block RAM, CHK2 of the CPU32 in three steps. Old and new in lockstep: no lasting
   differences, one tie (dump and controller write the same value in the same clock: the new version takes the fresher one). CHK2/CMP2: `sim/run_mw_chk2.sh`.
2. DSP: words are predecoded in front of the F2 register, not behind it. Before, program RAM register -> predecode -> queue bypass -> decode was the slowest
   path of all Microwave builds. Same clocks; `run_mw_dsp.sh` bit-identical, `run_cosim.sh` 2 M instructions without errors.
3. No shift register recognition for the HDMI shadow mask (.qsf): its delay line was in a block RAM far away from the OSD (3.8 of 6.7 ns in one wire) and
   was the failing path of round 2. The path is gone. What is left are paths inside the framework: a counter of the scaler (`ascal.o_vcpt_pre3`, the failure
   of seed 3) and the sync delay of the OSD, which is now in a block RAM instead (-> `csync.h_cnt`, 0.2 ns).
The core clock is not the limit any more. The HDMI clock still is: differences of 0.2 - 0.4 ns between seeds are larger than its margin.

### Eight wavetable banks, effects memory in DDR3 (2027-01-01; fixes a bug of v1.0)
**Bug in v1.0:** the core had memory only for wavetable banks 0 and 1 ($20000-$27fff). After a mode dump (`F0 3E 0E 00 17 00 F7`, mw_prog.sv sends it 4 s after the
start) the firmware loads the table of every new sound into the next of 8 banks ($20000 + n * $4000); multis use them as well. Writes to banks 2-7 were ignored and
reads gave the test pattern, a ramp. Not noticed because without the mode dump (and so in all earlier replays) only bank 0 is used. Replay `PROGS=1 xtdsp` (mode dump,
4 program changes): v1.0 differs from 2.62 s on, the first note with bank 2.
- Waves: 128K x 9 bits of block RAM (mw_dsp_mem.sv). Effects: DDR3 at $30100000, two words per 64 bits, through mw_fx_mem.sv: 16 lines of 8 words, fully associative,
  one step of the read pointer fetched ahead (below), writes through a FIFO of 32. A hit costs one clock more than block RAM. mw_ddr_mux.sv shares the port with mw_rom.
- Why this way round (tools/xtload/xtfx.cpp): effects 2 to 6 reads and up to 6 writes per sample, nearly all next to an address of the sample before; waves at least 161
  reads per sample. A direct mapped cache would miss all the time (delay lines on the same index). 8 lines are too few for effects 32-34, with 16 nearly nothing waits
  except effect 34 in single mode (0.3 per sample).
- Tests: `sim/run_mw_fx.sh` (against a plain memory, 12 seeds), `sim/run_mw_dsp.sh` has a DDR3 model with random delays. Bit-identical: the standard run (162435 frames),
  `PROGS=1` (122371), `FX=1` (effects 32, 33, 34, 6 with notes, 130307). Recordings: `PROGS=1 xtdsp lower upper prefix`, then `sim/run_mw_dsp.sh 3.2 prefix`.
- First version (b920651) fetched only the neighbour line. Multi mode, 8 parts with 8 effects, all delay times set to 127: the pointers glide by up to 18 words per
  sample, every read missed, up to 120 clocks of waiting per sample on average (budget: about 60), the DSP was late twice (16 samples each, a click). With an ideal memory
  the same replay was identical. Now the last 8 read addresses are remembered, the nearest one (within 64 words) gives the step, the line one step ahead (and 2 words
  further) is fetched; lines read since the last round are passed over once when replacing. Recorded accesses: 109 -> 10.5 clocks per sample in the worst phase, 8 as
  before in steady state. Bit-identical: standard, `PROGS=1`, `FX=1`, `MULTI=1` (9.6 s, 389536 frames, about 25 minutes).
- Fast check with real addresses: `MULTI=1 FXLOG=334000 xtdsp lower upper prefix`, then `sim/run_mw_fx.sh 24 prefix_fx.bin`.
- Builds, setup slack HDMI / core in ns: seed 1 0.074/0.615, 3 0.286/0.786, 4 0.331/1.153, 5 0.606/0.722; about 33300 ALMs (80 %), 349 M10K (v1.0: 520).
- On the MiSTer: b920651 seed 1 played the demo song without dropouts, also with the OSD open. Seed 5 of the final version: sounds are right (reported by user); released as v1.1
  (the Virus core in it is the one of v1.0, the smaller and faster Virus builds since then were not tried on hardware).

### Wavetable view of the Microwave (2027-01-01; both versions ran on the MiSTer, screenshots of the second in the demo song)
Right half of the scope area (rtl/mw/mw_table_view.sv); waveform (288 points, 1:1) and spectrum (96 x 3 pixels) in the left half (`HALF` of scope_view, Virus unchanged).
Mesh of waves 0-60 of a bank with hidden lines removed, waves of the sounding voices on top (wave 1 cyan, wave 2 orange); 61-63 are the fixed basic waves, drawn only when played.
- Where the DSP program keeps things: the sample routine ($0121, 10 voices) reads 8 samples of a wave, the result goes to Y $0c + 2 * voice + oscillator; the last wave address before that
  store tells bank and wave. Level of voice n: X $134 + 4 n, $800000 = silent, upwards. Silent voices keep reading waves, so the level is needed (shown above 1/512).
- mw_dsp_mem only registers these accesses for the picture, the DSP does not wait. Own copy of the waves (64K x 7 bits), two picture buffers of 280 x 329 x 3 bits that change places
  at the end of a frame.
- Layout by mode (OSD *Mode* or demo song): single one large picture (bank of the newest note or the table just loaded), multi always two. The first version changed between one
  and two with the voices (restless) and chose the banks by number of voices: in the demo song it sat on two banks with motionless waves, from 10 to 100 s no moving wave was visible
  (18 % of the frames with movement in the whole song). Now a bank with moving waves goes first, others only follow after 2 s of silence: 98.6 %, 17 changes in the song.
- Brightness of a played wave in three steps by the level of the voice (1/16, 1/64, 1/512), so picture buffers of 3 bits.
- Tests: `sim/run_mw_table.sh` (recordings of tools/xtload/xtwave; 45 pictures equal to ones painted independently from back to front; drawing takes 250,000 of 1,201,000 clocks),
  `sim/run_video.sh`. DSP alone with `PROGS=1`: bit-identical, reported waves and sounding voices equal to the emulator's at all 583 compared samples. The whole-core simulation was not repeated.
- Builds, setup slack HDMI / core in ns: seed 1 0.336/0.871, 3 0.406/0.773, 4 **-0.149**/0.845, 5 0.334/0.916; about 34,050 ALMs (81 %), 450 M10K.
- Improved version: `tb <recording> choice 1 1` (sim/mw_table) plays the choice of the banks alone, a whole song in seconds. 107 pictures equal to the painted ones. The brightness steps in
  mw_dsp_mem were not compared with the emulator again (same place as the sounding flag). Builds, HDMI / core: seed 1 **hold -0.049**, 3 0.144/0.876, 4 0.231/0.651, 5 0.073/0.854; 475 M10K (86 %).

### Filters of the Virus as a curve over the spectrum: where the values are (2027-01-01)
Chosen layout: waveform and spectrum stay at full width, the response of the filters of one voice on top of the dimmed spectrum (cyan = filter 1, orange = filter 2, dotted lines = cutoffs).
Tool: `tools/vatrace/vasnap.cpp` (events in, memory copies, every filter calculation with its voice, who reads/writes an address; build: target vasnap in ref/gearmulator/temp/interp).
- The program calculates complete second order filters, per voice and for both filters (subroutine $27c79, one pass after the other into the same buffer): X $620-$624 = b2, b1, b0 (1:2:1 etc.), a1, a2;
  H = 2 (b0 + b1/z + b2/z^2) / (1 - 2 (a1/z + a2/z^2)) at 46875 Hz. $622 is written last. First pass after the write of $2ddcc = filter 1, second = filter 2. $2ddcc = address of the voice's state
  ($2f919 + $35 * n). Resonance gain and balance are already in b.
- y $2ddc6 / $2ddc7 = cutoff after all modulation, $2ddc8 / $2ddc9 resonance, $2ddcb = mix m of filter 1: serial (m = 0) F1 * F2; Ser 6 F1^2 * F2 (filter 1 is used twice); parallel 2 m F1 + F2;
  split (0.707 F1 and F2): each filter has its own oscillator, two curves.
  Balance in the serial routings: m > 0 F1 * F2 + 0.707 m F1, m < 0 F2 * (|m| + (1 - |m|) F1). Ser 6: F1^2 * g, g = y $2ddca at the moment $2ddcc is written (gain 1 is used for the first stage).
- Routing: pointers to the filter routines, X $58c / $58e for the single sound, $25a64 / $25a66 + $188 * part: 27d3c = filter 1 twice (else 27d09, 27d08 in parallel, 2b607 in split);
  27d68 serial, 27da4 parallel, 2b623 split. Look at the address, not only at the value: a chance match in the audio data stuck because 27d08 was not known.
- New note of a voice: X $2f90b + $35 * n is written exactly once. Cutoff to column of the spectrum: value * 0.0798 - 36 (30 Hz - 20 kHz on 576 columns).
- 90 random settings (type, routing, balance, cutoff, resonance) against the emulator's audio: median 0.07 dB, 90 % below 0.13 dB.
- Measured against the emulator's audio (saw at 32.7 Hz, 359 harmonics, filter / open filter): LP 0.8, HP 0.02, BP 0.06, BS 0.16 dB deviation; serial LP+HP 0.45, Ser 6 LP+HP 0.27, parallel LP+HP 0.08,
  LP+LP 0.3, with balance 0.4-0.55 dB. Two low-passes in series only comparable down to about -50 dB (the harmonics are below the noise floor there). Without saturation.
- Envelope, both LFO amounts (CC 88, 89) and knob are in the values, separately for each voice (three notes 0.2 s apart: three sweeps).

### Filter curve of the Virus (2027-01-01; seed 2 runs on the MiSTer, screenshots of the demo song)
rtl/filter_view.sv listens to the stores and loads of the DSP (registered copies out of dsp_mem) and draws over the dimmed spectrum; drawing and choice only, the sound is not touched.
- Floating point unit (18 bit mantissa, one multiplier) with a program of 130 instructions made by tools/gen/gen_filter.py: sine and cosine by series, N/D of both filters as complex numbers,
  the combination by routing, logarithms. Up to 321 k of 1.2 M clocks per picture, one picture buffer of 576 x 10 bits per curve, finished before the beam comes to the spectrum.
- Which voice: single mode the newest note; multi mode and demo song one voice to its end or for 4 s, then the newest (always the newest: 10 changes per second in the demo song, this rule 2-3). Last curve darker when nothing sounds.
- Tests: `sim/run_filter.sh file.cf ...` (circuit against double precision, 92 settings within 0.8 lines of 0.75 dB; columns on the steep walls of notches are left out),
  `sim/run_filter_core.sh` + sim/filter/core_tb.cpp (whole core: 8 settings, all 18 values bit-identical; demo song to 5.9 s: 52565 calculations, all of them also in the emulator; its first 6 s only have serial routing).
  run_cosim, run_core, run_files, run_video OK.
- Builds (HDMI / core ns): seed 1 0.260/0.429, 2 0.557/0.774, 3 0.315/0.625, 4 0.556/0.698; 25,650 ALMs (61 %), 525 M10K (95 %), 46 DSP blocks.

### Labels for the front panel and keys (2027-01-01; Microwave seed 4 and Virus seed 1 run on the MiSTer, screenshots of the demo songs)
rtl/label_view.sv, both cores: text layer in cells of 8 x 14 pixels (large, because thin lines flicker at 15 kHz interlaced), always visible. Texts, styles and font are made by tools/gen/gen_labels.py;
adding or moving a label needs only this script (and the rows in YM / YV). Microwave: LEDs are cells, too; names of F1-F5 from row 11 while Shift is held; dark in the demo song.
- Keys of the four dials are below their values: the firmware's pages have four columns of 10 characters (xtpanel). Frames of the groups: mw_video.
- Microwave: waveform and spectrum 144 instead of 160 lines (HALF in scope_view; spectrum 0.86 dB per line), wavetables 298 lines (mw_table_view: H, y0, dy, am), LCD at the left edge.
- Tests: run_video OK (both, progressive = interlaced), run_mw_table 45 pictures equal. Pictures of other states: environment variables of sim/mw_table/tb.cpp.
- The first version (120 lines) had a group "Envelope dials" (LEDs 12, 16-18, key F). Removed: there are no such dials here, the key does nothing for the sound (it still works, not documented in the README).
- Microwave builds of that version (HDMI / core ns): seed 1 0.114/0.576, 3 0.414/0.902, 4 0.515/0.522, 5 0.536/0.811; 34,000 ALMs (81 %), 463 M10K, 52 DSP blocks.
  First Virus builds failed: Quartus reads the `include of the other generate branch, too, so both text tables must be in rtl/ (run_video now searches only the folders of each project).
- Builds with the final layout (HDMI / core ns, setup): Microwave seed 1 0.253/0.627, 4 0.525/0.669, 5 0.103/1.045; seed 3 failed (hold -0.026 in the core clock, no release); 34,060 ALMs (81 %), 473 M10K.
  Virus (smallest two): seed 1 0.514/0.612, 2 0.365/0.395, 3 0.376/0.403, 4 0.086/0.689; 25,876 ALMs (62 %), 529 M10K (96 %). Chosen: Microwave seed 4, Virus seed 1.

### HDMI pixel clock: output counter 5 (2027-01-02, issue 1)
- The framework's sys/pll_cfg/pll_cfg_hdmi.v (cut down by MiSTer) writes only output counter 5 of the HDMI PLL. Quartus is free to choose: the Virus with seed 2 got counter 7 (v1.3, and an unreleased build), all others of 33 builds 5.
  Then the division stays 3 and only pixel clocks of 133.3 to 200 MHz are right (1080p yes; 720p, 1280x1024, 1440p no). Nothing of it shows in timing reports or MiSTer screenshots.
- Now: location assignment in both .qsf, and build.sh refuses a core with another counter (tested with the two bad builds). Virus seed 2 with the assignment: counter 5, 0.481/0.618 ns.
- v1.4: both cores have counter 5. Confirmed by the reporter (QMTech board, 1280x720): the Virus core works again, issue closed 2027-01-02.
