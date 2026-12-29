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
