"""Time actual mouse/keyboard workflows in the signed app. Run from the project root with DualPane closed."""
import os, plistlib, subprocess as sp, sys, tempfile, time, unicodedata
from pathlib import Path

root = Path.cwd()
bundle = "se.jimmy.dubbelkommando"
probe = root / "build/mouse-probe"
os.environ["DUALPANE_SIGNED_TEST"] = "1"
now = time.perf_counter

def run(*args):
    return sp.check_output(args, text=True, timeout=12)

def osa(*commands):
    return run("osascript", *[arg for c in commands for arg in ("-e", c)])

def focus():
    osa(f'tell application "System Events" to set frontmost of (first application process whose bundle identifier is "{bundle}") to true')

def input_keys(*commands):
    focus()
    osa('tell application "System Events"', f'if bundle identifier of (first application process whose frontmost is true) is not "{bundle}" then error "DualPane saknar fokus"', *commands, "end tell")

def observe(label, predicate):
    start = now()
    while now() - start < 8:
        if predicate():
            return
        time.sleep(.02)
    raise RuntimeError(label)

def contains(text):
    return unicodedata.normalize("NFC", text) in unicodedata.normalize("NFC", run(probe))

def click(label, *options):
    focus()
    run(probe, "label", label, *options)

def confirm(label):
    focus()
    run(probe, "press", label, "button")

def step(label, action, predicate):
    start = now()
    action()
    observe(label, predicate)
    print(f"{label}: {(now()-start)*1000:.0f} ms", flush=True)

def close():
    osa(f'if application id "{bundle}" is running then tell application id "{bundle}" to quit')
    observe("quit", lambda: osa(f'return application id "{bundle}" is running').strip() == "false")

if osa(f'return application id "{bundle}" is running').strip() != "false":
    sys.exit("Stäng DualPane först.")
def preferences():
    return plistlib.loads(sp.check_output(["defaults", "export", bundle, "-"]))
saved = preferences()
with tempfile.TemporaryDirectory(prefix="GUI15-", dir=root / "Testfiler") as temp:
    a, b = Path(temp)/"Källa", Path(temp)/"Mål"
    a.mkdir(); b.mkdir()
    (a/"Dra mapp"/"Barn").mkdir(parents=True)
    (a/"Dra mapp"/"Barn"/"Data.txt").write_text("mappinnehåll")
    (a/"Läs mig.txt").write_text("Verifierad förhandsvisning")
    (b/"Flyttfil.txt").write_text("flytta mig")
    run("open", "-a", str(root/"DualPane.app"), "--args", "-dubbelkommando.panel0.path", str(a),
        "-dubbelkommando.panel1.path", str(b), "-panel0.view", "2", "-panel1.view", "2")
    try:
        observe("initial listing", lambda: contains("Läs mig.txt") and contains("Flyttfil.txt"))
        click("Läs mig.txt")
        step("Space: visat innehåll", lambda: input_keys("key code 49"), lambda: contains("Verifierad förhandsvisning"))
        step("Space: stängt", lambda: input_keys("key code 49"), lambda: not contains("AXWindow Quick Look"))
        click("Rutnät", "second")
        def drag(name, side, move=False):
            focus()
            run(probe,"drag",name,side,*(["cmd"] if move else []))
            verb = "Flytta" if move else "Kopiera"
            observe("rätt bekräftelse", lambda: contains(f"{verb} 1 objekt?") and contains(str(a)) and contains(str(b)))
            confirm(verb)
        step("Dra mapp, lista → rutnät", lambda: drag("Dra mapp","right"), lambda: (b/"Dra mapp"/"Barn"/"Data.txt").is_file())
        assert (b/"Dra mapp"/"Barn"/"Data.txt").read_text() == "mappinnehåll"
        step("⌘-dra fil, rutnät → lista", lambda: drag("Flyttfil.txt","left",True), lambda: (a/"Flyttfil.txt").exists() and not (b/"Flyttfil.txt").exists())
        observe("UI efter drag", lambda: contains("Flyttfil.txt") and not contains("AXSheet"))
        click("Flyttfil.txt")
        def name_dialog(key, name, confirm):
            input_keys(f"key code {key}")
            observe("namninmatning", lambda: contains("AXWindow alert"))
            input_keys('keystroke "a" using command down', f'keystroke "{name}"')
            focus()
            run(probe, "press", confirm, "button")
        step("F2: namnbyte", lambda:name_dialog(120,"Nytt.txt","Byt namn"),lambda:(a/"Nytt.txt").exists() and not (a/"Flyttfil.txt").exists())
        step("F7: ny mapp", lambda:name_dialog(98,"Ny testmapp","Skapa"),lambda:(a/"Ny testmapp").is_dir())
        observe("ny mapp i listan", lambda: contains("AXStaticText Ny testmapp"))
        click("Ny testmapp"); click("Nytt.txt","cmd")
        assert contains("2 markerade")
        step("⌘⌫: två objekt", lambda:input_keys("key code 51 using command down"),lambda:not (a/"Nytt.txt").exists() and not (a/"Ny testmapp").exists())
        step("Dubbelklick: öppna mapp", lambda:click("Dra mapp","double"),lambda:contains("AXStaticText Barn"))
        step("⌘↑: förälder", lambda:input_keys("key code 126 using command down"),lambda:contains("Läs mig.txt"))
        step("Mappväljare: öppna", lambda:confirm("Välj mapp…"), lambda:contains("AXSheet") and contains("AXButton Välj"))
        step("Mappväljare: avbryt", lambda:input_keys("key code 53"),lambda:not contains("AXSheet"))
        assert not contains("AXWindow alert")
    finally:
        if contains("AXWindow alert") and contains("AXButton Avbryt"):
            confirm("Avbryt")
            observe("avbruten dialog",lambda:not contains("AXWindow alert"))
        close()
        current = preferences()
        for i, folder in enumerate((a,b)):
            for key in (f"dubbelkommando.panel{i}.path", f"panel{i}.view"):
                if current.get(key) == saved.get(key): continue
                if key.endswith(".path") and not current[key].startswith(temp + "/"): continue
                if key in saved:
                    run("defaults","write",bundle,key,"-int" if isinstance(saved[key],int) else "-string",str(saved[key]))
                else:
                    run("defaults","delete",bundle,key)
