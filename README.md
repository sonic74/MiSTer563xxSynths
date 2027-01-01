# Motorola DSP563xx based synthesizers on MiSTer

Synthesizers built around the Motorola DSP56303 as cores for the [MiSTer](https://github.com/MiSTer-devel) FPGA platform (DE10-Nano). The original firmware runs
unmodified on an FPGA implementation of the DSP, which was compared with the emulator [gearmulator](https://github.com/dsp56300/gearmulator) instruction by instruction.

| | [Access Virus A](#access-virus-a) | [Waldorf Microwave II / XT](#waldorf-microwave-ii--xt) |
|---|---|---|
| Year | 1997 | 1998 |
| Core | `VirusA` | `MicrowaveXT` |
| Firmware | OS 2.80 | OS 2.33 |
| Voices | 12 | 10 |
| DSP | Motorola DSP56303, 72 MHz | Motorola DSP56303, 72 MHz (81.92 MHz in the original) |
| Controller | 8051 family (not Motorola); its tasks are done by own logic | Motorola MC68331 (CPU32) with timers and serial ports, runs the original program |
| Sample rate | 46.875 kHz | 40 kHz |
| Logic (ALMs, of 41,910) | 25,700 (61 %) | 33,900 (81 %) |
| Block RAM (M10K, of 553) | 525 (95 %) | 475 (86 %) |
| DSP blocks (of 112) | 46 (41 %) | 52 (46 %) |

FPGA resources of the Cyclone V SE in the DE10-Nano, including the MiSTer framework.

**No SDRAM module is needed:** firmware, sounds and the effects memory of the Microwave are in the DDR3 memory of the DE10-Nano, the rest of the DSP's memory is in the FPGA.

## Before you start

### MIDI
Connect a USB MIDI keyboard, start the core and set in the OSD's system page: *UART mode* MIDI, *MidiLink* USB, 31250 baud.

**User port:** OSD *User port: MIDI in/out*, for a MIDI interface board at MiSTer's user port. MIDI in is D+ (`USER_IO[0]`), MIDI out is D- (`USER_IO[1]`), as in the Atari ST, Minimig and ao486 cores.
Without an IO board the same signals are at the DE10-Nano's Arduino header: MIDI in = SCL, MIDI out = SDA, supply 3.3 V and GND from its power header (not 5 V).
USB and the user port work at the same time. MIDI in needs an optocoupler and 3.3 V levels: **never connect a MIDI socket directly**. Switched off (default) the port is not used. Not tried on hardware yet.

### Video
OSD *Video*: 31 kHz (640x480, 60 Hz, for VGA and HDMI) or 15 kHz interlaced (640x480i, 15.7 kHz, 59.8 Hz, for TVs and 15 kHz monitors;
analog output with `vga_scaler=0`; HDMI deinterlaces). Test: `sim/run_video.sh`.

## Access Virus A
![Virus A core playing the demo song](docs/virus_demo.png)

*(screenshot from the MiSTer, playing the demo song)*

In the test pieces the output of the whole core is bit-identical to gearmulator's.

### Installation
1. Copy the core `VirusA_<date>.rbf` to `_Other/` on the SD card.
2. Put the firmware, two `.mid` files, into `games/VirusA/`. Choose them once in the OSD, one under *Firmware* and the other one under *Firmware 2nd file* (in any order); MiSTer remembers
   them and loads them at every start.
3. Optional, for saving sounds: create an empty sound bank on the MiSTer, `head -c 65536 /dev/zero > "/media/fat/games/VirusA/My sounds 1.syx"`, and the same way one for multis, e.g. `My multis 1.syx`.

### Playing
| Key | Gamepad | Function |
|---|---|---|
| left / right | left / right | previous / next program |
| up / down, page up / down | up / down | program +10 / -10 |
| B | definable | next bank |
| S | definable | save the sound |
| D | - | demo song on / off (also in the OSD) |

- Single and multi mode with 16-bit stereo output at the usual MiSTer audio outputs. Notes, controllers, pitch bend, program change; bank select is CC 32 (0 = A, 1 = B ...).
- Controllers are those of the Virus A, e.g. 40 cutoff, 42 resonance, 17 oscillator 1 shape. The display shows name and value.
- **Komplete Kontrol template:** [`Virus A.nckk`](tools/Native%20Instruments/Virus%20A.nckk) for Native Instruments keyboards, 12 pages of 8 knobs with names.
- Display, laid out like the original LCD: MIDI channel (blank: omni), bank and program (bank letter in lower case: changed and not saved), name.
  Right of it: Virus model if a sound was made for a newer one, MIDI lamp, output level. Below: waveform (left cyan, right orange) and spectrum (30 Hz - 20 kHz), in the lowest line the keys.
  Over the spectrum: the response of the two filters, calculated from the filter values of the running sound (cyan where filter 1 shapes it, orange filter 2; dotted lines: cutoffs; two curves in split routing).
  It shows the newest note, in multi mode and the demo song one voice after the other.
- Red background: wrong firmware. Dark yellow: no firmware, or the second file is missing.

**User LED** of the MiSTer:

| LED | Meaning |
|---|---|
| off | ready |
| short flashes | MIDI is received (notes, controllers, program changes, SysEx; not clock and active sensing) |
| on | a file is being loaded |

The LED does not show unsaved changes: for these, watch the bank letter on the display (lower case).

### Multi mode
OSD *Play mode: Multi*. The programs are now the 128 multis of the original (bank letter M; 0 to 23 are finished ones, most of the others are empty templates called "Multi").
Each of the 16 parts has its own sound and MIDI channel, the OSD's MIDI channel has no meaning here. Notes and controllers go to the parts on their channel; program change and
bank select (CC 32) select a new sound for these parts, if the multi allows program changes. All parts share the 12 voices. The knob modes and *Send sound* work in
single mode only. Switching the mode or the multi stops all notes; back in single mode the sound is loaded again, so save changes before.

**Editing:** choose a part with *Edit part*. The buttons and keys for programs then change this part instead of the multi: its sound, or what *Edit value* says (volume, MIDI channel, key range,
transpose, detune, on/off). The lower LCD line shows the value, the number at its right is the part. Changes by program change, bank select and SysEx parameter changes count, too. *Edit part: Off* goes back to choosing multis.
Editing and saving multis is tested in simulation only, not on hardware yet.

**Saving:** select an empty or existing multi bank (*My multi bank*, 64 KB `.syx` like the sound bank). *Save sound/multi* takes the next free place (bank letter U, behind the 128 of the original), a multi
from this bank is **overwritten**. A multi contains only bank and number of its sounds: an edited sound has to be saved in the sound bank first and then chosen for the part, and the sound bank must be selected
when the multi is loaded. The same goes for sounds from *Load sounds* files.

### Demo song
The demo song of the original firmware (almost three minutes, 16 parts). *Demo song on/off* or key D starts and stops it, another program or the end of the song stop it, too. Afterwards the
sound or multi is loaded again: **unsaved changes are lost**. MIDI input is ignored while the song plays.

### Banks
A and B: factory sounds. C to J: *Load sounds* in the OSD, `.syx` or `.mid` with up to 1024 single dumps; sounds for the Virus B, C and TI play too, but without
the parameters the Virus A does not have. U: your own sounds.

### Saving and exporting sounds
- Select a sound bank in the OSD (*My sound bank*), MiSTer remembers it. A sound bank has exactly 64 KB; other files are refused and never changed.
- *Save sound* stores the sound with all knob changes in bank U. A sound from another bank takes the next free place, a sound from bank U is **overwritten**.
  The card is written only when you save something new, and the result is read back and compared.
- **The sound bank is a SysEx file**: copy it to a computer and open it there. The dumps are padded with zeros to 512 bytes; should a program not accept this,
  use the script `tools/mister/virus_export.sh`. It writes all sounds without padding, together and one by one, as `.syx` and `.mid`. Start it from MiSTer's
  Scripts menu (copy it to `/media/fat/Scripts`) or on a computer: `virus_export.sh bank.syx folder`.

### Knobs
OSD *Knobs*: *Direct* sets the value the controller sends. *No jump*: the value follows the movement of the knob, starts from the value of the sound and still reaches
both ends; parameters with few settings use the whole knob. *Relative 1/127* and *Relative 65/63*: for controllers that send relative values.

### MIDI output
*Send sound* in the OSD sends the current sound as a SysEx single dump of the edit buffer. The core also answers dump requests (`F0 00 20 33 01 <device> 30 <bank> <program> F7`,
always with the current sound). With *MIDI out: Sound changes* every newly selected sound is sent, after bank select and program change if it was selected at the core.

### Receiving sounds and changes over MIDI (SysEx)
| Message | Effect |
|---|---|
| single dump, edit buffer (bank 0, program 40h) | plays at once, in single mode; *Save sound* stores it in the personal bank |
| single dump, edit buffer of a part (bank 0, program 0 to 15) | in multi mode: the sound of this part |
| single dump, bank A to J | replaces the sound at this place, **until the core or its firmware is loaded again**; files on the SD card are not changed. Bank U is written by *Save sound* only |
| multi dump, edit buffer / bank A | plays at once, in multi mode / replaces the multi, as above |
| parameter change, page A, B, C (`70`, `71`, `72`) | passed to the DSP; stored with *Save sound* if it is for the sound in single mode |

Tested in simulation only, not on hardware yet. Dumps with a wrong checksum are ignored. The play mode follows the last sound or multi received; the OSD option works again when it is changed.

### Limits
Not implemented: the vocoder's and other audio inputs, outputs 2 and 3, saving arpeggiator changes.

## Waldorf Microwave II / XT
![Microwave II / XT core playing the demo song](docs/microwave_demo.png)

*(screenshot from the MiSTer, playing the demo song)*

The original firmware runs on an own CPU32 core (the 68331's processor) and the DSP56303 of the Virus core, with the 68331's timers, serial port and front panel controller.
Single sounds and multis, 10 voices, no voice expansion.

### Installation
1. Copy the core `MicrowaveXT_<date>.rbf` to `_Other/` on the SD card.
2. Put the firmware (OS 2.33), the contents of the synthesizer's two flash chips as two `.bin` files of 128 KB, into `games/MicrowaveXT/`. Choose them once in the OSD, one under *Firmware* and
   the other one under *Firmware 2nd file* (in any order); MiSTer remembers them and loads them at every start. The firmware is not included.

### Playing
| Key | Gamepad | Function |
|---|---|---|
| left / right | left / right | previous / next program or multi |
| up / down, page up / down | up / down | program +10 / -10 |
| B | definable | other bank (single mode) |
| S | definable | save the sound |
| D | - | demo song on / off (also in the OSD) |

- Stereo output (the synthesizer's main output) at the usual MiSTer audio outputs. Notes, controllers, pitch bend, program change; bank select is CC 32 (0 = A, 1 = B).
- Controllers are those of the Microwave XT, e.g. 50 cutoff, 56 resonance, 57 volume.
- **Komplete Kontrol template:** [`Microwave XT.nckk`](tools/Native%20Instruments/Microwave%20XT.nckk) for Native Instruments keyboards, 13 pages of 8 knobs with names.
- OSD *Program change channel*: the MIDI channel on which keys, gamepad and OSD select programs in single mode; it should be the one the synthesizer receives on.
- Display: the original's LCD with 2 x 40 characters, written by the firmware itself, right of it the green MIDI LED and the output level. Below: the front panel with its LEDs and the keys for it (see [Front panel](#front-panel)), then waveform (left cyan, right orange) and spectrum.
  The lowest line shows the keys for programs, or messages about saving.
- Wavetable view, right half of the display: the wavetables in use as a landscape of their waves, the waves being played highlighted (oscillator 1 cyan, 2 orange), brighter when louder. One table in single mode, two in multi mode and the demo song, those with moving waves first.
- Red background: wrong firmware. Dark yellow: no firmware, or the second file is missing.

**User LED** of the MiSTer:

| LED | Meaning |
|---|---|
| off | everything stored is on the SD card |
| on | stored sounds are not on the SD card yet, or a file is being loaded |
| short flashes, or short gaps while it is on | MIDI is received (not clock and active sensing) |

- After *Save sound*, or when a sound is received for a place in bank A or B, it lights up and goes off again when the card is written, usually within a few seconds. **Wait for this before switching off.**
- If it stays on, the sounds cannot be saved: no sound file is chosen, the file is the wrong one or write protected, or the card has an error. A message on the screen says which when it happens.
  To rescue the sounds, choose a **new, empty** sound file (see below): it takes them over. An existing file replaces them with its own.
- Changes you have not stored yet, such as a turned knob, do not light it.

### Front panel
The buttons and dials of the original on the computer keyboard. The screen shows the keys with their functions and LEDs; the names of F1 to F5 change while Shift is held. The letters are those of a US keyboard; T, U and the others in use are in the same place on a German one.

| Key | Button | With Shift held |
|---|---|---|
| Shift | Play: play page, quick edit | |
| F1 | oscillators, wavetables, mixer | Store |
| F2 | filters, volume, effect, panning, glide | Recall |
| F3 | envelopes, LFOs, modulation | Compare |
| F4 | multi (in multi mode) | Undo |
| F5 or U | Utility: global settings | menu: dumps, Randomize, Init Sound |
| O | Osc 2 Sync on / off | |
| G | Glide Active on / off | |

| Dial | below the display 1 | 2 | 3 | 4 | big dial |
|---|---|---|---|---|---|
| up | 1 | 2 | 3 | 4 | 5 |
| down | Q | W | E | R | T |

- Press a button again for its next page. The four dials change the values above them; held keys repeat.
- **Randomizer:** Shift + U, turn the big dial to *Randomize* (nine steps up, key 5), then Shift + U again. The result is a changed sound that is not stored yet; run it again for another one, or keep it with *Save sound* (key S), which **replaces** the sound of this program, or store it in another place. In this menu the arrow keys turn the big dial, too.
- **Storing in another place:** Shift + F1, choose the place with dial 4 (keys 4 and R), then Shift + F1 again. This replaces the sound that was there. The big dial and the arrow keys choose between this sound and *All Edits*.
- All envelopes can be edited on the pages of F3; for the wave envelope, the big dial goes on to times and levels 3 to 8. By MIDI, the filter, amplifier and free envelopes have controllers, the wave envelope is reachable by SysEx only (parameters 125 to 140).
- *Mode* on the play page switches between sound and multi like the original; the core does not notice this, so better use *Mode* in the OSD.
- The front panel is off while the demo song plays, its labels are dark then.

### Multi mode
OSD *Mode: Multi* switches the firmware to multi mode, where each instrument of a multi has its own sound and MIDI channel. All share the 10 voices.
The keys, the gamepad and the OSD then select the 128 multis; the core turns the big dial of the original for this. Most of the factory multis are empty ones called "Init Multi".
Program changes from outside select multis only if the synthesizer's global program change mode is set to that, as in the original. To set up a multi you need an editor (SysEx); multis cannot be saved from the OSD.

### Demo song
The original firmware's demo song (2 minutes, by Holger Steinbrink), with its credits on the display. *Demo song on/off* or key D starts and stops it, another program or the end of the song stop it, too. Afterwards the
program is loaded again: **unsaved changes are lost**.

### Banks
A and B, 128 programs each: factory sounds, which you can replace with your own. There are no further banks.

### Saving and exporting sounds
- Create an empty sound file on the MiSTer, `head -c 98816 /dev/zero > "/media/fat/games/MicrowaveXT/My sounds.sav"`, and choose it once under *My sounds* in the OSD; MiSTer remembers it.
  The core fills it with the factory sounds; an empty file brings these back. Files of another size or content are not used. Without a sound file, saved sounds are lost when the core ends.
- *Save sound* stores the sound with all changes in the program it belongs to, **replacing** the sound there. Single mode only.
  The card is written only when something was stored, and the result is read back and compared. The firmware files are never changed.
- **The sound file is not SysEx** but an image of the synthesizer's sound memory. Do not pass it on, it contains Waldorf's sounds.
- To export, use the script `tools/mister/microwave_export.sh`. Start it from MiSTer's Scripts menu (copy it to `/media/fat/Scripts`) or on a computer: `microwave_export.sh "My sounds.sav" target_folder firmware_folder`.
  It needs the firmware files; in the Scripts menu it takes them from the folder of the sound file.
  It writes MIDI files like those of Waldorf's own collections to `games/MicrowaveXT/export/My sounds/`: `all sounds.mid` (banks A and B), `my sounds.mid` (those that differ from the factory sounds) and
  in `single` each of these alone. Played to a Microwave II / XT, the first two **replace the sounds in their places**; a single one goes to the edit buffer only.

### Knobs
OSD *Knobs* has the same modes as the Virus core: *Direct*, *No jump*, *Relative 1/127* and *Relative 65/63*. Except in *Direct*, the core asks the firmware for the sound after each program change;
the firmware then shows "[Dumping Sound ...]" on the display.

### MIDI output
What the firmware sends goes to MIDI out, for example its answers to an editor's dump requests. Not tried on hardware yet.

### Receiving sounds and changes over MIDI (SysEx)
All messages go to the original firmware, so an editor or librarian for the Microwave II / XT should work as with the synthesizer. The messages used in the tests (simulation only, not on hardware yet):

| Message | Effect |
|---|---|
| sound dump, edit buffer (`F0 3E 0E <dev> 10 20 00 ...`) | plays at once, in single mode; *Save sound* stores it |
| sound dump, bank A or B (`10 00 <prog>`, `10 01 <prog>`) | **replaces** the sound at this place, also in the sound file |
| sound parameter change (`20`), multi parameter change (`21`) | changes the sound or the multi |
| mode dump (`17 00`, `17 01`) | single / multi mode; the OSD does not follow |

Waldorf's sound collections are MIDI files with such dumps and can be played to the core; most of them **replace the sounds** in banks A and B, so choose a separate sound file first.

### Limits
Not implemented: the knobs of the XT's front panel (use controllers), the voice expansion, audio inputs, the second output, editing and saving multis at the core.

## Building and testing
**Virus A:** `./build.sh` builds the core with Quartus 17 in docker; a result that misses the timing is not released (try `SEED=2 ./build.sh`).
For the tests run `tools/setup_ref.sh` once (fetches gearmulator). `sim/run_cosim.sh`: DSP against gearmulator, instruction by instruction. `sim/run_core.sh 1.3`: sound of the whole
core. `sim/run_files.sh [bank|knob|send|x|m]`: files, saving, knobs, MIDI output, SysEx, multi editing. `sim/run_multi.sh`, `sim/run_demo.sh`: multi mode, demo song. Details and history: [NOTES.md](NOTES.md).

**Microwave II / XT:** build with `PROJ=MicrowaveXT ./build.sh`. `sim/run_mw_cpu.sh` (CPU against Musashi, instruction by instruction), `sim/run_mw_dsp.sh` (DSP against gearmulator, bit by bit),
`sim/run_mw_flash.sh` (flash and sound file), `sim/run_mw_sys.sh` (whole core). Details: [NOTES.md](NOTES.md#microwave-ii--xt-core).

## Licence and credits
GPL version 3, see [LICENSE](LICENSE). Written by Opus 5.6. Without gearmulator by The Usual Suspects these cores would not exist: it was the reference for all tests, and the instruction
table and the LCD font are taken from it. The letters of the labels on the screen are from Terminus Font by Dimitar Toshkov Zhekov ([SIL Open Font License](rtl/label_font.LICENSE)). `sys/` is the MiSTer framework. Access, Virus, Waldorf and Microwave are trademarks of their owners; this project is not connected with them.
