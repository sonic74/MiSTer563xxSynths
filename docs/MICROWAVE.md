# Waldorf Microwave II core: starting plan

Goal: second synth in this repository. One DSP56303, 10 voices, original software on both processors. No voice expansion (3 DSPs, does not fit).
Measured facts: NOTES.md, "Waldorf Microwave II feasibility". Firmware (not in Git): fw/mw2, *lower* chip first, the image starts with C0 DE. OS 2.33.
Reference: ref/gearmulator/source/waldi/xt/xtLib (xtUc.cpp address map and pins, xtDSP.cpp boot and host port, xtLcd.cpp, xtHardware.cpp timing), built in
ref/gearmulator/temp/xt with the interpreter. tools/xtload shows how to run it.

1. Finish the load measurement: multi mode with 8 instruments, expensive effects (chorus, flanger, delay), all filter types. Limit: 1800 cycles per sample at 72 MHz
   (1658 so far). If it is exceeded: decoder and address calculation are the slow paths, 82 MHz was missed by 5 % without changes.
2. Which 68331 parts does the software use (instructions beyond 68000, timers, serial port, chip selects)? List them with a trace, then choose a CPU core. Check its licence.
3. DSP side alone: replay the host port traffic recorded in the emulator, compare the audio bit by bit (as sim/run_core.sh does for the Virus).
4. CPU side alone: compare every instruction with the emulator (as sim/run_cosim.sh does for the DSP). RAM 128 KB, ROM 256 KB, flash for sounds.
5. Both together, then MiSTer: LCD and buttons, MIDI, saving.
DSP memory: P 4K, X 2K, Y 2K internal; external Y: wavetables $20000 (8 bit), effects $80000 (24 bit, 32K words). dsp_mem.sv is made for the Virus and needs parameters.

Shared code: move things out of the Virus files when the Microwave really needs them, not earlier. Reusable as they are: rtl/dsp, uart_rx, ddr_rom, interp8,
spectrum, waveform, knob, prog_buttons. Virus only: virus_host, virus_core, param_display, preset_loader, sound_bank (block access is general), the LCD in status_video.
Every change to rtl/dsp must pass sim/run_cosim.sh, sim/run_core.sh and sim/run_files.sh of the Virus.

## Results

### 1. Load (done)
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

### 2. The 68331 (done)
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

### 3. DSP alone (done)
`sim/run_mw_dsp.sh [seconds]` (needs the recording of tools/xtload/xtdsp, made if missing): rtl/mw/mw_dsp.sv (core with `MW_MAP`, rtl/mw/mw_dsp_mem.sv,
dsp56303_periph with `MW`) replays the host port traffic of gearmulator and compares the four ESSI words of every frame (tools/cmp4.py) and the words sent back.
- New in the RTL: DMA (the three-dimensional request-triggered word mode the firmware uses: ch0/1 X ring -> TX0/TX1, ch2 RX -> Y ring), host commands as in-band
  FIFO entries (bit 25, taken before the words behind them, as the 68331 waits for them), ESSI TX1 and the "transmit enabled -> one slot at once" of gearmulator,
  INSERT (was missing in the core), the Microwave memory map: shared X/Y from $20000, 128K words of RAM at $20000-$27fff and $80000-$97fff.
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

### 4. CPU alone (done, continuing)
rtl/cpu32/cpu32.sv + cpu32_exec.svh, own core. `sim/run_mw_cpu.sh [instructions] [seconds]`: gearmulator (Musashi) and the RTL core in lockstep in one program
(sim/mw_cpu/mwcpu.cpp), registers compared at every instruction, every data access compared, interrupts given where Musashi took them.
- Musashi details that matter: MOVE.L and MOVEM.L to -(An) write the low word first, then the high word (two word accesses); interrupt: vector read before the
  frame, other exceptions after; 68020 frames (format 0 / 2); TBL with Musashi's flag bugs; LPSTOP is an illegal instruction there.
- **60 M instructions identical** (35.5 M data accesses, 4448 interrupts; boot, notes, controllers, program changes, SysEx, multi mode). 9.8 clocks per
  instruction without wait states (7.4 MIPS at 72 MHz).

### 5. Whole core and MiSTer (first version runs on hardware)
- rtl/mw/mw_core.sv: cpu32, 64 KB RAM (the firmware uses $0-$ffff and a few bytes at $10000 at boot, for code that reprograms the chip selects),
  ROM port (16 bit words), mw_uc_periph (SIM, GPT, QSM after gearmulator's models, interrupts level sensitive), mw_pic (front panel controller on
  the QSPI: LCD 2 x 40, LEDs, buttons and encoders), mw_hdi (the 68331 side of the HI08 with the DSP bootstrap: length, address, program) and mw_dsp.
  The DSP is reset by port QS bit 3; as input it reads 1 (gearmulator: "DSP booted").
- DSP to 68331: no FIFO, a word that was not taken is replaced by the next one (as gearmulator's HOTX); otherwise the 68331 reads stale echoes of the
  DSP's loader and reports "DSP RAM Error 1,2,3".
- `sim/run_mw_sys.sh <seconds> [out.wav] ["t:90,3c,64 ..."]`: the whole core in Verilator. Boots like the emulator (LCD: "Checking XT", version,
  "10 Voices ~~~", "Init Multi V1.0"), a MIDI note sounds as in gearmulator (same pitch, level within 2 % over the first second). Not bit-identical:
  the timing between the processors differs.
- MiSTer top MicrowaveXT.sv (`PROJ=MicrowaveXT ./build.sh`): ROM image (the two flash halves interleaved, games/MicrowaveXT/boot.rom) in DDR3, read through a
  direct mapped 8 KB cache (rtl/mw/mw_rom.sv, test sim/mw_rom), LCD screen (rtl/mw/mw_video.sv), MIDI in and out on the UART, audio 40 kHz through
  interp8 (now with a parameter for the rate).
- Size: the first CPU32 had 17.9 K ALMs (loops of the shift function, register file written from everywhere). Shifts now one bit per clock, the
  register file has two write ports: about 7 K ALMs, still identical with Musashi for 60 M instructions. Whole core 29.9 K ALMs (71 %).
  Block RAM was 617 of 553: 68331 RAM 64 KB, ROM cache 8 KB, MiSTer options DISABLE_ADAPTIVE/YC/ALSA, wave memory 8 bit + flag (the DSP test
  replay is still bit-identical with it) -> 490. The fitter still fails on single LAB inputs; trying seeds and aggressive routability.
- Timing met at 72 MHz (seed 1, 30.1 K ALMs, 490 M10K): the CPU32 steps on every second clock (multicycle paths in MicrowaveXT.sdc), the screen
  counts characters instead of dividing, DMA register writes reach the DMA one clock later. releases/MicrowaveXT_20261230.rbf.
- **HARDWARE TEST 2026-12-30: plays** (core in _Other, boot.rom in games/MicrowaveXT, MIDI from a USB keyboard through MidiLink; user confirmed sound).
  The MiSTer is reachable as MiSTer.speedport.ip (root, default password).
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

### 6. Saving sounds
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

### 7. Format of the sound memory (tools/mister/microwave_export.sh)
- $128000: 256 sounds of 188 bytes, then 128 multis of 136 bytes ($133c00), 32 x 128 bytes ($138000), 250 x 64 bytes ($139000), global data ($13ce80).
  Addresses and sizes: tables $1146e8, $114728. $13d000-$13fff8: list of changes, each: offset of the next one (word, from $13d000; FFFF = end), kind (byte: 0-4 =
  whole item, 8-12 = single bytes), number (byte), then the item, or a count (word) and pairs of position and value. Applied in order ($112bd8).
- A sound is 256 bit fields, most significant bit first, all bits inverted. Field widths: $114b48, or $114c48 if the first field is 0 (older format, converted
  when read, $113084). The script takes the widths from boot.rom, it contains no data of the firmware.
- Test: tools/xtload/xtdump.cpp lets the firmware store random sounds and dump all 256, xtdump_check.py compares: 16 images equal byte for byte, among them
  reorganised ones, one with 256 sounds in the old format, and a collection played back with 0.161 s between the dumps (all 256 stored).
- Waldorf's collections: type 0 (some 1), bank A, bank B, then multis, waves; 0.04 to 0.25 s between the dumps; single sounds for the edit buffer (20 00).

### 8. Demo song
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

### 9. Selecting multis with the keys
- Program changes select multis only if the global parameter 5 (program change mode) is not 0 (`F0 3E 0E 00 24 05 01 F7`; the factory setting is 0), and then on every channel.
  Multi recall (`41`) does nothing. So the program keys turn the big dial (encoder 4) in multi mode instead, in rtl/mw/mw_demo.sv: relative to the multi on the display, no setting changed.
  In gearmulator the number followed exactly for steps of 1 and 10, 0.06 to 0.5 s apart (no acceleration there). Steps wait until the dial was read, so none gets lost.
- Whole core with the firmware: `MULTI=1.8 STEPS="2.5:1 2.9:1 3.05:1 3.5:10 3.9:-1 4.3:-10" sim/run_mw_sys.sh 4.8`: 002 003 005 015 014 004; single mode as before. Not tried on hardware yet.
