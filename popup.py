#!/usr/bin/env python3
"""长按弹出层截图（模拟器 + XCUITest 长按）。
用法：popup.py "机型@系统,..." native|ours|both "PLAN（见 uitest/Tests/KBTests.swift）" ["PLAN_OURS"]
native = 系统简体拼音键盘（zh_Hans-Pinyin，全键盘）；ours = 测试键盘壳（build/Host.app/PlugIns）。
每个机型 × 系统 × 键盘 × 浅/深：跑一次 UI 测试；测试按住某键前写标记，这里看到标记后等 HOLD_SHOT 秒截屏。
输出 shots/<机型>_<系统>/<键盘>_<浅深>/<名字>.png，dump 的按键表 *.txt、uitest-log.txt。"""
import subprocess, sys, os, json, time, re, glob, threading
OUT = os.path.abspath("shots"); os.makedirs(OUT, exist_ok=True)
log = open(f"{OUT}/log.txt", "a"); T0 = time.time()
HOLD_SHOT = float(os.environ.get("HOLD_SHOT", "2.0"))
def sh(*a, check=True, timeout=None):
    r = subprocess.run(a, capture_output=True, text=True, timeout=timeout)
    log.write(f"[{int(time.time() - T0)}s] $ " + " ".join(a) + f"\n{r.stdout[-3000:]}{r.stderr[-3000:]}\n"); log.flush()
    if check and r.returncode: print(r.stdout[-2000:], r.stderr[-2000:]); raise SystemExit(f"失败：{' '.join(a)}")
    return r.stdout
spec = [s.strip() for s in sys.argv[1].split(",") if s.strip()]
which = sys.argv[2] if len(sys.argv) > 2 else "native"
PLAN = sys.argv[3] if len(sys.argv) > 3 else "dump:start"
PLAN_OURS = sys.argv[4] if len(sys.argv) > 4 and sys.argv[4] else PLAN
XTR = glob.glob("build/dd/Build/Products/*.xctestrun")
if not XTR: raise SystemExit("没有 xctestrun（先 build-for-testing）")
XTR = XTR[0]
dt = json.loads(sh("xcrun", "simctl", "list", "devicetypes", "-j"))["devicetypes"]
rts = [r for r in json.loads(sh("xcrun", "simctl", "list", "runtimes", "-j"))["runtimes"] if r["isAvailable"] and r["platform"] == "iOS"]
rts.sort(key=lambda r: [int(x) for x in r["version"].split(".")])
with open(f"{OUT}/env.txt", "a") as f:
    f.write(sh("xcodebuild", "-version", check=False))
    for r in rts: f.write(f"== {r['name']} {r.get('buildversion')}\n")
sh("defaults", "write", "com.apple.iphonesimulator", "ConnectHardwareKeyboard", "-bool", "false", check=False)
APP = "build/Host.app"; BID = "test.geom.host"
KB = BID + ".kb"
PY = "zh_Hans-Pinyin@sw=Pinyin-Simplified;hw=Automatic"
EMOJI = "emoji@sw=Emoji"

def run_test(U, d, plan):
    os.makedirs(d + "/markers", exist_ok=True)
    seen = set()
    def shoot(name):
        if name in seen: return
        seen.add(name)
        time.sleep(HOLD_SHOT)
        sh("xcrun", "simctl", "io", U, "screenshot", f"{d}/{name}.png", check=False)
    stop = [False]
    def watch():
        while not stop[0]:
            for m in sorted(os.listdir(d + "/markers")):
                n = m[:-5]
                if m.endswith(".hold") and n not in seen: shoot(n)
            time.sleep(0.1)
    th = threading.Thread(target=watch, daemon=True); th.start()
    env = dict(os.environ, TEST_RUNNER_PLAN=plan, TEST_RUNNER_OUTDIR=d, TEST_RUNNER_BID=BID, TEST_RUNNER_HOLD=os.environ.get("HOLD", "4.0"))
    p = subprocess.Popen(["xcodebuild", "test-without-building", "-xctestrun", XTR, "-destination", f"id={U}",
                          "-only-testing:KBUITests/KBTests/testPlan"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=env)
    tl = open(d + "/xcodebuild.txt", "w")
    for line in p.stdout:
        tl.write(line)
        m = re.search(r"@@HOLD (\S+)", line)
        if m and m.group(1) not in seen and not os.path.exists(f"{d}/markers/{m.group(1)}.hold"):
            threading.Thread(target=shoot, args=(m.group(1),), daemon=True).start()
    p.wait(); time.sleep(HOLD_SHOT + 0.5); stop[0] = True
    tl.write(f"\nexit {p.returncode}\n"); tl.close()

def one(name, pref):
    devs = [x for x in dt if x["name"].lower() == name.lower()]
    if not devs: open(f"{OUT}/missing.txt", "a").write(f"{name}@{pref}: 没有这个机型\n"); return
    dev = devs[0]
    ok = [r for r in rts if dev["identifier"] in {x["identifier"] for x in r.get("supportedDeviceTypes", [])}]
    if pref: ok = [r for r in ok if r["version"].startswith(pref)]
    if not ok: open(f"{OUT}/missing.txt", "a").write(f"{name}@{pref}: 没有支持的运行时\n"); return
    rt = ok[-1]
    tag = re.sub(r"[^A-Za-z0-9]+", "", dev["name"]) + "_" + rt["version"]
    print(dev["name"], rt["name"], flush=True)
    U = sh("xcrun", "simctl", "create", "pop", dev["identifier"], rt["identifier"]).strip()
    sp = lambda *a: sh("xcrun", "simctl", "spawn", U, *a, check=False)
    def prefs(boards, last):
        sp("defaults", "write", "-g", "AppleLanguages", "-array", "zh-Hans-CN", "en-US")
        sp("defaults", "write", "-g", "AppleLocale", "zh_CN")
        sp("defaults", "write", "-g", "AppleKeyboards", "-array", *boards)
        sp("defaults", "write", "-g", "AppleKeyboardsExpanded", "-int", "1")
        sp("defaults", "write", "-g", "KeyboardLastUsed", "-string", last)
        sp("defaults", "write", "com.apple.Preferences", "KeyboardLastUsed", "-string", last)
        sp("defaults", "write", "com.apple.keyboard.preferences", "DidShowContinuousPathIntroduction", "-bool", "true")
        sp("defaults", "write", "com.apple.Preferences", "DidShowContinuousPathIntroduction", "-bool", "true")
        sp("defaults", "write", "com.apple.Preferences", "KeyboardPrediction", "-bool", "true")
    def reboot():
        sh("xcrun", "simctl", "shutdown", U, check=False); sh("xcrun", "simctl", "boot", U); sh("xcrun", "simctl", "bootstatus", U, "-b")
        sh("xcrun", "simctl", "status_bar", U, "override", "--time", "9:41", "--batteryState", "charged", "--batteryLevel", "100", check=False)
    sh("xcrun", "simctl", "boot", U); sh("xcrun", "simctl", "bootstatus", U, "-b")
    sh("xcrun", "simctl", "install", U, APP)
    kinds = ["native", "ours"] if which == "both" else [which]
    for k in kinds:
        if k == "native": prefs([PY, EMOJI], PY)
        else: prefs([KB, PY], KB)
        reboot()
        for mode in ("light", "dark"):
            sh("xcrun", "simctl", "ui", U, "appearance", mode, check=False); time.sleep(1)
            d = f"{OUT}/{tag}/{k}_{mode}"
            run_test(U, d, PLAN if k == "native" else PLAN_OURS)
            print(f"  {tag} {k} {mode}: {len(glob.glob(d + '/*.png'))} 张 {int(time.time() - T0)}s", flush=True)
    json.dump({"device": dev["name"], "runtime": rt["name"], "version": rt["version"], "build": rt.get("buildversion")},
              open(f"{OUT}/{tag}/info.json", "w"), ensure_ascii=False, indent=1)
    sh("xcrun", "simctl", "shutdown", U, check=False); sh("xcrun", "simctl", "delete", U, check=False)

for s in spec:
    n, _, p = s.partition("@")
    try: one(n.strip(), p.strip())
    except Exception as e: log.write(f"{s} 失败 {e}\n"); print(s, "失败", e)
