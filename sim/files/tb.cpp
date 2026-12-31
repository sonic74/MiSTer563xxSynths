#include <cstdio>
#include <cstdlib>
#include <cmath>
#include <cstring>
#include <string>
#include <vector>
#include <deque>
#include <map>
#include <fstream>
#include <sstream>
#include "Vtop.h"
#include "verilated.h"
static Vtop& T = *new Vtop; static std::vector<uint64_t> mem(0x40000); static std::deque<std::pair<uint64_t, uint64_t>> dq; static uint64_t cyc, frames; static double energy; static std::deque<int> bits; static int bc, bad; static bool loaded, failed;
static std::vector<uint8_t> img(65536), img2(65536); static int sdd, writes2, mres = -1, mok, mbad;   // second file: multi bank
 static int sdst, sdw, sdi, wrfail, sddead, writes; static bool sdop; static int res = -1, bok, bbad;
static std::vector<uint8_t> tx; static int txs, txt, txb, txerr;
static void rxtx() { if(!txs) { if(!T.midi_tx) { txs = 1; txt = 2304 + 1152; txb = 0; } } else if(!--txt) { txt = 2304; if(txs <= 8) txb |= T.midi_tx << (txs - 1); if(++txs == 10) { txerr += !T.midi_tx; tx.push_back(txb); txs = 0; } } }
static void sd()
{
	T.sd_buff_wr = 0; if(sddead) { T.sd_ack = T.sd2_ack = 0; sdst = 0; return; }
	switch(sdst) {
	case 0: if(T.sd_rd || T.sd_wr || T.sd2_rd || T.sd2_wr) { sdd = !(T.sd_rd || T.sd_wr); sdop = sdd ? T.sd2_wr : T.sd_wr; sdw = 500 + rand() % 3000; sdst = 1; } break;
	case 1: if(!--sdw) { (sdd ? T.sd2_ack : T.sd_ack) = 1; T.sd_buff_addr = 0; sdi = 0; sdst = 2; sdw = 30; } break;
	case 2: if(--sdw == 10 && !sdop) { T.sd_buff_dout = sdd ? img2[T.sd2_lba * 512 + sdi] : img[T.sd_lba * 512 + sdi]; T.sd_buff_wr = 1; }
		if(sdw == 5 && sdop && !(wrfail == 1) && !(wrfail == 2 && sdi > 300 - 200)) (sdd ? img2[T.sd2_lba * 512 + sdi] : img[T.sd_lba * 512 + sdi]) = sdd ? T.sd2_buff_din : T.sd_buff_din;
		if(sdw == 0) { sdw = 12 + rand() % 20; if(++sdi == 512) { T.sd_ack = T.sd2_ack = 0; (sdd ? writes2 : writes) += sdop; sdst = 0; } else T.sd_buff_addr = sdi; } break;
	}
}
static void tick()
{
	rxtx(); sd(); if(T.msave_done) mres = T.msave_result; mok += T.mbank_ok; mbad += T.mbank_bad; if(T.save_done) res = T.save_result; bok += T.bank_ok; bbad += T.bank_bad;
	T.DDRAM_BUSY = rand() % 4 == 0; T.DDRAM_DOUT_READY = !dq.empty() && dq.front().first <= cyc; T.DDRAM_DOUT = T.DDRAM_DOUT_READY ? dq.front().second : 0xbadbadbadbadbadull; if(T.DDRAM_DOUT_READY) dq.pop_front();
	if(++bc == 2304) { bc = 0; if(bits.empty()) T.midi_rx = 1; else { T.midi_rx = bits.front(); bits.pop_front(); } }
	T.eval(); const uint32_t a = T.DDRAM_ADDR & 0x3ffff; static const bool mid = getenv("MID1");      // upper half: only the data of .mid files
	 if((T.DDRAM_WE || T.DDRAM_RD) && (T.DDRAM_ADDR >> 18 != 0x180 || (a >> 17 && !mid))) { if(!bad++) puts("address outside of the region"); }
	if(!T.DDRAM_BUSY && T.DDRAM_WE) for(int i = 0; i < 8; ++i) if(T.DDRAM_BE >> i & 1) mem[a] = (mem[a] & ~(0xffull << 8 * i)) | (T.DDRAM_DIN & (0xffull << 8 * i));
	if(!T.DDRAM_BUSY && T.DDRAM_RD) dq.push_back({cyc + 5 + rand() % 30, mem[a]});
	if(T.audio_strobe) { ++frames; const double s = (int32_t(T.audio_l << 8) >> 8) / 8388608.; energy += s * s; }
	T.clk = 1; T.eval(); T.clk = 0; T.eval(); loaded |= T.user_loaded; failed |= T.user_failed; ++cyc;
}
static void file(const std::string& fn, int index)
{
	std::ifstream f(fn, std::ios::binary); std::string d((std::istreambuf_iterator<char>(f)), {}); T.ioctl_index = index; T.ioctl_download = 1; loaded = failed = false; for(int i = 0; i < 20; ++i) tick();
	for(size_t i = 0; i < d.size(); ++i) { T.ioctl_wr = 1; T.ioctl_addr = i; T.ioctl_dout = uint8_t(d[i]); tick(); T.ioctl_wr = 0; do tick(); while(T.ioctl_wait); for(int k = rand() % 6; k; --k) tick(); }
	for(int i = 0; i < 50; ++i) tick(); T.ioctl_download = 0; for(int i = 0; i < 20; ++i) tick();
}
static void wait(int n) { const uint64_t e = frames + n; while(frames < e) tick(); }
static std::string name() { std::string s; for(int i = 0; i < 10; ++i) { const int b = 72 - 8 * i; s += char(T.program_name[b / 32] >> (b % 32)); } return s; }
static void midi(std::initializer_list<int> m) { for(int b : m) { bits.push_back(0); for(int i = 0; i < 8; ++i) bits.push_back(b >> i & 1); bits.push_back(1); } }
static void show(const char* t, int prog, const std::string& nm)
{
	midi({0x90, 60, 100}); wait(1500); energy = 0; wait(3000); const double l = std::sqrt(energy / 3000); midi({0x80, 60, 0}); wait(300);
	const bool ok = T.program_no == prog && name().substr(0, nm.size()) == nm && l > 0.0005; bad += !ok; printf("%-44s %c%03d '%s' version %d level %.3f  %s\n", t, 'A' + (T.program_no >> 7), T.program_no & 127, name().c_str(), T.program_ver, l, ok ? "ok" : "WRONG");
}
static void mount(size_t size, bool ro) { T.img_size = size; T.img_readonly = ro; T.img_mounted = 1; bok = bbad = 0; tick(); T.img_mounted = 0; for(int i = 0; i < 10; ++i) tick(); while(T.bank_busy) tick(); for(int i = 0; i < 4; ++i) tick(); }
static int save() { res = -1; T.save_req = 1; tick(); T.save_req = 0; while(res < 0) tick(); for(int i = 0; i < 2000; ++i) tick(); return res; }
static void chk(const char* t, bool ok) { bad += !ok; printf("%-60s %s\n", t, ok ? "ok" : "WRONG"); }
static void bankTest()
{
	auto step = [&](int s) { T.step = s & 255; T.step_valid = 1; tick(); T.step_valid = 0; wait(2500); }; auto bank = [&] { T.bank_next = 1; tick(); T.bank_next = 0; wait(2500); };
	auto blk = [&](int n) { return std::vector<uint8_t>(img.begin() + n * 512, img.begin() + n * 512 + 512); };
	auto okblk = [&](int n) { auto b = blk(n); int s = 0; for(int i = 5; i < 265; ++i) s += b[i]; bool z = true; for(int i = 267; i < 512; ++i) z &= !b[i]; for(int i = 1; i < 266; ++i) z &= b[i] < 128; return z && b[0] == 0xf0 && b[266] == 0xf7 && b[265] == (s & 127) && b[8] == n; };
	auto pname = [&](int n) { return std::string(img.begin() + n * 512 + 249, img.begin() + n * 512 + 259); };
	chk("save without a file: refused", save() == 1 && !writes); mount(0, false); chk("empty mount: refused, no message", !bok && !bbad && save() == 1 && !writes);
	mount(4096, false); chk("file of another size: refused, reported", !bok && bbad == 1 && save() == 2 && !writes); for(auto& b : img) b = rand(); mount(65536, false); chk("random data of the right size: refused, reported", !bok && bbad == 1 && save() == 2 && !writes);
	std::fill(img.begin(), img.end(), 0); img[127 * 512 + 400] = 1; mount(65536, false); chk("one strange byte in the last block: refused", save() == 2 && !writes);
	std::fill(img.begin(), img.end(), 0); mount(65536, true); chk("write protected: refused", save() == 3 && !writes && T.my_count == 0); mount(65536, false); chk("empty bank accepted, reported", bok == 1 && !bbad && T.my_count == 0);
	step(1); step(1); const int p0 = T.program_no; midi({0xb0, 40, 77, 0xb0, 42, 99, 0xb0, 7, 100, 0xb0, 1, 50, 0xb1, 119, 5}); wait(500); chk("controllers: marked as edited", T.edited); chk("save program 2", save() == 0 && writes == 1 && T.my_count == 1 && T.program_no == 1280);
	{ auto b = blk(0); chk("block: format, controllers 40 42 119, 1 not stored", okblk(0) && b[9 + 40] == 77 && b[9 + 42] == 99 && b[9 + 119] == 5 && b[9 + 1] == 0); printf("   name '%s' version %d (from program %d)\n", pname(0).c_str(), b[9], p0); }
	chk("saved: no longer edited", !T.edited); show("sound goes on after saving", 1280, pname(0)); chk("notes do not count as edit", !T.edited); midi({0xb0, 40, 20}); wait(300); chk("save again: same place", save() == 0 && writes == 2 && T.my_count == 1 && img[9 + 40] == 20 && img[9 + 42] == 99 && okblk(0));
	chk("name keeps its number", pname(0) == "Virus   00"); { auto b = blk(0); mount(65536, false); step(1); chk("behind the last one: A000", T.program_no == 0); step(-1); show("backwards into bank U", 1280, pname(0)); const int w = writes; chk("load and save: nothing changes, card not written", save() == 0 && blk(0) == b && writes == w); }
	step(-1); chk("before U: last loaded sound", T.program_no == 255 + T.user_count); bank(); show("bank button to U", 1280, pname(0)); bank(); chk("bank button to A", T.program_no == 0);
	midi({0xc0, 9, 0xb0, 40, 33}); wait(3000); chk("program change, controller right behind it", save() == 0 && T.program_no == 1281 && img[512 + 9 + 40] == 33 && okblk(1)); auto b0 = blk(0), b1 = blk(1);
	midi({0xb0, 32, 10, 0xc0, 0}); wait(3000); show("MIDI bank 10, program 0", 1280, pname(0)); midi({0xb0, 41, 11}); wait(300); auto keep = img;
	{ const int w = writes; midi({0xb0, 42, 1, 0xb0, 42, 2, 0xb0, 41, 11, 0x90, 60, 90, 0x80, 60, 0}); step(1); step(-1); bank(); mount(65536, false); midi({0xb0, 32, 10, 0xc0, 0, 0xb0, 41, 11}); wait(4000); chk("knobs, notes, programs, mounting: card not written", writes == w && img == keep); sddead = 1; chk("card does not answer: error reported", save() == 5); sddead = 0; chk("... and nothing written", writes == w && img == keep); }
	wrfail = 1; chk("card does not store: write error reported, still edited", save() == 5 && T.my_count == 2 && T.edited); img = keep; wrfail = 2; chk("half written block: write error reported", save() == 5); wrfail = 0; img = keep; chk("then it works, other block untouched", save() == 0 && img[9 + 41] == 11 && blk(1) == b1 && okblk(0));
	{ T.save_req = 1; tick(); T.save_req = 0; T.step = 1; T.step_valid = 1; tick(); T.step_valid = 0; res = -1; while(res < 0) tick(); wait(3000); chk("program change during a save", T.program_no == 1281 && okblk(0) && blk(1) == b1); }
	for(int i = 2; i < 127; ++i) { std::copy(img.begin() + 512, img.begin() + 1024, img.begin() + i * 512); } mount(65536, false); chk("127 sounds", T.my_count == 127); T.program_no; midi({0xb0, 32, 0, 0xc0, 3}); wait(3000); chk("last place", save() == 0 && T.program_no == 1407 && okblk(127)); midi({0xb0, 32, 0, 0xc0, 3}); wait(3000); { auto k = img; const int w = writes; chk("bank full: refused", save() == 4 && img == k && writes == w); }
	file("releases/boot.rom", 0); while(!T.running) tick(); wait(1500); midi({0xb0, 40, 1}); wait(300); { const bool e = T.edited; step(1); chk("other program: no longer edited", e && !T.edited); step(-1); } chk("bank still there after a firmware reload", T.my_count == 128 && T.program_no == 0); step(-1); show("last one", 1407, pname(127));
	std::ofstream("sim/files/data/saved.vhd", std::ios::binary).write((char*)img.data(), img.size()); file("sim/files/data/saved.vhd", 2); chk("bank file loads as an ordinary .syx", loaded && T.user_count == 128);
}
static void sendTest()
{
	auto step = [&](int s) { T.step = s & 255; T.step_valid = 1; tick(); T.step_valid = 0; }; auto okd = [&](size_t o) { if(tx.size() != o + 267) return false; int s = 0; for(size_t i = o + 5; i < o + 265; ++i) s += tx[i]; for(size_t i = o + 1; i < o + 266; ++i) if(tx[i] > 127) return false; const uint8_t h[] = {0xf0, 0, 0x20, 0x33, 1, 0x10, 0x10, 0, 0x40}; return std::equal(h, h + 9, tx.begin() + o) && tx[o + 265] == (s & 127) && tx[o + 266] == 0xf7; }; auto nm = [&](size_t o) { return std::string(tx.begin() + o + 249, tx.begin() + o + 259); };
	tx.clear(); step(1); wait(8000); chk("off: nothing is sent", tx.empty()); T.send_req = 1; tick(); T.send_req = 0; wait(6000); chk("send sound now", okd(0) && nm(0) == name()); tx.clear();
	midi({0xf0, 0, 0x20, 0x33, 1, 0x10, 0x30, 0, 0x40, 0xf7}); wait(6000); chk("dump request answered", okd(0) && nm(0) == name()); tx.clear(); midi({0xf0, 0, 0x20, 0x33, 1, 0x10, 0x31, 0, 0x40, 0xf7}); wait(3000); chk("other request ignored", tx.empty());
	T.midi_out = 1; step(1); wait(9000); chk("new program: bank, program change, dump", tx.size() > 5 && tx[0] == 0xb0 && tx[1] == 32 && tx[2] == 0 && tx[3] == 0xc0 && tx[4] == 2 && okd(5) && nm(5) == name()); tx.clear();
	midi({0xc0, 9}); wait(9000); chk("changed by MIDI: dump without program change", T.program_no == 9 && okd(0) && nm(0) == name()); tx.clear(); midi({0xb0, 40, 77, 0xb0, 42, 3}); wait(500); chk("controllers are not echoed", tx.empty()); T.send_req = 1; tick(); T.send_req = 0; midi({0xb0, 41, 12, 0xb0, 43, 13}); wait(6000); chk("dump contains the controllers, also while they change", okd(0) && tx[9 + 40] == 77 && tx[9 + 42] == 3); tx.clear();
	T.knob_mode = 1; T.send_req = 1; tick(); T.send_req = 0; for(int i = 0; i < 60; ++i) midi({0xb0, 44, i}); wait(8000); chk("dump while a knob is turned (no jump)", okd(0)); tx.clear();
	step(1); wait(4500); step(1); wait(12000); { size_t f0 = 0, f7 = 0, last = 0; for(size_t i = 0; i < tx.size(); ++i) { if(tx[i] == 0xf0) { ++f0; last = i; } f7 += tx[i] == 0xf7; } printf("   %zu bytes, %zu dumps started, %zu ended\n", tx.size(), f0, f7); tx.erase(tx.begin(), tx.begin() + last); chk("program change during a dump: ended, then the right one", f0 == f7 && okd(0) && nm(0) == name() && T.program_no == 11); } tx.clear();
	std::fill(img.begin(), img.end(), 0); mount(65536, false); chk("save", save() == 0); wait(8000); chk("saved: new place and name are sent", tx.size() > 5 && tx[2] == 10 && tx[4] == 0 && okd(5) && nm(5) == name()); chk("no framing errors", !txerr); show("still sounds", 1280, "");
}
static void sysexTest()
{
	auto send = [&](std::vector<uint8_t> m) { for(int b : m) midi({b}); }; auto req = [&] { tx.clear(); midi({0xf0, 0, 0x20, 0x33, 1, 0x10, 0x30, 0, 0x40, 0xf7}); wait(9000); return tx; };
	auto rom = [&](int prog) { std::vector<uint8_t> d; for(int i = 0; i < 256; ++i) { const uint32_t a = 0x10000 + prog * 128 + i / 3; d.push_back(uint32_t(mem[a / 2] >> (a & 1 ? 32 : 0)) >> (16 - 8 * (i % 3))); } return d; };
	auto dump = [&](int bank, int prog, const std::vector<uint8_t>& d) { std::vector<uint8_t> m = {0xf0, 0, 0x20, 0x33, 1, 0x10, 0x10, uint8_t(bank), uint8_t(prog)}; m.insert(m.end(), d.begin(), d.end()); int s = 0; for(size_t i = 5; i < m.size(); ++i) s += m[i]; m.push_back(s & 127); m.push_back(0xf7); return m; };
	auto level = [&] { wait(9000); midi({0x90, 60, 100}); wait(1500); energy = 0; wait(3000); const double l = std::sqrt(energy / 3000); midi({0x80, 60, 0}); wait(3000); return l; };
	std::fill(img.begin(), img.end(), 0); mount(65536, false); auto d = rom(2); memcpy(&d[240], "Received 1", 10); send(dump(0, 64, d)); wait(16000);
	chk("received sound: name, marked as edited, place unchanged", name() == "Received 1" && T.edited && T.program_no == 0); show("it plays", 0, "Received 1");
	auto a = req(); T.step = 2; T.step_valid = 1; tick(); T.step_valid = 0; wait(3000); chk("other program: no longer edited", !T.edited && T.program_no == 2); auto b = req();
	{ int n = 0; if(a.size() == 267 && b.size() == 267) for(int i = 9; i < 249; ++i) n += a[i] != b[i]; else n = 999; printf("   %d parameters differ from program 2 of the ROM\n", n); chk("same parameters in the DSP as the sound of the ROM", !n); }
	send(dump(0, 64, d)); wait(16000); midi({0xf0, 0, 0x20, 0x33, 1, 0x10, 0x70, 0x40, 40, 77, 0xf7, 0xf0, 0, 0x20, 0x33, 1, 0x10, 0x71, 0x40, 1, 5, 0xf7}); wait(1500);
	chk("save it", save() == 0 && T.program_no == 1280); chk("saved with name and both parameter changes", !memcmp(&img[249], "Receive 00", 10) && img[9 + 40] == 77 && img[9 + 129] == 5 && !T.edited);
	{ auto k = img; send(dump(0, 64, d)); wait(16000); const bool r = save() == 0; k.resize(512); chk("received while U000 plays: saved to a new place", r && T.program_no == 1281 && std::equal(k.begin(), k.end(), img.begin()) && img[512] == 0xf0); img[512] = 0; std::fill(img.begin() + 512, img.begin() + 1024, 0); mount(65536, false); }
	send(dump(1, 5, d)); wait(16000); midi({0xb0, 32, 0, 0xc0, 5}); wait(3000); show("bank A, place 5 replaced", 5, "Received 1");
	const double l0 = level(); midi({0xf0, 0, 0x20, 0x33, 1, 0x10, 0x70, 0x40, 7, 0, 0xf7}); wait(1500); const double l1 = level(); printf("   level %.4f, with channel volume 0: %.4f\n", l0, l1); chk("parameter change reaches the DSP", l0 > 0.05 && l1 < l0 / 10);
	file("releases/boot.rom", 0); while(!T.running) tick(); wait(1500); T.step = 5; T.step_valid = 1; tick(); T.step_valid = 0; wait(3000); chk("ROM image loaded again: original sound is back", name() != "Received 1");
	auto e = dump(0, 64, d); for(int i = 0; i < 65536; i += 512) if(img[i]) { chk("personal bank not touched", i == 0); } T.img_mounted = 0;
	for(int i = 0; i < 12; ++i) { auto x = d; x[249] = '0' + i % 10; send(dump(0, 64, x)); } T.step = 1; wait(9000); mount(65536, false); chk("mounting while sounds arrive", T.my_count == 1 && bok == 1); while(!bits.empty()) tick(); wait(4000); chk("12 sounds without a pause: last one plays", name() == "Received 1"); (void)e;
}
static void multiTest()
{
	auto step = [&](int s) { T.step = s & 255; T.step_valid = 1; tick(); T.step_valid = 0; }; auto txt = [&] { std::string s; for(int i = 0; i < 16; ++i) { const int b = 120 - 8 * i; s += char(T.ed_txt[b / 32] >> (b % 32)); } return s; };
	auto msave = [&] { mres = -1; T.save_req = 1; tick(); T.save_req = 0; for(int i = 0; i < 40000000 && mres < 0; ++i) tick(); for(int i = 0; i < 2000; ++i) tick(); return mres; };
	auto mount2 = [&](bool both) { T.img_size = 65536; T.img_readonly = 0; T.img2_mounted = 1; T.img_mounted = both; mok = mbad = bok = bbad = 0; tick(); T.img2_mounted = T.img_mounted = 0; for(long i = 0; i < 80000000 && !(mok + mbad && (!both || bok + bbad)); ++i) tick(); };
	auto edit = [&](int p, int v) { T.edit_part = p; T.edit_val = v; wait(300); }; auto load = [&] { wait(6000); };
	auto lev = [&](int ch) { for(int k = 0; k < 40; ++k) { energy = 0; wait(3000); if(std::sqrt(energy / 3000) < 0.003) break; } midi({0x90 | ch, 48, 110}); wait(600); energy = 0; wait(5000); const double l = std::sqrt(energy / 5000); midi({0x80 | ch, 48, 0}); wait(9000); return l; };
	T.multi_mode = 1; load(); chk("multi mode", T.multi && T.multi_no == 0); chk("save without a file: refused", msave() == 1 && !writes2);
	std::fill(img.begin(), img.end(), 0); std::fill(img2.begin(), img2.end(), 0); mount2(true); chk("both files selected at the same time", mok == 1 && bok == 1 && !mbad && !bbad && !T.mmy_count);
	step(3); load(); edit(2, 0); printf("   '%s'\n", txt().c_str()); auto t0 = txt(); step(1); load(); printf("   '%s'\n", txt().c_str()); chk("sound of part 2 changed", txt() != t0 && T.medited && T.multi_no == 3);
	for(int v = 1; v < 8; ++v) { edit(2, v); const auto a = txt(); step(v == 7 ? -1 : v == 4 ? -3 : 3); wait(300); const auto b = txt(); step(v == 7 ? 1 : 0); wait(300); printf("   '%s' -> '%s'\n", a.c_str(), b.c_str()); chk("value shown", a != b); }
	edit(14, 7); step(-1); wait(300);      // the multi has part 14 on this channel, too
	edit(2, 2); step(-15); wait(100); step(13); wait(300); chk("channel 14", txt() == "Channel      14 "); edit(2, 3); step(-127); wait(100); edit(2, 4); step(127); wait(100); edit(2, 1); step(127); wait(300); const double l1 = lev(13); step(-127); wait(300); const double l0 = lev(13); step(127); wait(300);
	edit(2, 7); step(-1); wait(300); const double lo = lev(13); step(1); wait(300); printf("   part on channel 14: level %.4f, volume 0 %.4f, off %.4f\n", l1, l0, lo); chk("volume and on/off reach the DSP", l1 > 0.05 && l0 < l1 / 8 && lo < l1 / 8);
	chk("save", msave() == 0 && writes2 == 1 && !writes && T.mmy_count == 1 && T.multi_no == 128 && !T.medited); { int s = 0; for(int i = 5; i < 265; ++i) s += img2[i]; bool z = true; for(int i = 267; i < 512; ++i) z &= !img2[i];
		chk("file: multi dump, checksum, name, channel", z && img2[0] == 0xf0 && img2[6] == 0x11 && img2[7] == 1 && img2[8] == 0 && img2[265] == (s & 127) && img2[266] == 0xf7 && !memcmp(&img2[9 + 11], " 00", 3) && img2[9 + 65] == 13); printf("   name '%.10s'\n", (char*)&img2[13]); }
	edit(0, 0); step(1); load(); chk("behind it: M000", T.multi_no == 0); step(-1); load(); chk("back to U000, its name", T.multi_no == 128 && name().substr(7) == " 00"); const double l2 = lev(13); printf("   level %.4f\n", l2); chk("sounds as before saving", l2 > l1 / 2 && l2 < l1 * 2);
	{ const auto k = img2; const int w = writes2; chk("save without a change: card not written", msave() == 0 && writes2 == w && img2 == k); } edit(3, 1); step(-9); wait(300); chk("save again: same place", msave() == 0 && T.mmy_count == 1 && writes2 == 2);
	{ auto k = img2; std::fill(img2.begin(), img2.end(), 0); img2[6 * 512] = 0xf0; mount2(false); chk("another file: refused, not written", mbad == 1 && msave() == 2 && writes2 == 2); std::vector<uint8_t> s = k; s[6] = 0x10; img2 = s; mount2(false); chk("a sound bank as multi bank: refused", mbad == 1); img2 = k; mount2(false); chk("right file again", mok == 1 && T.mmy_count == 1); }
	T.multi_mode = 0; load(); chk("single mode: sound bank", save() == 0 && writes == 1 && writes2 == 2 && T.program_no == 1280);
}
static void exportTest(const char* dir)
{
	auto expect = [&](const char* f, int n) { file(std::string(dir) + "/" + f, 2); const bool ok = loaded && T.user_count == n; bad += !ok; printf("%-34s %d sounds %s\n", f, T.user_count, ok ? "ok" : "WRONG"); wait(2500); };
	expect("all sounds.syx", 128); show("first one of the .syx", 256, "Virus   00"); expect("all sounds.mid", 128); show("first one of the .mid", 256, "Virus   00"); expect("U127 V-Pad 1 27.mid", 1); show("single .mid", 256, "V-Pad 1 27"); expect("U127 V-Pad 1 27.syx", 1); show("single .syx", 256, "V-Pad 1 27");
}
static void knobTest()
{
	int ccs = 0; auto cc = [&](int n, int v) { midi({0xb0, n, v}); const uint64_t e = frames + 60; int r = -1; while(frames < e) { tick(); if(T.cc_valid && T.cc_num == n) { r = T.cc_val; ++ccs; } } return r; };
	std::fill(img.begin(), img.end(), 0); mount(65536, false); T.knob_mode = 0; tick(); chk("direct", cc(40, 100) == 100); auto stored = [&](int n) { save(); const int s = T.program_no - 1280; return int(img[s * 512 + 9 + n]); };
	T.knob_mode = 1; for(int i = 0; i < 5; ++i) tick(); midi({0xc0, 0}); wait(3000); cc(40, 10); chk("no jump: first touch does not count as edit", !T.edited); T.knob_mode = 0; tick(); cc(40, 100); T.knob_mode = 1; for(int i = 0; i < 5; ++i) tick(); chk("no jump: first touch keeps the value", cc(40, 10) == 100); const int a = cc(40, 11); chk("no jump: small step", a >= 100 && a <= 101); int prev = a, mx = 0; for(int v = 12; v < 128; ++v) { const int r = cc(40, v); if(r < prev) bad++; mx = std::max(mx, r - prev); prev = r; } printf("   up: end %d, largest step %d\n", prev, mx); chk("no jump: reaches 127, no step above 1", prev == 127 && mx <= 1 && stored(40) == 127);
	mx = 0; for(int v = 126; v >= 0; --v) { const int r = cc(40, v); mx = std::max(mx, prev - r); prev = r; } chk("no jump: down to 0", prev == 0 && mx <= 2); cc(40, 64); prev = cc(40, 64); chk("no jump: in step afterwards", std::abs(prev - 64) <= 1);
	cc(51, 0); int n[128] = {}; cc(51, 0); for(int v = 1; v < 128; ++v) { const int r = cc(51, v); if(r >= 0) ++n[r]; } printf("   filter mode over a full turn: %d %d %d %d\n", n[0], n[1], n[2], n[3]); chk("no jump: filter mode uses the whole knob", n[3] > 0 && n[0] + n[1] + n[2] + n[3] == 127 && stored(51) == 3);
	chk("mod wheel stays direct", cc(1, 90) == 90 && cc(1, 5) == 5); midi({0xb0, 32, 0, 0xc0, 20}); wait(3000); const int s0 = (mem[(0x10000 + 20 * 128 + 13) / 2] >> ((13 & 1) ? 32 : 0) >> 8) & 127; const int k = cc(40, 65); printf("   program 20: cutoff %d, after one knob tick %d\n", s0, k); chk("new program: value starts from the new sound", std::abs(k - s0) <= 1);
	T.knob_mode = 0; tick(); cc(28, 127); T.knob_mode = 1; for(int i = 0; i < 5; ++i) tick(); { const int f = cc(28, 100); int off = -1; for(int v = 99; v >= 0; --v) if(cc(28, v) == 0 && off < 0) off = v; printf("   sync stored as 127: first touch %d, off at knob %d\n", f, off); chk("no jump: switch stored as 127", f == 127 && off > 20); }
	T.knob_mode = 2; for(int i = 0; i < 5; ++i) tick(); int c0 = cc(40, 1); chk("relative 1/127", cc(40, 1) == c0 + 1 && cc(40, 127) == c0 && cc(40, 126) == c0 - 2 && cc(40, 3) == c0 + 1); for(int i = 0; i < 10; ++i) prev = cc(40, 63); chk("relative: stops at 127", prev == 127); for(int i = 0; i < 10; ++i) prev = cc(40, 64); chk("relative: stops at 0", prev == 0);
	for(int i = 0; i < 40; ++i) prev = cc(28, 127); chk("relative: sync off", prev == 0); int t = 0; while(cc(28, 1) == 0 && t < 50) ++t; printf("   ticks to switch sync on: %d\n", t + 1); for(int i = 0; i < 30; ++i) prev = cc(28, 1); chk("relative: switch stays within its range", t > 2 && t < 12 && prev == 1);
	T.knob_mode = 3; for(int i = 0; i < 5; ++i) tick(); for(int i = 0; i < 9; ++i) c0 = cc(40, 70); chk("relative 65/63", c0 == 54 && cc(40, 65) == 55 && cc(40, 63) == 54 && cc(40, 64) == 54); midi({0xb0, 40, 65, 0xb0, 40, 65, 0xb0, 42, 65, 0xb0, 40, 65}); wait(400); chk("fast messages: none lost, saved correctly", stored(40) == 57); show("still sounds", T.program_no, "");
}
int main(int argc, char** argv)
{
	std::map<std::string, std::vector<std::vector<uint32_t>>> ex; { std::ifstream f("sim/files/data/expect.txt"); std::string l; while(std::getline(f, l)) { std::istringstream s(l); std::string n; int c; s >> n >> c; auto& v = ex[n]; for(int i = 0; i < c; ++i) { std::getline(f, l); std::istringstream q(l); std::vector<uint32_t> w; uint32_t x; while(q >> std::hex >> x) w.push_back(x); v.push_back(w); } } }
	T.midi_rx = 1; T.rst = 1; for(int i = 0; i < 20; ++i) tick(); T.rst = 0; if(getenv("MID1")) { file(getenv("MID1"), 0); file(getenv("MID2"), 1); } else file("releases/boot.rom", 0); while(!T.running) tick(); wait(1500); show("after start", 0, "Overture K"); if(argc > 1) { if(argv[1][0] == 'k') knobTest(); else if(argv[1][0] == 'x') sysexTest(); else if(argv[1][0] == 'm') multiTest(); else if(argv[1][0] == 's') sendTest(); else if(argv[1][0] == 'e') exportTest(argv[2]); else bankTest(); printf("%s\n", bad ? "ERRORS" : "all correct"); return bad; }
	auto load = [&](const char* n)
	{
		file(std::string("sim/files/data/") + n, 2); auto& e = ex[n]; size_t err = 0; for(size_t s = 0; s < e.size(); ++s) for(int w = 0; w < 86; ++w) { const uint32_t a = 0x18000 + s * 128 + w; err += (uint32_t(mem[a / 2] >> (a & 1 ? 32 : 0)) & 0xffffff) != e[s][w]; }
		const bool ok = !err && (e.empty() ? failed && !loaded : loaded && !failed && T.user_count == e.size()); bad += !ok; printf("%-16s %4d sounds stored (expected %zu), %zu wrong words  %s\n", n, T.user_count, e.size(), err, ok ? "ok" : "WRONG"); wait(2500);
	};
	auto step = [&](int s) { T.step = s & 255; T.step_valid = 1; tick(); T.step_valid = 0; wait(2500); }; auto bank = [&] { T.bank_next = 1; tick(); T.bank_next = 0; wait(2500); };
	load("bank.syx"); show("first sound of the .syx", 256, "Syx 000"); step(10); show("+10", 266, "Syx 010"); step(-11); show("-11: back into bank B", 255, "");
	step(1); step(-1); step(1); show("again", 256, "Syx 000"); midi({0xc0, 77}); wait(3000); show("MIDI program change 77 in bank C", 256 + 77, "Syx 077"); bank(); show("bank button: A", 77, ""); midi({0xb0, 32, 2, 0xc0, 5}); wait(3000); show("MIDI bank 2, program 5", 261, "Syx 005"); midi({0xb0, 32, 3, 0xc0, 6}); wait(3000); show("MIDI bank 3 does not exist: stays in 2", 262, "Syx 006");
	load("bank130.mid"); show("first sound of the .mid", 256, "Mid 000"); step(1); show("a Virus B sound", 257, "Mid 001"); step(-2); step(1); step(127); step(1); show("bank D", 384, "Mid 128"); step(1); step(1); show("behind the last sound: A000", 0, "Overture K"); step(-1); show("backwards: last sound", 385, "Mid 129");
	load("nothing.mid"); show("file without sounds: nothing changes", 385, "Mid 129"); load("mixed.syx"); show("damaged and mixed file", 256, "Good 1"); step(1); show("TI sound", 257, "TI sound"); step(1); show("last one", 258, "Good 3"); load("big1100.syx"); step(-1); step(1); step(-1); show("1100 sounds: B127", 255, ""); step(-1); step(1); bank(); show("bank C", 383, "Big00127"); for(int i = 0; i < 7; ++i) bank(); show("bank J", 1279, "Big01023"); bank(); show("bank A again", 127, "");
	printf("%s\n", bad ? "ERRORS" : "all correct"); return bad;
}
