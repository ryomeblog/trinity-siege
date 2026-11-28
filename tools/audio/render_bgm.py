"""music/*.json -> MIDI -> fluidsynth WAV -> ffmpeg OGG (loudness normalized)."""
import json, os, struct, subprocess, sys, glob

SRC, MIDI_OUT, OGG_OUT = sys.argv[1], sys.argv[2], sys.argv[3]
SF2 = r"C:\tools\soundfonts\FluidR3_GM.sf2"
FS = r"C:\tools\fluidsynth\bin\fluidsynth.exe"
TPB = 480
os.makedirs(MIDI_OUT, exist_ok=True); os.makedirs(OGG_OUT, exist_ok=True)

def vlq(n):
    b = [n & 0x7F]; n >>= 7
    while n: b.insert(0, (n & 0x7F) | 0x80); n >>= 7
    return bytes(b)

def track_chunk(events):
    events.sort(key=lambda e: (e[0], e[1]))
    data = b""; last = 0
    for tick, _order, raw in events:
        data += vlq(tick - last) + raw; last = tick
    data += b"\x00\xFF\x2F\x00"
    return b"MTrk" + struct.pack(">I", len(data)) + data

for path in sorted(glob.glob(os.path.join(SRC, "*.json"))):
    name = os.path.splitext(os.path.basename(path))[0]
    pc = json.load(open(path))
    tempo_us = int(60_000_000 / pc["tempo"])
    tracks = [track_chunk([(0, 0, b"\xFF\x51\x03" + tempo_us.to_bytes(3, "big"))])]
    free = [c for c in range(16) if c != 9]
    end_tick = 0
    for t in pc["tracks"]:
        ch = 9 if t["channel"] == 9 else free.pop(0)
        ev = [(0, 0, bytes([0xC0 | ch, t["program"]]))] if ch != 9 else []
        ev.append((0, 0, bytes([0xB0 | ch, 91, 70])))  # reverb send
        for n in t["notes"]:
            on = int(round(n["start"] * TPB)); off = int(round((n["start"] + n["duration"]) * TPB))
            ev.append((on, 2, bytes([0x90 | ch, n["pitch"], n.get("velocity", 100)])))
            ev.append((off, 1, bytes([0x80 | ch, n["pitch"], 0])))
            end_tick = max(end_tick, off)
        tracks.append(track_chunk(ev))
    mid = os.path.join(MIDI_OUT, name + ".mid")
    with open(mid, "wb") as f:
        f.write(b"MThd" + struct.pack(">IHHH", 6, 1, len(tracks), TPB) + b"".join(tracks))
    wav = os.path.join(MIDI_OUT, name + ".wav")
    subprocess.run([FS, "-ni", "-g", "0.8", "-r", "44100", "-F", wav, SF2, mid], check=True, capture_output=True)
    # loop length = exact musical length; jingles keep their tail
    secs = end_tick / TPB * 60 / pc["tempo"]
    is_jingle = name.startswith("jgl_")
    trim = [] if is_jingle else ["-t", f"{secs:.3f}"]
    ogg = os.path.join(OGG_OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, *trim, "-af", "loudnorm=I=-16:TP=-1.5:LRA=11", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "5", ogg], check=True)
    print(f"{name}: {secs:.1f}s -> {ogg}")
