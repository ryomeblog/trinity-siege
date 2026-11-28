"""Trinity Siege 仮BGMの作曲（音符列を生成して JSON に出す。MCP の add_notes にそのまま渡す）。"""
import json, sys, os

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
def p(name):  # "D4" / "F#5" / "Bb3"
    n = NOTE[name[0]]; i = 1
    if name[i] in "#b":
        n += 1 if name[i] == "#" else -1; i += 1
    return 12 * (int(name[i:]) + 1) + n

# chord symbol -> pitch classes (root + triad)
def chord(root, minor=False, seventh=False):
    r = p(root + "3")
    tones = [r, r + (3 if minor else 4), r + 7]
    if seventh: tones.append(r + 10)
    return tones

def N(pitch, start, dur, vel=90):
    return {"pitch": pitch, "start": round(start, 3), "duration": round(dur, 3), "velocity": vel}

def pad(prog, octave_shift=12, vel=70, beats=4):
    out = []
    for i, (root, mn) in enumerate(prog):
        for t in chord(root, mn):
            out.append(N(t + octave_shift, i * beats, beats, vel))
    return out

def bass(prog, pattern, vel=95, beats=4):
    out = []
    for i, (root, mn) in enumerate(prog):
        r = p(root + "2")
        for (off, dur, iv) in pattern:
            out.append(N(r + iv, i * beats + off, dur, vel))
    return out

def arp(prog, step=1.0, octave=12, vel=70, beats=4, shape=(0, 1, 2, 1)):
    out = []
    for i, (root, mn) in enumerate(prog):
        tones = [t + octave for t in chord(root, mn)] + [chord(root, mn)[0] + octave + 12]
        k = 0; t = 0.0
        while t < beats - 1e-6:
            out.append(N(tones[shape[k % len(shape)]], i * beats + t, step * 0.95, vel)); k += 1; t += step
        k = 0
    return out

def melody(seq, start=0.0, vel=100):
    out = []; t = start
    for name, dur in seq:
        if name != "r": out.append(N(p(name), t, dur * 0.95, vel))
        t += dur
    return out

def drums(bars, pattern, beats=4):
    # pattern: list of (offset, note, vel)
    out = []
    for b in range(bars):
        for off, note, vel in pattern:
            out.append(N(note, b * beats + off, 0.25, vel))
    return out

KICK, SNARE, TOM_L, TOM_H, CRASH, HAT = 36, 38, 45, 50, 49, 42

pieces = {}

# 1. bgm_title  D major 90bpm 16 bars ------------------------------------------------
prog = [("D", 0), ("A", 0), ("B", 1), ("G", 0), ("D", 0), ("A", 0), ("G", 0), ("A", 0)] * 2
mel = [("D5", 1), ("F#5", 1), ("A5", 2),  ("A5", 1), ("G5", 0.5), ("F#5", 0.5), ("E5", 2),
       ("F#5", 1), ("D5", 1), ("B4", 2),   ("D5", 1), ("E5", 1), ("G5", 2),
       ("A5", 1.5), ("F#5", 0.5), ("D5", 2), ("E5", 1), ("C#5", 1), ("A4", 2),
       ("B4", 1), ("D5", 1), ("G5", 2),    ("A5", 3), ("r", 1),
       ("D6", 1), ("C#6", 1), ("A5", 2),   ("A5", 1), ("B5", 1), ("C#6", 2),
       ("D6", 1), ("B5", 1), ("F#5", 2),   ("G5", 1), ("A5", 1), ("B5", 2),
       ("A5", 1.5), ("F#5", 0.5), ("D5", 2), ("E5", 1), ("F#5", 1), ("E5", 2),
       ("G5", 1), ("F#5", 1), ("E5", 2),   ("D5", 4)]
pieces["bgm_title"] = {"tempo": 90, "tracks": [
    ("Strings", 48, None, pad(prog, 12, 64)),
    ("Horn", 60, None, melody(mel, 0, 96)),
    ("Harp", 46, None, arp(prog, 1.0, 24, 62)),
    ("Bass", 42, None, bass(prog, [(0, 2, 0), (2, 2, 7)], 80)),
    ("Timpani", 47, None, [N(p("D2") if r in ("D", "B", "G") else p("A1"), i * 4, 1, 85) for i, (r, _) in enumerate(prog) if i % 2 == 0]),
]}

# 2. bgm_deck  F major 80bpm 8 bars ------------------------------------------------
prog = [("F", 0), ("C", 0), ("D", 1), ("A#", 0), ("F", 0), ("C", 0), ("A#", 0), ("C", 0)]
mel = [("C5", 1.5), ("A4", 0.5), ("F4", 2), ("E4", 1), ("G4", 1), ("C5", 2), ("D5", 1.5), ("C5", 0.5), ("A4", 2),
       ("Bb4", 1), ("A4", 1), ("G4", 2), ("A4", 1.5), ("C5", 0.5), ("F5", 2), ("E5", 1), ("D5", 1), ("C5", 2),
       ("D5", 1), ("Bb4", 1), ("G4", 2), ("C5", 4)]
pieces["bgm_deck"] = {"tempo": 80, "tracks": [
    ("Piano", 0, None, arp(prog, 0.5, 12, 58, shape=(0, 1, 2, 3, 2, 1, 0, 1))),
    ("Flute", 73, None, melody(mel, 0, 78)),
    ("Strings", 48, None, pad(prog, 0, 48)),
]}

# 3. bgm_vs  D minor 120bpm 8 bars -------------------------------------------------
prog = [("D", 1), ("D", 1), ("A#", 0), ("A", 0)] * 2
pieces["bgm_vs"] = {"tempo": 120, "tracks": [
    ("LowStrings", 48, None, bass(prog, [(i * 0.5, 0.45, 0 if i % 2 == 0 else 12) for i in range(8)], 92)),
    ("Brass", 61, None, [N(t + 12, i * 4 + off, 0.4, 100) for i, (r, m) in enumerate(prog) for off in (0, 1.5) for t in chord(r, m)]),
    ("Drums", 0, 9, drums(8, [(0, KICK, 110), (1.5, KICK, 90), (2, TOM_L, 100), (3, TOM_H, 90), (3.5, TOM_L, 95)])
                   + [N(CRASH, 0, 1, 110), N(CRASH, 16, 1, 110)]),
]}

# 4. bgm_place  E minor 100bpm 8 bars ----------------------------------------------
prog = [("E", 1), ("C", 0), ("G", 0), ("D", 0), ("E", 1), ("C", 0), ("A", 1), ("B", 0)]
pieces["bgm_place"] = {"tempo": 100, "tracks": [
    ("Cello", 42, None, bass(prog, [(i * 0.5, 0.45, [0, 7, 12, 7][i % 4]) for i in range(8)], 82)),
    ("Strings", 48, None, pad(prog, 12, 52)),
    ("Harp", 46, None, arp(prog, 1.0, 24, 50, shape=(2, 1, 3, 1))),
    ("Timpani", 47, None, [N(p("E2"), i * 4, 1, 70) for i in range(0, 8, 2)]),
]}

# 5. bgm_battle  D minor 140bpm 16 bars --------------------------------------------
prog = [("D", 1), ("A#", 0), ("C", 0), ("A", 0), ("D", 1), ("A#", 0), ("G", 1), ("A", 0)] * 2
mel = [("D5", 1), ("F5", 1), ("A5", 2), ("Bb5", 1), ("A5", 1), ("F5", 2), ("G5", 1), ("E5", 1), ("C5", 2), ("E5", 2), ("C#5", 2),
       ("D5", 1), ("F5", 1), ("A5", 2), ("D6", 1), ("C6", 1), ("Bb5", 2), ("G5", 1), ("Bb5", 1), ("D6", 2), ("C#6", 4),
       ("A5", 1), ("Bb5", 1), ("C6", 2), ("D6", 1), ("C6", 1), ("Bb5", 2), ("A5", 1), ("G5", 1), ("F5", 2), ("E5", 2), ("A4", 2),
       ("D5", 1), ("E5", 1), ("F5", 2), ("G5", 1), ("A5", 1), ("Bb5", 2), ("A5", 1), ("G5", 1), ("E5", 2), ("D5", 4)]
pieces["bgm_battle"] = {"tempo": 140, "tracks": [
    ("Ostinato", 48, None, bass(prog, [(i * 0.5, 0.45, [12, 12, 19, 12, 24, 12, 19, 12][i]) for i in range(8)], 84)),
    ("Brass", 61, None, melody(mel, 0, 104)),
    ("Choir", 52, None, pad(prog, 12, 60)),
    ("Bass", 32, None, bass(prog, [(0, 1, 0), (1.5, 0.5, 0), (2, 1, 7), (3, 1, 0)], 96)),
    ("Drums", 0, 9, drums(16, [(0, KICK, 112), (1, SNARE, 96), (2, KICK, 105), (2.5, KICK, 90), (3, SNARE, 100)] + [(i * 0.5, HAT, 60) for i in range(8)])
                   + [N(CRASH, b * 4, 1, 110) for b in (0, 8)]),
]}

# 6. bgm_battle_sd  layer 140bpm 8 bars --------------------------------------------
pieces["bgm_battle_sd"] = {"tempo": 140, "tracks": [
    ("Toms", 0, 9, drums(8, [(i * 0.5, TOM_L if i % 2 == 0 else TOM_H, 100 if i % 4 == 0 else 80) for i in range(8)])),
    ("Timpani", 47, None, [N(p("D2"), i * 1.0, 0.9, 95 if i % 4 == 0 else 70) for i in range(32)]),
    ("Clusters", 61, None, [N(t, b * 4, 3.8, 70) for b in range(0, 8, 2) for t in (p("D4"), p("D#4"), p("A4"))]),
]}

# 7/8. jingles ---------------------------------------------------------------------
pieces["jgl_round_win"] = {"tempo": 120, "tracks": [
    ("Brass", 61, None, melody([("D5", 0.5), ("F#5", 0.5), ("A5", 0.5), ("D6", 2.5)], 0, 110)),
    ("Strings", 48, None, [N(t + 12, 0, 4, 80) for t in chord("D")] + [N(p("D3"), 1.5, 2.5, 80)]),
    ("Timpani", 47, None, [N(p("D2"), i * 0.125, 0.12, 60 + i * 4) for i in range(12)] + [N(p("D2"), 1.5, 1, 110)]),
]}
pieces["jgl_round_lose"] = {"tempo": 80, "tracks": [
    ("Strings", 48, None, melody([("A4", 1), ("F4", 1), ("D4", 1), ("C#4", 3)], 0, 80)),
    ("Cello", 42, None, [N(p("D3"), 0, 3, 70), N(p("A2"), 3, 3, 70)]),
]}

# 9. bgm_victory  D major 110bpm 8 bars -------------------------------------------
prog = [("D", 0), ("G", 0), ("A", 0), ("D", 0), ("B", 1), ("G", 0), ("A", 0), ("D", 0)]
mel = [("A4", 0.5), ("D5", 0.5), ("F#5", 1), ("A5", 2), ("B5", 1), ("A5", 1), ("G5", 2), ("E5", 1), ("F#5", 1), ("G5", 1), ("E5", 1), ("D5", 4),
       ("F#5", 1), ("B5", 1), ("A5", 2), ("G5", 1), ("F#5", 1), ("E5", 2), ("A5", 1), ("G5", 1), ("E5", 2), ("D5", 4)]
pieces["bgm_victory"] = {"tempo": 110, "tracks": [
    ("Brass", 61, None, melody(mel, 0, 106)),
    ("Strings", 48, None, pad(prog, 12, 66)),
    ("Bass", 42, None, bass(prog, [(0, 2, 0), (2, 2, 7)], 80)),
    ("Timpani", 47, None, [N(p("D2") if r == "D" else p("A1"), i * 4, 1, 90) for i, (r, _) in enumerate(prog)]),
]}

# 10. bgm_defeat  D minor 70bpm 8 bars --------------------------------------------
prog = [("D", 1), ("A#", 0), ("G", 1), ("A", 0), ("D", 1), ("F", 0), ("G", 1), ("A", 0)]
mel = [("F5", 2), ("E5", 1), ("D5", 1), ("D5", 2), ("C5", 2), ("Bb4", 2), ("A4", 2), ("A4", 4),
       ("F5", 2), ("G5", 1), ("A5", 1), ("A5", 2), ("G5", 2), ("F5", 2), ("E5", 2), ("D5", 4)]
pieces["bgm_defeat"] = {"tempo": 70, "tracks": [
    ("Piano", 0, None, melody(mel, 0, 72) + pad(prog, 0, 46)),
    ("Strings", 48, None, pad(prog, -12, 50)),
]}

# 11. bgm_challenge  D minor 96bpm 8 bars (title motif in minor) -------------------
prog = [("D", 1), ("A#", 0), ("G", 1), ("A", 0)] * 2
mel = [("D5", 1), ("F5", 1), ("A5", 2), ("A5", 1), ("G5", 0.5), ("F5", 0.5), ("E5", 2), ("F5", 1), ("D5", 1), ("Bb4", 2), ("C#5", 4),
       ("D5", 1), ("F5", 1), ("A5", 2), ("D6", 1), ("C6", 1), ("Bb5", 2), ("A5", 1), ("G5", 1), ("E5", 2), ("D5", 4)]
pieces["bgm_challenge"] = {"tempo": 96, "tracks": [
    ("Horn", 60, None, melody(mel, 0, 96)),
    ("Strings", 48, None, pad(prog, 12, 60)),
    ("Harp", 46, None, arp(prog, 1.0, 24, 56, shape=(0, 1, 2, 3))),
    ("Toms", 0, 9, drums(8, [(0, TOM_L, 90), (2.5, TOM_L, 70), (3, TOM_H, 80)])),
]}

for name, pc in pieces.items():
    data = {"tempo": pc["tempo"], "tracks": [{"name": t[0], "program": t[1], "channel": t[2], "notes": t[3]} for t in pc["tracks"]]}
    with open(os.path.join(OUT, name + ".json"), "w") as f:
        json.dump(data, f, separators=(",", ":"))
    print(name, pc["tempo"], [(t[0], len(t[3])) for t in pc["tracks"]])
