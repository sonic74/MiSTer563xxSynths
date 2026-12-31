#!/usr/bin/env python3
# Komplete Kontrol template for the Microwave core (Controller Editor .nckk), made from the Virus A template:
# same buttons, pedals, touch strips and key zone, the knob pages with the Microwave II / XT controllers (gearmulator's list).
# usage: make_mw_nckk.py "Virus A.nckk" "Microwave XT.nckk"
import sys, re
import xml.etree.ElementTree as ET
# page name, [(knob name, controller, min, max, default, bipolar)], controller None = program change
P = [
 ('Main',      [('Cutoff',50,0,127,127,0), ('Reso',56,0,127,0,0), ('Env Amt',52,0,127,64,1), ('Wavetbl',70,0,127,0,0),
                ('W1 Start',71,0,63,0,0), ('W2 Start',77,0,63,0,0), ('Amp Rel',21,0,127,0,0), ('Volume',57,0,127,96,0)]),
 ('Osc',       [('O1 Oct',33,16,112,64,1), ('O1 Semi',34,52,76,64,1), ('O1 Detun',35,0,127,64,1), ('O2 Oct',38,16,112,64,1),
                ('O2 Semi',39,52,76,64,1), ('O2 Detun',40,0,127,64,1), ('O2 Sync',41,0,1,0,0), ('O2 Link',44,0,1,0,0)]),
 ('Wave 1',    [('W1 Start',71,0,63,0,0), ('W1 Phase',72,0,127,0,0), ('W1 EnvAm',73,0,127,64,1), ('W1 EnVel',74,0,127,64,1),
                ('W1 KeyTr',75,0,127,64,0), ('W1 Limit',76,0,1,0,0), ('Mix W1',45,0,127,96,0), ('Wavetbl',70,0,127,0,0)]),
 ('Wave 2',    [('W2 Start',77,0,63,0,0), ('W2 Phase',78,0,127,0,0), ('W2 EnvAm',79,0,127,64,1), ('W2 EnVel',80,0,127,64,1),
                ('W2 KeyTr',81,0,127,64,0), ('W2 Limit',82,0,1,0,0), ('W2 Link',83,0,1,0,0), ('Mix W2',46,0,127,96,0)]),
 ('Mixer',     [('Mix W1',45,0,127,96,0), ('Mix W2',46,0,127,96,0), ('RingMod',47,0,127,0,0), ('Noise',48,0,127,0,0),
                ('F2 Cut',60,0,127,127,0), ('F2 Type',61,0,1,0,0), ('F2 KeyTr',62,0,127,64,0), ('Pan',10,0,127,64,1)]),
 ('Filter',    [('Cutoff',50,0,127,127,0), ('Reso',56,0,127,0,0), ('F1 Type',54,0,12,0,0), ('KeyTrack',51,0,127,64,0),
                ('Env Amt',52,0,127,64,1), ('Env Vel',53,0,127,64,1), ('Amp KeyT',55,0,127,64,1), ('Amp Vel',58,0,127,64,1)]),
 ('Filter Env',[('F Attack',14,0,127,0,0), ('F Decay',15,0,127,0,0), ('F Sustain',16,0,127,127,0), ('F Rel',17,0,127,0,0),
                ('F Trig',29,0,2,0,0), ('Glide Tp',22,0,3,0,0), ('Glide Md',23,0,1,0,0), ('Chorus',12,0,1,0,0)]),
 ('Amp Env',   [('A Attack',18,0,127,0,0), ('A Decay',19,0,127,0,0), ('A Sustain',20,0,127,127,0), ('A Rel',21,0,127,0,0),
                ('A Trig',31,0,2,0,0), ('Volume',57,0,127,96,0), ('Amp Vel',58,0,127,64,1), ('Pan',10,0,127,64,1)]),
 ('Free Env',  [('Time 1',85,0,127,0,0), ('Level 1',86,0,127,127,1), ('Time 2',87,0,127,0,0), ('Level 2',88,0,127,64,1),
                ('Time 3',89,0,127,0,0), ('Level 3',90,0,127,127,1), ('Rel Time',91,0,127,0,0), ('Rel Lev',92,0,127,64,1)]),
 ('LFO',       [('L1 Rate',24,0,127,64,0), ('L1 Shape',25,0,5,0,0), ('L1 Delay',30,0,127,0,0), ('L1 Symm',113,0,127,64,1),
                ('L2 Rate',26,0,127,64,0), ('L2 Shape',28,0,5,0,0), ('L2 Delay',27,0,127,0,0), ('L2 Symm',116,0,127,64,1)]),
 ('LFO 2',     [('L1 Sync',112,0,3,0,0), ('L1 Human',114,0,127,0,0), ('L2 Sync',115,0,3,0,0), ('L2 Human',117,0,127,0,0),
                ('L2 Phase',118,0,127,0,0), ('FE Trig',93,0,2,0,0), ('O1 Bend',36,0,122,0,0), ('O1 KeyTr',37,0,76,48,0)]),
 ('Arp',       [('Arp Mode',102,0,2,0,0), ('Range',103,1,10,1,0), ('Clock',104,0,15,0,0), ('Tempo',105,1,127,64,0),
                ('Dir',106,0,3,0,0), ('Pattern',107,0,16,0,0), ('Order',108,0,3,0,0), ('Velocity',109,0,1,0,0)]),
 ('Sound',     [('O2 Bend',42,0,122,0,0), ('O2 KeyTr',43,0,76,48,0), ('Arp Rst',110,0,1,0,0), ('ArpLen',111,0,15,15,0),
                ('F Env Vl',53,0,127,64,1), ('Volume',57,0,127,96,0), ('Bank',32,0,1,0,0), ('Program',None,0,127,0,0)]),
]
src = open(sys.argv[1]).read()
i = src.index('<KnobsPages>'); j = src.index('</KnobsPages>') + len('</KnobsPages>')
ind = '      '
out = ['<KnobsPages>', ind + '<current_index>0</current_index>']
for name, knobs in P:
	out.append(ind + '<KnobsPage name="%s">' % name)
	for k, (n, cc, lo, hi, df, bp) in enumerate(knobs):
		out.append(ind + '  <knob version="1" id="EndlessKnob%d">' % (k + 1))
		out.append(ind + '    <name>%s</name>' % n)
		out.append(ind + ('    <program />' if cc is None else '    <controller>%d</controller>' % cc))
		for t, v in (('channel', 0), ('min', lo), ('max', hi), ('default', df), ('range', 360), ('steps', 20 if hi - lo > 16 else max(2, 64 // (hi - lo + 1)))):
			out.append(ind + '    <%s>%d</%s>' % (t, v, t))
		out.append(ind + '    <bipolar>%s</bipolar>' % ('on' if bp else 'off'))
		out.append(ind + '  </knob>')
	out.append(ind + '</KnobsPage>')
out.append('    </KnobsPages>')
res = src[:i] + ('\n'.join(out)) + src[j:]
res = res.replace('name="Virus A"', 'name="Microwave XT"')
ET.fromstring(res)            # well formed
open(sys.argv[2], 'w').write(res)
print('wrote', sys.argv[2], len(P), 'pages')
