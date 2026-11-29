# SPDX-License-Identifier: MIT
import ctypes
import sys
import threading
from pathlib import Path

from cffi import FFI

ffi = FFI()
ffi.cdef("int native_init(void); int native_answer(int);")
bridge = ctypes.CDLL(sys.argv[1], mode=ctypes.RTLD_GLOBAL)
assert bridge.native_init() == 0
assert [bridge.native_answer(41) for _ in range(100)] == [42] * 100
cffi_bridge = ffi.dlopen(sys.argv[1])
assert cffi_bridge.native_init() == 0
assert [cffi_bridge.native_answer(41) for _ in range(100)] == [42] * 100
assert cffi_bridge.native_answer(2147483647) == -2
outcomes = []
thread = threading.Thread(target=lambda: outcomes.append(cffi_bridge.native_answer(41)))
thread.start()
thread.join()
assert outcomes == [-1]
mapped = {
    Path(row.split(maxsplit=5)[5]).resolve()
    for row in Path("/proc/self/maps").read_text().splitlines()
    if "/libruby-" in row
}
assert len(mapped) == 1 and next(iter(mapped)).is_relative_to(sys.argv[2]), mapped
ffi.dlclose(cffi_bridge)
assert bridge.native_answer(41) == 42
