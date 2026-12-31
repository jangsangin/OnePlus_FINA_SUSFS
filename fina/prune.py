#!/usr/bin/env python3
"""원본 devices.yml 에서 6.12 / 6.18 만 남기고 fina/overlay/devices.yml 을 덧씌운다.

  python3 fina/prune.py [--upstream-devices FILE]

- devices.yml, configs/ 를 다시 만들고, 쓰지 않는 manifests/ 와 canary 항목을 지운다.
- 여러 번 실행해도 결과가 같다. 필요: PyYAML
"""
import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
sys.dont_write_bytecode = True
import generate_devices as gd  # noqa: E402
import yaml  # noqa: E402


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--upstream-devices", type=Path, default=ROOT / "devices.yml")
    a = ap.parse_args()
    data = yaml.safe_load(a.upstream_devices.read_text())
    ov = yaml.safe_load((ROOT / "fina/overlay/devices.yml").read_text())
    keep = {str(k) for k in ov["keep_kernels"]}
    mine = {(d["model"], d["os_version"]) for d in ov["devices"]}

    data["defaults"].update(ov["defaults"])
    data["defaults"] = {k: v for k, v in data["defaults"].items() if k in gd.SCHEMA or k == "blacklist_profile"}
    data["devices"] = [d for d in data["devices"]
                       if str(d["kernel_version"]) in keep and (d["model"], d["os_version"]) not in mine]
    data["devices"] += ov["devices"]
    data["devices"].sort(key=lambda d: (d["os_version"], d["model"]))
    kmis = {gd.kmi_key(d["android_version"], d["kernel_version"]) for d in data["devices"]}
    branches = {d["branch"] for d in data["devices"]}
    data["kmi_defaults"] = {k: v for k, v in data["kmi_defaults"].items() if k in kmis}
    data["branch_defaults"] = {k: v for k, v in data["branch_defaults"].items() if k in branches}
    used = {"common"} | {x.get("blacklist_profile") for x in
                         [*data["branch_defaults"].values(), *data["devices"]]}
    data["blacklist_profiles"] = {k: v for k, v in data["blacklist_profiles"].items() if k in used}

    gd.dump_devices_yml(ROOT, data)
    for p in ROOT.glob("configs/a*/*.json"):
        p.unlink()
    gd.generate(ROOT, data)

    refs = {ROOT / "manifests" / d["os_version"].lower() / d["manifest"] for d in data["devices"]}
    missing = sorted(str(r.relative_to(ROOT)) for r in refs if not r.exists())
    if missing:
        sys.exit(f"매니페스트가 없습니다: {missing}")
    for p in ROOT.glob("manifests/*/*.xml"):
        if p not in refs:
            p.unlink()
    for base in ("configs", "manifests"):
        for d in ROOT.glob(f"{base}/*"):
            if d.is_dir() and not any(d.iterdir()):
                d.rmdir()

    canary = ROOT / ".github/canary-models.txt"
    known = {(d["model"], d["os_version"]) for d in data["devices"]}
    lines = [ln for ln in canary.read_text().splitlines()
             if not ln.strip() or ln.startswith("#") or tuple(ln.split()[1:3]) in known]
    lines += [c for c in ov.get("canary", []) if c not in lines]
    canary.write_text("\n".join(lines) + "\n")
    print(f"남은 기기 {len(data['devices'])}개: " + ", ".join(d["model"] for d in data["devices"]))


if __name__ == "__main__":
    main()
