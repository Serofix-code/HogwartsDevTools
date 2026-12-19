# Builds docs/index.html. Run from the repo root: python tools/docs/build.py
# The API tables come from the mod itself (Ext._docs), through api_dump.lua and lua on PATH.
import html, os, subprocess, sys

S = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(S))
OUT = os.path.join(ROOT, "docs", "index.html")
SCRIPTS = os.path.join(ROOT, "mod", "HogwartsDevTools", "Scripts")
api = subprocess.run(["lua", os.path.join(S, "api_dump.lua"), SCRIPTS], capture_output=True, text=True, check=True).stdout
open(os.path.join(S, "api.tsv"), "w", encoding="utf-8", newline="\n").write(api)

def esc(s):
    return html.escape(s, quote=False)

def code(src, lang="lua"):
    return f'<div class="code"><button class="copy" type="button">Copy</button><pre><code class="{lang}">{esc(src.strip())}</code></pre></div>'

def recipe(name):
    return open(os.path.join(S, "recipes", name), encoding="utf-8").read()

# API reference, grouped by namespace, straight from Ext._docs
groups = {}
order = []
for line in open(os.path.join(S, "api.tsv"), encoding="utf-8"):
    line = line.rstrip("\n")
    if not line:
        continue
    sig, desc = line.split("\t", 1)
    parts = sig.split(".")
    ns = parts[1].split("(")[0].split(":")[0] if len(parts) > 2 else "Other"
    if ns not in groups:
        groups[ns] = []
        order.append(ns)
    groups[ns].append((sig, desc))

api_html = []
for ns in order:
    rows = "".join(f"<tr><td><code>{esc(s)}</code></td><td>{esc(d)}</td></tr>" for s, d in groups[ns])
    title = ns if ns != "Other" else "Helpers"
    api_html.append(f'<h3 id="api-{ns.lower()}">{title}</h3><table class="api"><tbody>{rows}</tbody></table>')
api_html = "\n".join(api_html)

events = [r for r in groups.get("Events", []) if ":Subscribe" in r[0]]
import re
def ev_row(sig, d):
    m = re.match(r"^(fn\([^)]*\))\s*(.*)$", d)
    args, when = (m.group(1), m.group(2)) if m else ("", d)
    name = sig.split('.')[2].split(':')[0]
    return f"<tr><td><code>{esc(name)}</code></td><td><code>{esc(args)}</code></td><td>{esc(when)}</td></tr>"
event_rows = "".join(ev_row(s, d) for s, d in events)

KEYS = [
    ("F5", "Dev panel: map, FPS, positions, what's on"),
    ("F6", "Info boxes over NPC heads"),
    ("F7", "Noclip"),
    ("F8", "Freecam (mouse wheel changes speed)"),
    ("F9", "Write everything about the NPC you look at to the log"),
    ("F10", "Write lock and puzzle door details to the log"),
    ("F11", "Solve the closest Arithmancy door, or open the closest lock"),
    ("`", "In-game Lua console"),
    ("Insert", "Trainer menu"),
    ("Ctrl+F5", "Game speed"),
    ("Ctrl+F6", "Freeze every NPC, you keep moving"),
    ("Ctrl+F7 / F8", "Time of day back / forward"),
    ("Shift+F5", "Freeze the NPC you look at"),
    ("Shift+F6", "Heal them"),
    ("Shift+F7", "Knock them out"),
    ("Shift+F8", "Bring them to you"),
    ("Ctrl+F9", "Full reflection dump of the game (.jmap)"),
]
key_rows = "".join(f"<tr><td><kbd>{esc(k)}</kbd></td><td>{esc(d)}</td></tr>" for k, d in KEYS)

FEATURES = [
    ("Lua console", "A real Windows console next to the game, plus one in game. Type Lua, see the result. <code>help</code> lists everything."),
    ("Script mods", "Drop a folder with a <code>mod.json</code> and a <code>main.lua</code> into <code>ScriptMods</code>. Reload it from the console while the game runs."),
    ("Events", "Run code when you load in, when an NPC shows up or goes down, when your health changes, when the hour changes."),
    ("Ext API", "Player, NPCs, time, world, camera, reflection, timers, keys, saved data. Plain functions, no Unreal knowledge needed."),
    ("NPC overlay", "Name, actor, health, state, behavior tree, animation, distance and LOD over everyone's head."),
    ("Noclip and freecam", "Fly through walls, or leave your character behind and move the camera on its own."),
    ("Trainer menu", "Insert opens it. Speed, time of day, freeze everyone, auto heal, NPC actions, teleport to the camera."),
    ("Time control", "Slow motion, freeze the world, jump to any hour."),
    ("Locks and doors", "Open locks and solve Arithmancy doors with one key."),
    ("One log", "The mod's log, console commands, UE4SS errors and a summary of the game's last crash, all in one file."),
]
feature_html = "".join(f'<div class="card"><h3>{t}</h3><p>{d}</p></div>' for t, d in FEATURES)

MOD_JSON = '''{
    "ID": "You.MyMod",
    "Name": "My Mod",
    "Author": "You",
    "Version": "1.0.0",
    "EntryPoint": "main.lua",
    "Dependencies": [],
    "Enabled": true
}'''

INI = '''[EngineVersionOverride]
MajorVersion = 4
MinorVersion = 27

[Hooks]
HookProcessConsoleExec = 0

[Debug]
ConsoleEnabled = 1'''

TREE = '''Hogwarts Legacy\\Phoenix\\Binaries\\Win64\\
  dwmapi.dll
  ue4ss\\
    UE4SS-settings.ini
    Mods\\
      mods.txt                  add: HogwartsDevTools : 1
      HogwartsDevTools\\
        Scripts\\                the mod (config.lua is the settings)
        ScriptMods\\
          ExampleMod\\
            mod.json
            main.lua
        HogwartsDevTools.log'''

RECIPES = [
    ("Bookmarks", "bookmarks.lua", "Save a spot and come back to it, even after a restart."),
    ("Bullet time", "bullettime.lua", "The game slows down when you're about to lose."),
    ("Bodyguard", "bodyguard.lua", "Pick any NPC and they keep up with you."),
    ("Tally", "tally.lua", "Keeps count of who you took down, across sessions."),
    ("Crowd count", "crowd.lua", "How busy each place is after a loading screen."),
]
recipe_html = "".join(
    f'<div class="recipe"><h3>{t}</h3><p>{d}</p>{code(recipe(f))}</div>' for t, d, f in
    [(a, c, b) for a, b, c in RECIPES])

ONE_LINERS = recipe("oneliners.lua").strip().splitlines()
ONE_DESC = [
    "Everyone within 30 m with health, behavior tree and distance",
    "Jump to 9 in the evening",
    "Freeze the world and fly the camera around it",
    "Every property and function of the NPC you look at",
    "What you can call on your own character",
    "Print your health every second",
]
oneliner_html = "".join(f"<p class=\"ol\">{esc(d)}</p>{code(l)}" for l, d in zip(ONE_LINERS, ONE_DESC))

page = f'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>HogwartsDevTools</title>
<meta name="description" content="Lua console, script mods, events and dev tools for Hogwarts Legacy, on top of UE4SS.">
<style>
:root {{
  --bg: #121318; --panel: #1a1c23; --panel2: #20232c; --line: #2c303b;
  --text: #e6e2d6; --muted: #a29d8f; --gold: #d4af5a; --gold2: #f0d48a; --code: #0d0e12; --green: #9fd49a;
}}
* {{ box-sizing: border-box; }}
html {{ scroll-behavior: smooth; }}
body {{ margin: 0; background: var(--bg); color: var(--text); font: 16px/1.6 system-ui, -apple-system, "Segoe UI", sans-serif; }}
a {{ color: var(--gold2); }}
code, kbd, pre {{ font-family: ui-monospace, "Cascadia Code", Consolas, monospace; }}
:not(pre) > code {{ background: var(--panel2); padding: 1px 6px; border-radius: 4px; font-size: .9em; }}
kbd {{ background: var(--panel2); border: 1px solid var(--line); border-bottom-width: 2px; border-radius: 5px; padding: 1px 7px; font-size: .85em; white-space: nowrap; }}
.layout {{ display: grid; grid-template-columns: 220px 1fr; max-width: 1180px; margin: 0 auto; }}
nav {{ position: sticky; top: 0; height: 100vh; overflow-y: auto; padding: 28px 18px; border-right: 1px solid var(--line); }}
nav .brand {{ color: var(--gold); font-weight: 700; text-decoration: none; display: block; margin-bottom: 18px; }}
nav a.l {{ display: block; color: var(--muted); text-decoration: none; padding: 4px 8px; border-radius: 6px; font-size: .95em; }}
nav a.l:hover, nav a.l.on {{ color: var(--text); background: var(--panel); }}
nav .sub {{ padding-left: 14px; font-size: .88em; }}
main {{ padding: 0 40px 80px; min-width: 0; }}
header {{ padding: 64px 0 40px; border-bottom: 1px solid var(--line); }}
header h1 {{ font-size: 2.6em; margin: 0 0 8px; color: var(--gold2); letter-spacing: .5px; }}
header p {{ font-size: 1.15em; color: var(--muted); max-width: 640px; margin: 0 0 24px; }}
.btn {{ display: inline-block; padding: 10px 18px; border-radius: 8px; text-decoration: none; font-weight: 600; margin: 0 10px 10px 0; }}
.btn.main {{ background: var(--gold); color: #1a1408; }}
.btn.alt {{ border: 1px solid var(--line); color: var(--text); }}
.hero-code {{ margin-top: 28px; max-width: 760px; }}
section {{ padding-top: 48px; }}
h2 {{ font-size: 1.6em; color: var(--gold2); margin: 0 0 12px; }}
h3 {{ color: var(--text); margin: 28px 0 8px; }}
p {{ max-width: 760px; }}
.cards {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(240px, 1fr)); gap: 14px; margin-top: 18px; }}
.card {{ background: var(--panel); border: 1px solid var(--line); border-radius: 10px; padding: 16px 18px; }}
.card h3 {{ margin: 0 0 6px; color: var(--gold); font-size: 1.05em; }}
.card p {{ margin: 0; color: var(--muted); font-size: .95em; }}
.code {{ position: relative; margin: 12px 0 18px; }}
pre {{ background: var(--code); border: 1px solid var(--line); border-radius: 8px; padding: 14px 16px; overflow-x: auto; margin: 0; font-size: .9em; line-height: 1.5; }}
.copy {{ position: absolute; top: 8px; right: 8px; background: var(--panel2); color: var(--muted); border: 1px solid var(--line); border-radius: 6px; padding: 2px 10px; font-size: .8em; cursor: pointer; opacity: 0; transition: opacity .15s; }}
.code:hover .copy, .copy:focus {{ opacity: 1; }}
.kw {{ color: #d79bd8; }} .str {{ color: var(--green); }} .com {{ color: #6f7585; }} .num {{ color: #e8b46a; }} .ext {{ color: var(--gold2); }}
table {{ border-collapse: collapse; width: 100%; max-width: 900px; margin: 10px 0 8px; }}
td, th {{ text-align: left; padding: 7px 12px; border-bottom: 1px solid var(--line); vertical-align: top; }}
th {{ color: var(--muted); font-weight: 600; font-size: .9em; }}
table.api td:first-child {{ width: 45%; }}
table.api code {{ background: none; padding: 0; color: var(--gold2); }}
ol.steps li {{ margin-bottom: 10px; max-width: 760px; }}
.recipe {{ border-top: 1px solid var(--line); margin-top: 26px; }}
.recipe h3 {{ color: var(--gold); }}
.ol {{ margin: 18px 0 -6px; color: var(--muted); }}
.note {{ background: var(--panel); border-left: 3px solid var(--gold); padding: 12px 16px; border-radius: 0 8px 8px 0; max-width: 760px; }}
footer {{ margin-top: 64px; padding-top: 20px; border-top: 1px solid var(--line); color: var(--muted); font-size: .9em; }}
@media (max-width: 860px) {{
  .layout {{ grid-template-columns: 1fr; }}
  nav {{ position: static; height: auto; border-right: 0; border-bottom: 1px solid var(--line); display: flex; flex-wrap: wrap; gap: 4px; padding: 14px; }}
  nav .brand {{ width: 100%; margin-bottom: 6px; }}
  nav a.l.sub {{ display: none; }}
  main {{ padding: 0 18px 60px; }}
  header h1 {{ font-size: 2em; }}
}}
</style>
</head>
<body>
<div class="layout">
<nav>
  <a class="brand" href="#top">HogwartsDevTools</a>
  <a class="l" href="#features">What's in it</a>
  <a class="l" href="#install">Install</a>
  <a class="l" href="#keys">Keys</a>
  <a class="l" href="#console">Console</a>
  <a class="l" href="#scriptmods">Script mods</a>
  <a class="l" href="#events">Events</a>
  <a class="l" href="#api">API</a>
  {"".join(f'<a class="l sub" href="#api-{ns.lower()}">{ns if ns != "Other" else "Helpers"}</a>' for ns in order)}
  <a class="l" href="#recipes">Things to try</a>
  <a class="l" href="#limits">Good to know</a>
</nav>
<main id="top">
<header>
  <h1>HogwartsDevTools</h1>
  <p>A Lua console, script mods, game events and a bunch of dev tools for Hogwarts Legacy. Built on UE4SS. Open the console, type a line, the game does it.</p>
  <a class="btn main" href="https://github.com/Serofix-code/HogwartsDevTools/releases/latest">Download</a>
  <a class="btn alt" href="https://github.com/Serofix-code/HogwartsDevTools">Source on GitHub</a>
  <div class="hero-code">{code("""for _, npc in ipairs(Ext.NPC.GetNearby(50)) do
    print(Ext.NPC.GetName(npc), Ext.NPC.GetHealth(npc))
end""")}</div>
</header>

<section id="features">
  <h2>What's in it</h2>
  <div class="cards">{feature_html}</div>
</section>

<section id="install">
  <h2>Install</h2>
  <ol class="steps">
    <li>Get <a href="https://github.com/UE4SS-RE/RE-UE4SS/releases">UE4SS</a> 4.0.0 or newer. Put <code>dwmapi.dll</code> and the <code>ue4ss</code> folder into <code>Hogwarts Legacy\\Phoenix\\Binaries\\Win64</code>.</li>
    <li>In <code>ue4ss\\UE4SS-settings.ini</code> set these. The console hook crashes this game, so keep it off. <code>ConsoleEnabled</code> gives you the console window.
    {code(INI, "ini")}</li>
    <li>Unzip the download into <code>ue4ss\\Mods</code> and add <code>HogwartsDevTools : 1</code> to <code>ue4ss\\Mods\\mods.txt</code>.</li>
    <li>Start the game. A console window opens next to it. Type <code>help</code> there.</li>
  </ol>
  {code(TREE, "text")}
  <p>To remove it, delete the <code>HogwartsDevTools</code> folder. To remove UE4SS too, delete <code>dwmapi.dll</code> and the <code>ue4ss</code> folder.</p>
</section>

<section id="keys">
  <h2>Keys</h2>
  <p>F1 to F4 switch spell sets in the game, so the mod stays off those. Every key can be changed in <code>Scripts\\config.lua</code>.</p>
  <table><tbody>{key_rows}</tbody></table>
</section>

<section id="console">
  <h2>Console</h2>
  <p>With <code>ConsoleEnabled = 1</code> a Windows console window opens next to the game. Click into it, type Lua, press Enter. The result prints right there. The <kbd>`</kbd> key opens the same console inside the game, with Up/Down for history.</p>
  <p>Anything that returns a value gets printed, so <code>Ext.Time.GetHour()</code> is enough, no <code>print</code> needed. Variables you set stay around for the next line.</p>
  <table><tbody>
    <tr><td><code>help</code></td><td>Every command and function. <code>help npc</code> filters</td></tr>
    <tr><td><code>mods</code></td><td>Installed script mods and whether they loaded</td></tr>
    <tr><td><code>reload</code> / <code>reload You.MyMod</code></td><td>Reload all script mods or one</td></tr>
    <tr><td><code>events</code></td><td>How many listeners each event has</td></tr>
    <tr><td><code>history</code>, <code>clear</code>, <code>version</code></td><td>What they say</td></tr>
  </tbody></table>
  {oneliner_html}
</section>

<section id="scriptmods">
  <h2>Script mods</h2>
  <p>A script mod is a folder in <code>HogwartsDevTools\\ScriptMods</code> with a <code>mod.json</code> and a <code>main.lua</code>. Copy <code>ExampleMod</code> to start.</p>
  {code(MOD_JSON, "json")}
  <ul>
    <li>Mods load when the game starts. Dependencies load first, a missing one is logged and that mod is skipped.</li>
    <li>Each mod gets <code>Ext</code>, a <code>MOD</code> table with its own ID, name and folder, and <code>print</code>, which writes to the log with the mod's ID in front.</li>
    <li><code>require("utils")</code> loads <code>utils.lua</code> from the mod's own folder.</li>
    <li><code>Ext.Mod.GetData()</code> gives you a table that's saved to <code>data.lua</code> in your folder when you call <code>Ext.Mod.SaveData()</code>.</li>
    <li><code>reload You.MyMod</code> removes everything the mod registered (events, timers, keys), runs its <code>OnUnload</code> function if it has one, and loads it again.</li>
    <li>If a callback throws an error, the error and the line go to the log with the mod's ID, and that callback is switched off. The rest keeps running.</li>
  </ul>
</section>

<section id="events">
  <h2>Events</h2>
  <p>Subscribe with <code>Ext.Events.Name:Subscribe(function(...) end)</code>. It returns an id for <code>:Unsubscribe(id)</code>.</p>
  <table><thead><tr><th>Event</th><th>Gets</th><th>When</th></tr></thead><tbody>{event_rows}</tbody></table>
  <p class="note">The mod doesn't hook game functions, that crashed the game. Events come from checking the game a few times a second, so they can arrive up to a second late. Only events someone listens to get checked.</p>
</section>

<section id="api">
  <h2>API</h2>
  <p>Functions return plain Lua values, or game objects you can pass back in. Positions are in centimeters, distances from <code>Ext.NPC.Info</code> in meters.</p>
  {api_html}
</section>

<section id="recipes">
  <h2>Things to try</h2>
  <p>Each of these is a whole <code>main.lua</code>. Make a folder in <code>ScriptMods</code>, add a <code>mod.json</code>, paste one in, type <code>reload</code>.</p>
  {recipe_html}
</section>

<section id="limits">
  <h2>Good to know</h2>
  <ul>
    <li>Tested on the Steam version, build 1.0.2206568, with UE4SS 4.0.0. Single player only.</li>
    <li>The game moves time forward only, so going back an hour skips ahead 23 hours, like waiting would.</li>
    <li>The game itself writes no log, its release build has logging stripped out. The mod log has everything that does exist.</li>
    <li>Gold, XP, spells, inventory and quests aren't in the API yet.</li>
    <li>LOD in the overlay is only a forced LOD, the real one isn't readable from Lua.</li>
    <li>Knocking out story characters might confuse a quest. Save first.</li>
  </ul>
</section>

<footer>
  <p>Made by Serofix. The source code is public. See <a href="https://github.com/Serofix-code/HogwartsDevTools/blob/main/LICENSE">LICENSE</a> for what you can do with it.</p>
  <p>Fan made, not affiliated with Warner Bros. Games or Avalanche Software. You need your own copy of the game. Runs on <a href="https://github.com/UE4SS-RE/RE-UE4SS">UE4SS</a>, made by the UE4SS team.</p>
</footer>
</main>
</div>
<script>
// Copy buttons
document.querySelectorAll('.copy').forEach(b => b.addEventListener('click', () => {{
  navigator.clipboard.writeText(b.nextElementSibling.innerText).then(() => {{
    b.textContent = 'Copied'; setTimeout(() => b.textContent = 'Copy', 1200);
  }});
}}));
// Small Lua highlighter
const KW = /\\b(local|function|end|if|then|else|elseif|for|in|do|return|and|or|not|nil|true|false|while)\\b/g;
document.querySelectorAll('code.lua').forEach(el => {{
  const src = el.textContent;
  const out = [];
  const re = /(--[^\\n]*)|("(?:[^"\\\\]|\\\\.)*"|'(?:[^'\\\\]|\\\\.)*')|(\\bExt\\.[A-Za-z.]+)|(\\b\\d+(?:\\.\\d+)?\\b)/g;
  let last = 0, m;
  const plain = t => t.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(KW, '<span class="kw">$1</span>');
  const safe = t => t.replace(/&/g,'&amp;').replace(/</g,'&lt;');
  while ((m = re.exec(src))) {{
    out.push(plain(src.slice(last, m.index)));
    const cls = m[1] ? 'com' : m[2] ? 'str' : m[3] ? 'ext' : 'num';
    out.push('<span class="' + cls + '">' + safe(m[0]) + '</span>');
    last = re.lastIndex;
  }}
  out.push(plain(src.slice(last)));
  el.innerHTML = out.join('');
}});
// Highlight the section you're in
const links = [...document.querySelectorAll('nav a.l:not(.sub)')];
const obs = new IntersectionObserver(es => es.forEach(e => {{
  if (e.isIntersecting) links.forEach(l => l.classList.toggle('on', l.getAttribute('href') === '#' + e.target.id));
}}), {{ rootMargin: '-40% 0px -55% 0px' }});
document.querySelectorAll('section').forEach(s => obs.observe(s));
</script>
</body>
</html>
'''

os.makedirs(os.path.dirname(OUT), exist_ok=True)
open(OUT, "w", encoding="utf-8", newline="\n").write(page)
print("wrote", OUT, len(page), "bytes")
