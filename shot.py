#!/usr/bin/env python3
"""iPhone 竖屏键盘几何对照截图（模拟器）。
参数：逗号分隔的「机型全名@系统前缀」，如 "iPhone 16 Pro@18,iPhone SE (3rd generation)@26"；不带 @ = 支持该机型的最新 iOS。
每个机型 × 系统：只开系统英文键盘截 native_light / native_dark；若装了测试键盘（build/Host.app/PlugIns），再截 ours_light / ours_dark。
输出 shots/<机型>_<系统>/，另写 info.json；shots/env.txt 记运行时与机型。"""
import subprocess, sys, os, json, time, re
OUT = "shots"; os.makedirs(OUT, exist_ok=True)
log = open(f"{OUT}/log.txt", "a"); T0 = time.time()
def sh(*a, check=True):
    r = subprocess.run(a, capture_output=True, text=True)
    log.write(f"[{int(time.time() - T0)}s] $ " + " ".join(a) + f"\n{r.stdout[-3000:]}{r.stderr[-3000:]}\n"); log.flush()
    if check and r.returncode: print(r.stdout, r.stderr); raise SystemExit(f"失败：{' '.join(a)}")
    return r.stdout
spec = [s.strip() for s in (sys.argv[1] if len(sys.argv) > 1 else "").split(",") if s.strip()]
dt = json.loads(sh("xcrun", "simctl", "list", "devicetypes", "-j"))["devicetypes"]
rts = [r for r in json.loads(sh("xcrun", "simctl", "list", "runtimes", "-j"))["runtimes"] if r["isAvailable"] and r["platform"] == "iOS"]
rts.sort(key=lambda r: [int(x) for x in r["version"].split(".")])
with open(f"{OUT}/env.txt", "a") as f:
    f.write(sh("xcodebuild", "-version", check=False))
    for r in rts:
        f.write(f"== {r['name']} {r.get('buildversion')}\n   " + ", ".join(d["name"] for d in r.get("supportedDeviceTypes", []) if d["name"].startswith("iPhone")) + "\n")
sh("defaults", "write", "com.apple.iphonesimulator", "ConnectHardwareKeyboard", "-bool", "false", check=False)
APP = "build/Host.app"; BID = "test.geom.host"
KB = BID + ".kb" if os.path.isdir(APP + "/PlugIns") else None
EN = "en_US@sw=QWERTY;hw=Automatic"

def one(name, pref):
    devs = [d for d in dt if d["name"].lower() == name.lower()]
    if not devs: open(f"{OUT}/missing.txt", "a").write(f"{name}@{pref}: 没有这个机型\n"); return
    dev = devs[0]
    ok = [r for r in rts if dev["identifier"] in {d["identifier"] for d in r.get("supportedDeviceTypes", [])}]
    if pref: ok = [r for r in ok if r["version"].startswith(pref)]
    if not ok: open(f"{OUT}/missing.txt", "a").write(f"{name}@{pref}: 没有支持的运行时\n"); return
    rt = ok[-1]
    tag = re.sub(r"[^A-Za-z0-9]+", "", dev["name"]) + "_" + rt["version"]
    d = f"{OUT}/{tag}"; os.makedirs(d, exist_ok=True)
    print(dev["name"], rt["name"], flush=True)
    U = sh("xcrun", "simctl", "create", "geom", dev["identifier"], rt["identifier"]).strip()
    sp = lambda *a: sh("xcrun", "simctl", "spawn", U, *a, check=False)
    def prefs(boards, last):
        sp("defaults", "write", "-g", "AppleLanguages", "-array", "en-US")
        sp("defaults", "write", "-g", "AppleLocale", "en_US")
        sp("defaults", "write", "-g", "AppleKeyboards", "-array", *boards)
        sp("defaults", "write", "-g", "AppleKeyboardsExpanded", "-int", "1")
        sp("defaults", "write", "-g", "KeyboardLastUsed", "-string", last)
        sp("defaults", "write", "com.apple.Preferences", "KeyboardLastUsed", "-string", last)
        sp("defaults", "write", "com.apple.keyboard.preferences", "DidShowContinuousPathIntroduction", "-bool", "true")
    def reboot():
        sh("xcrun", "simctl", "shutdown", U, check=False); sh("xcrun", "simctl", "boot", U); sh("xcrun", "simctl", "bootstatus", U, "-b")
        sh("xcrun", "simctl", "status_bar", U, "override", "--time", "9:41", "--batteryState", "charged", "--batteryLevel", "100", check=False)
    sh("xcrun", "simctl", "boot", U); sh("xcrun", "simctl", "bootstatus", U, "-b")
    sh("xcrun", "simctl", "install", U, APP)
    def snap(n, mode):
        sh("xcrun", "simctl", "ui", U, "appearance", mode, check=False)
        sh("xcrun", "simctl", "terminate", U, BID, check=False); time.sleep(1.5)
        sh("xcrun", "simctl", "launch", U, BID); time.sleep(9)
        sh("xcrun", "simctl", "io", U, "screenshot", f"{d}/{n}_{mode}.png", check=False)
    prefs([EN], EN); reboot()
    for m in ("light", "dark"): snap("native", m)
    if KB:
        prefs([KB, EN], KB); reboot()
        for m in ("light", "dark"): snap("ours", m)
    json.dump({"device": dev["name"], "runtime": rt["name"], "version": rt["version"], "build": rt.get("buildversion")},
              open(f"{d}/info.json", "w"), ensure_ascii=False, indent=1)
    sh("xcrun", "simctl", "shutdown", U, check=False); sh("xcrun", "simctl", "delete", U, check=False)
    print(f"  完成 {tag} {int(time.time() - T0)}s", flush=True)

for s in spec:
    n, _, p = s.partition("@")
    try: one(n.strip(), p.strip())
    except SystemExit as e: log.write(f"{s} 失败 {e}\n"); print(s, "失败", e)
