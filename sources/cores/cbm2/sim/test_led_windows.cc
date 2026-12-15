// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the actual SDK descriptor access rules, not a fake window service.
#include "descrec.h"
#include <cassert>
#include <cstdio>
#include <cstring>
#include <vector>

int main(int argc, char **argv)
{
    assert(argc == 2);
    FILE *f = std::fopen(argv[1], "rb");
    assert(f);
    std::fseek(f, 0, SEEK_END);
    long n = std::ftell(f);
    assert(n > 0);
    std::rewind(f);
    std::vector<uint8_t> bytes(n);
    assert(std::fread(bytes.data(), 1, bytes.size(), f) == bytes.size());
    std::fclose(f);
    DescRecord rec;
    char why[256];
    assert(descrec_parse(bytes.data(), bytes.size(), &rec, why, sizeof why) == 0);
    assert(rec.nmedia == 6);
    bool charrom = false, defaults = false, cbm2_actions = false;
    for (int i = 0; i < rec.nmedia; ++i) {
        const MediaSlot &m = rec.media[i];
        if (std::strcmp(m.name, "Char ROM")) continue;
        assert(!std::strcmp(m.state, "cbm2.charrom"));
        assert(!std::strcmp(m.exts, ".bin,.rom"));
        assert(!std::strcmp(m.mount, "Use as Char ROM"));
        assert(!std::strcmp(m.mounted_tasks, "Default Char ROM"));
        charrom = true;
    }
    for (int i = 0; i < rec.ntasks; ++i) {
        const Task &t = rec.tasks[i];
        assert(std::strcmp(t.op, "cbm2.led_test"));
        assert(!std::strstr(t.label, "Test drive power LED"));
        if (!std::strcmp(t.label, "Default Char ROM")) {
            assert(!std::strcmp(t.op, "cbm2.default_charrom")); defaults = true;
        }
        assert(std::strcmp(t.label, "Drive activity"));
        assert(!std::strstr(t.label, "Validate ROMs / cold boot"));
    }
    for (int i = 0; i < rec.nftypes; ++i) {
        const FileType &ft = rec.ftypes[i];
        for (int j = 0; j < ft.nactions; ++j) {
            assert(!std::strstr(ft.actions[j].label, "Validate ROMs / cold boot"));
            assert(!std::strstr(ft.actions[j].label, "execute if flagged"));
        }
        if (std::strcmp(ft.ext, ".cbm2")) continue;
        assert(ft.nactions >= 2);
        assert(!std::strcmp(ft.actions[0].label, "Reset & Load CBM2"));
        assert(!std::strcmp(ft.actions[0].op, "cbm2.reset_load_cbm2"));
        assert(!std::strcmp(ft.actions[1].label, "Load CBM2"));
        assert(!std::strcmp(ft.actions[1].op, "cbm2.load_cbm2"));
        cbm2_actions = true;
    }
    assert(charrom && defaults && cbm2_actions);
    std::puts("PASS Char ROM menu: actual SDK parses picker/filter/default action, cleaned debug menu, ordered Reset & Load/Load CBM2 actions and six media rows");
    const char *names[] = {"host_case_led", "host_bling_enable"};
    const uint32_t addresses[] = {0x1010040E, 0x101009FF};
    for (int i = 0; i < 2; ++i) {
        const DescWindow *w = descrec_window(rec, names[i]);
        if (!w) {
            std::fprintf(stderr, "SDK denied the LED register window: %s\n", names[i]);
            return 1;
        }
        assert(w->address == addresses[i] && w->size == 1);
        assert(descrec_in_io_span(w->address, w->size));
    }
    std::puts("PASS LED access: actual SDK grants both register windows from the compiled CBM-II descriptor");
}
