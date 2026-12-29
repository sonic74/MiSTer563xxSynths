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
