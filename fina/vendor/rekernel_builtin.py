#!/usr/bin/env python3
"""Re-Kernel LKM 소스를 drivers/rekernel 에 내장 드라이버로 연결한다.

사용: rekernel_builtin.py <kernel/common> <LKM-Source> <LICENSE>
"""
import shutil, sys
from pathlib import Path
tree, src, lic = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
mk = (src / "Makefile").read_text()
kc = (src / "Kconfig").read_text()
dmk = (tree / "drivers/Makefile").read_text()
dkc = (tree / "drivers/Kconfig").read_text()
assert mk.count("obj-m := rekernel.o") == 1, "unexpected Re-Kernel Makefile"
assert kc.count("depends on MODULES") == 1, "unexpected Re-Kernel Kconfig"
assert "rekernel/" not in dmk and "drivers/rekernel/Kconfig" not in dkc, "Re-Kernel already wired"
assert dkc.endswith("\nendmenu\n"), "drivers/Kconfig final menu anchor changed"
dst = tree / "drivers/rekernel"
shutil.copytree(src, dst, symlinks=False)
if lic.is_file():
    shutil.copy(lic, dst / "LICENSE.rekernel")
mk = mk.replace("obj-m := rekernel.o", "obj-$(CONFIG_REKERNEL) += rekernel.o")
mk += ("" if mk.endswith("\n") else "\n") + "ccflags-y += -I$(srctree)/drivers/rekernel\n"
(dst / "Makefile").write_text(mk)
kc = kc.replace("depends on MODULES", "depends on ANDROID_VENDOR_HOOKS && NET && NETFILTER")
kc = kc.replace('bool "Re:Kernel module"', 'bool "Re:Kernel built-in"')
(dst / "Kconfig").write_text(kc)
(tree / "drivers/Makefile").write_text(dmk + ("" if dmk.endswith("\n") else "\n") + "obj-$(CONFIG_REKERNEL) += rekernel/\n")
(tree / "drivers/Kconfig").write_text(dkc[:-len("endmenu\n")] + 'source "drivers/rekernel/Kconfig"\n\nendmenu\n')
