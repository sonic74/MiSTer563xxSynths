# Virus A for MiSTer

Runs the original Virus A operating system (OS 2.80) on an FPGA implementation of the Motorola DSP56303.

## Install
1. ROM image `boot.rom` (contains the firmware, do not redistribute)
2. Copy `releases/VirusA_<date>.rbf` to `/media/fat/_Other/` and `boot.rom` to `/media/fat/games/VirusA/`.
3. Start the core. In the OSD (system page) set *UART mode* to *MIDI* and the MidiLink to *USB* (31250 baud).

## Use
- Single mode, MIDI channel omni or 1-16 (OSD). Notes, controllers, pitch bend, program change; bank select.
- *Load sounds* in the OSD loads `.mid` / `.syx` collections (Access single dumps, up to 1024 sounds) as banks C to J. The letters behind the name
  show sounds made for a newer Virus (B, C, TI); these play, but parameters the Virus A does not have are missing.
- Bank select: CC 32 = 0 (A), 1 (B), 2.. (C..), followed by a program change.
- Programs can also be selected in the OSD, by gamepad (d-pad: left/right 1, up/down 10; definable buttons incl. bank A/B)
  or keyboard (arrow keys, page up/down, B = bank). Hold to repeat. Audio is on the normal MiSTer outputs.
- Screen: program number and name, MIDI lamp, output level, waveform (left cyan, right orange), spectrum (30 Hz - 20 kHz). Turning a knob shows the parameter and its value. Red background: wrong ROM, dark yellow: no ROM loaded.
- Not implemented: multi mode, SysEx, audio inputs, outputs 2 and 3, MIDI on the user port, saving arpeggiator changes.

## Build and test
For the tests run `tools/setup_ref.sh` first (fetches gearmulator, needs docker).
`./build.sh` (Quartus 17 docker) - `sim/run_cosim.sh 40000000` (lockstep against gearmulator) - `sim/run_core.sh 1.3` (whole core) - see NOTES.md.

## Saving and exporting sounds
- A sound bank is a `.syx` file of exactly 64 KB in `/media/fat/games/VirusA/`. Create an empty one with `head -c 65536 /dev/zero > "My sounds 1.syx"` and select it
  in the OSD (*My sound bank*); MiSTer remembers it. Any other file is refused ("not a sound bank") and never changed.
- OSD *Save sound*, key S or a mapped button stores the current sound including all knob changes in bank U (128 places). Sounds from other banks take the
  next free place, a sound from bank U is overwritten. The card is written only when you save, and the result is read back and compared.
- The file contains ordinary SysEx dumps (Access single dumps, padded to 512 bytes), so it can be copied and loaded as it is.
- `tools/mister/virus_export.sh` writes every sound as `.syx` and `.mid`, one by one and all together. Copy it to `/media/fat/Scripts` and start it from
  MiSTer's Scripts menu (result in `games/VirusA/export/`), or run it on a computer: `virus_export.sh bank.syx folder`.

## Knobs
OSD "Knobs": *Direct* sets the value the controller sends. *No jump* is for ordinary (absolute) knobs: the value follows the movement and still reaches both
ends, parameters with few settings use the whole knob. *Relative 1/127* and *Relative 65/63* are for controllers that send relative values.

## Display
Laid out like the LCD of the Virus A: MIDI channel (blank for omni), bank and program (bank letter in lower case: sound was changed and not saved), name.
Turning a knob shows the parameter and its value. Right of the LCD: Virus model if the sound was made for a B, C or TI, MIDI lamp, output level.

## Licence and credits
GPL version 3, see LICENSE. The instruction table and the LCD font are taken from [gearmulator](https://github.com/dsp56300/gearmulator) by The Usual Suspects, which was
also the reference for all tests. `sys/` is the [MiSTer](https://github.com/MiSTer-devel) framework. Access and Virus are trademarks of their owners; no firmware is included.
