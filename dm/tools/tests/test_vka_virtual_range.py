"""Exercise virtual/physical buffer lookup with a fake placed segment and sparse map."""
import subprocess
import tempfile
import unittest
from pathlib import Path

VKA = Path(__file__).resolve().parents[2] / "gfx/vk_android"


class VirtualRange(unittest.TestCase):
    def test_short_mapping_and_window_use_original_address(self):
        src = (VKA / "vka_mem.c").read_text()
        start = src.index("uint64_t vka_addr_run(uint64_t addr")
        end = src.index("// Windows over a virtual pool", start)
        code = r"""
#include <stdint.h>
#include <assert.h>
#include <stdio.h>
typedef uint64_t VkBuffer;
typedef uint64_t VkDeviceSize;
typedef struct {uint64_t lo,hi,buf,head;} seg_view;
static int window_ok;
static uint64_t last_window;
static seg_view seg={0x10000,0x20000,1,0};
static const seg_view *lookup(uintptr_t a, seg_view *t) {
    if (a >= seg.lo && a < seg.hi) { *t = seg; return t; }
    return 0;
}
static uint64_t nvn_sparse_run(uint64_t a, uint64_t n, uint64_t *p) {
    if (a >= 0x30000 && a < 0x31000) {
        *p = 0x12000 + a - 0x30000;
        uint64_t k = 0x31000 - a;
        return n < k ? n : k;
    }
    return 0;
}
uint64_t nvn_sparse_buffer_run(uint64_t a, uint64_t n, uint64_t *p) {
    return nvn_sparse_run(a, n, p);
}
static uint64_t vka_vwin_run(uint64_t a, uint64_t n, VkBuffer *b, VkDeviceSize *o) {
    last_window = a;
    if (window_ok && a == 0x30000) { *b = 2; *o = 0; return n; }
    return 0;
}
"""
        code += src[start:end]
        code += r"""
int main(void) {
    VkBuffer b; VkDeviceSize o; uint64_t p;
    assert(vka_addr_run(0x11000, 0x2000, &b, &o) == 0x2000 && b == 1 && o == 0x1000);
    assert(vka_addr_run(0x30000, 0x800, &b, &o) == 0x800 && b == 1 && o == 0x2000);
    assert(vka_addr_run(0x30000, 0x3000, &b, &o) == 0x1000 && last_window == 0x30000);
    window_ok = 1;
    assert(vka_addr_run(0x30000, 0x3000, &b, &o) == 0x3000 && b == 2 && last_window == 0x30000);
    assert(vka_buffer_run(0x30000, 0x3000, &b, &o, &p) == 0x3000 && b == 2 && p == 0x30000);
    window_ok = 0;
    assert(vka_buffer_run(0x30000, 0x3000, &b, &o, &p) == 0x1000 && b == 1 && p == 0x12000);
    assert(!vka_addr_run(UINT64_MAX - 1, 10, &b, &o));
    assert(!vka_buffer_run(UINT64_MAX - 1, 10, &b, &o, &p));
    return 0;
}
"""
        with tempfile.TemporaryDirectory() as d:
            c = Path(d) / "range.c"
            exe = Path(d) / "range"
            c.write_text(code)
            subprocess.run(["cc", "-std=c11", "-Wall", "-Wextra", "-Werror", str(c), "-o", str(exe)], check=True)
            subprocess.run([str(exe)], check=True)


if __name__ == "__main__":
    unittest.main()
