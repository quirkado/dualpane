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
    osa('tell application "System Events"', f'if bundle identifier of (first application process whose frontmost is true) is not "{bundle}" then error "DualPane is not focused"', *commands, "end tell")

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
    sys.exit("Quit DualPane first.")
def preferences():
    return plistlib.loads(sp.check_output(["defaults", "export", bundle, "-"]))
saved = preferences()
with tempfile.TemporaryDirectory(prefix="GUI15-", dir=root / "TestFiles") as temp:
    a, b = Path(temp)/"Source", Path(temp)/"Destination"
    a.mkdir(); b.mkdir()
    (a/"Drag folder"/"Child").mkdir(parents=True)
    (a/"Drag folder"/"Child"/"Data.txt").write_text("folder contents")
    (a/"Read me.txt").write_text("Verified preview")
    (b/"MoveMe.txt").write_text("move me")
    run("open", "-a", str(root/"DualPane.app"), "--args", "-DualPaneLanguage", "en", "-dubbelkommando.panel0.path", str(a),
        "-dubbelkommando.panel1.path", str(b), "-panel0.view", "2", "-panel1.view", "2")
    try:
        observe("initial listing", lambda: contains("Read me.txt") and contains("MoveMe.txt"))
        click("Read me.txt")
        step("Space: preview content", lambda: input_keys("key code 49"), lambda: contains("Verified preview"))
        step("Space: closed", lambda: input_keys("key code 49"), lambda: not contains("AXWindow Quick Look"))
        click("Grid", "second")
        def drag(name, side, move=False):
            focus()
            run(probe,"drag",name,side,*(["cmd"] if move else []))
            verb = "Move" if move else "Copy"
            observe("correct confirmation", lambda: contains(f"{verb} 1 item?") and contains(str(a)) and contains(str(b)))
            confirm(verb)
        step("Drag folder, list to grid", lambda: drag("Drag folder","right"), lambda: (b/"Drag folder"/"Child"/"Data.txt").is_file())
        assert (b/"Drag folder"/"Child"/"Data.txt").read_text() == "folder contents"
        step("Command-drag file from grid to list", lambda: drag("MoveMe.txt","left",True), lambda: (a/"MoveMe.txt").exists() and not (b/"MoveMe.txt").exists())
        observe("UI after drag", lambda: contains("MoveMe.txt") and not contains("AXSheet"))
        click("MoveMe.txt")
        def name_dialog(key, name, confirm):
            input_keys(f"key code {key}")
            observe("name prompt", lambda: contains("AXWindow alert"))
            input_keys('keystroke "a" using command down', f'keystroke "{name}"')
            focus()
            run(probe, "press", confirm, "button")
        step("F2: rename", lambda:name_dialog(120,"New.txt","Rename"),lambda:(a/"New.txt").exists() and not (a/"MoveMe.txt").exists())
        step("F7: new folder", lambda:name_dialog(98,"New test folder","Create"),lambda:(a/"New test folder").is_dir())
        observe("new folder visible", lambda: contains("AXStaticText New test folder"))
        click("New test folder"); click("New.txt","cmd")
        assert contains("2 selected")
        step("⌘⌫: two items", lambda:input_keys("key code 51 using command down"),lambda:not (a/"New.txt").exists() and not (a/"New test folder").exists())
        step("Double-click to open folder", lambda:click("Drag folder","double"),lambda:contains("AXStaticText Child"))
        step("⌘↑: parent", lambda:input_keys("key code 126 using command down"),lambda:contains("Read me.txt"))
        step("Open folder picker", lambda:confirm("Choose Folder…"), lambda:contains("AXSheet") and contains("AXButton Choose"))
        step("Cancel folder picker", lambda:input_keys("key code 53"),lambda:not contains("AXSheet"))
        assert not contains("AXWindow alert")
    finally:
        if contains("AXWindow alert") and contains("AXButton Cancel"):
            confirm("Cancel")
            observe("dialog cancelled",lambda:not contains("AXWindow alert"))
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
