"""Cuts, cleans and levels the recordings in assets/sound (sources in CREDITS.md).

    python3 -I art/build_sound.py <folder with the downloads> <assets/sound> [names to cut, default all]

Needs ffmpeg. Raw wav one-shots stay under 60 kB: Android crashed on larger raw buffers.
Gunshots are Ogg Vorbis at 48 kHz instead, so they keep the crack above 11 kHz and their full tail.
"""
import array, glob, math, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

SRC, OUT = sys.argv[1:3]
ONLY = sys.argv[3:]
GUNS = "ffl2/Prepared SFX Library/"
RPG, C100, YELL, GRUNT = "f_80-cc0-rpg-sfx/", "c100/", "yell/yelling sounds/", "grunt/a.wav"

# The guns were recorded outdoors. A few quiet, uneven stone reflections place them in the crypt;
# evenly spaced loud taps rang like a spring, and the World bus reverb adds the rest of the room.
ROOM = ",aecho=0.8:0.9:7|17|31:0.28|0.18|0.1"
# Kept full band as Ogg: these are the sounds players judge the guns by.
SHOTS = {"nailer", "scatter", "taper"}

# name: (drive in dB, extra filter, [(file, start, seconds), ...]). Drive presses the peak down so the body is heard.
CUTS = {
    "nailer": (10, "highpass=70" + ROOM, [(GUNS + "PPSh/P_30P.wav", t, 0.6) for t in (0.96, 4.38, 8.235, 11.415)]),
    "scatter": (11, "highpass=45" + ROOM, [(GUNS + "Mossberg/N_30P.wav", 1.69, 1.25), (GUNS + "Mossberg/N_30P.wav", 4.955, 1.25), (GUNS + "Nova/O_21P.wav", 0.425, 1.25)]),
    # The near-distance takes: the mid-distance ones sound like someone else's gun across a field.
    "taper": (14, "highpass=40" + ROOM, [(GUNS + "Mosin Nagant/M_21P.wav", t, 1.7) for t in (1.025, 5.01, 9.15, 14.13)]),
    "bellows": (3, "highpass=90,lowpass=5500,afade=in:d=0.05", [("f_flare-ignition/ignition.flac", t, 0.34) for t in (0.34, 0.42, 0.5)]),
    "urn": (6, "highpass=45", [("f_cannon-fire/cannon_fire_0.ogg", 0, 0.7), ("f_cannon-fire/cannon_fire_0.ogg", 0, 0.7, 1.12)]),
    "boom": (8, "highpass=32", [("f_explosions-4/explosion1_0.ogg", 0.01, 1.33), ("boom/a.mp3", 0.005, 1.33), ("f_cannon-fire/cannon_fire_0.ogg", 0, 1.33, 0.72)]),
    "throw": (0, "", [("f_swishes-sound-pack/swishes/swish-7.wav", 0, 0.18), ("f_swishes-sound-pack/swishes/swish-9.wav", 0, 0.19)]),
    "flesh": (6, "highpass=60,lowpass=7000", [("towel/wet_towel_on_body/wet_towel_on_body-%02d.flac" % i, None, 0.32) for i in (1, 8, 15)] + [("punch/hits/hit%02d.mp3.flac" % i, None, 0.32) for i in (8, 19, 31)]),
    "stone": (4, "highpass=350", [(RPG + "item_stone_0%d.ogg" % i, None, 0.26) for i in (1, 2, 3, 4)] + [(RPG + "stones_04.ogg", None, 0.3)]),
    "clink": (0, "", [(C100 + "pot_01.ogg", None, 0.3), (C100 + "pot_02.ogg", None, 0.45)]),
    "grunt": (4, "highpass=90", [(GRUNT, 6.93, 0.45), (GRUNT, 8.34, 0.6), (GRUNT, 29.85, 0.47), (GRUNT, 38.82, 0.66), (GRUNT, 40.39, 0.66)]),
    "death": (5, "highpass=80", [(GRUNT, t, d) for t, d in ((0.5, 1.33), (17.44, 1.2), (20.34, 1.35), (31.49, 1.02), (33.5, 1.32), (42.2, 1.34))]),
    "fall": (5, "lowpass=2600", [("towel/wet_towel_on_body/wet_towel_on_body-05.flac", None, 0.5), (C100 + "slam_01.ogg", None, 0.45)]),
    "step": (3, "highpass=80", [("foot/Fantozzi-footsteps/ogg/Fantozzi-Stone%s.ogg" % s, None, 0.24) for s in ("L1", "R1", "L2", "R2", "L3", "R3")]),
    "land": (5, "lowpass=3200", [(C100 + "slam_04.ogg", None, 0.28), (C100 + "slam_06.ogg", None, 0.34)]),
    "splash": (3, "", [("splash/1.wav", 0.62, 0.8), (C100 + "splash_01.ogg", 0, 0.52)]),
    "reload_nailer": (3, "highpass=120", [("grl/hg.wav", 0.02, 1.35)]),
    "reload_scatter": (3, "highpass=120", [("sgr/ShotgunSounds/Rack.mp3", 0, 1.1)]),
    "reload_heavy": (3, "highpass=120", [("grl/ar.wav", 0.12, 1.35)]),
    "swap": (0, "highpass=150", [(RPG + "lock_01.ogg", None, 0.3), (RPG + "lock_02.ogg", None, 0.2)]),
    "pickup": (0, "", [(RPG + "item_misc_01.ogg", None, 0.35), (RPG + "item_misc_02.ogg", None, 0.35)]),
    "wax": (0, "highpass=120,lowpass=8000", [("f_flare-ignition/ignition.flac", 0.12, 0.85)]),
    "tap": (0, "", [(C100 + "switch_01.ogg", None, 0.12), (RPG + "item_wood_02.ogg", None, 0.18)]),
    "bell": (2, "lowpass=5000", [(C100 + "gong_01.ogg", None, 1.3)]),
}


def ffmpeg(*args):
    return subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-y", *args], capture_output=True, check=True)


def samples(path, *args):
    return array.array("f", ffmpeg("-i", path, *args, "-ac", "1", "-ar", "16000", "-f", "f32le", "-").stdout)


def onset(path):
    """When the sound really starts, so a hit is heard on the frame it lands."""
    s = samples(path)
    top = max(map(abs, s))
    return max(0.0, next(i for i, x in enumerate(s) if abs(x) > top * 0.12) / 16000 - 0.004)


def peak(path, chain):
    log = ffmpeg("-i", path, "-af", chain + ",aformat=sample_fmts=flt:channel_layouts=mono,astats=measure_perchannel=none", "-f", "null", "-").stderr.decode()
    return float(re.search(r"Peak level dB: (-?[\d.]+)", log).group(1))


def cut(job):
    name, i, drive, extra, take = job
    path, start, length, speed = (*take, 1.0)[:4]
    path = os.path.join(SRC, path)
    start = onset(path) if start is None else start
    shot = name in SHOTS
    rate = 48000 if shot else 44100 if length <= 0.66 else 32000 if length <= 0.92 else 22050 if length <= 1.35 else None
    fade = length * 0.45
    chain = ",".join(filter(None, [
        "aformat=channel_layouts=mono", "atrim=%f:%f" % (start, start + length * speed), "asetpts=PTS-STARTPTS",
        "aresample=48000,asetrate=%d,aresample=48000" % (48000 * speed), extra, "atrim=0:%f" % length,
        "afade=out:st=%f:d=%f:curve=qsin" % (length - fade, fade)]))
    gain = drive - 1.0 - peak(path, chain)
    ffmpeg("-i", path, "-af", chain + ",volume=%fdB,alimiter=limit=0.89:level=disabled:attack=0.5:release=40:latency=1" % gain,
           "-map_metadata", "-1", "-ac", "1", "-ar", str(rate), *(["-c:a", "libvorbis", "-q:a", "6"] if shot else ["-c:a", "pcm_s16le", "-bitexact"]),
           os.path.join(OUT, "%s_%d.%s" % (name, i + 1, "ogg" if shot else "wav")))


def loop(sources, out, start, length, overlap, chain, lufs, quality):
    """Blends the end into the beginning so the repeat cannot be heard."""
    base = "[0:a]%s,aformat=sample_rates=44100:channel_layouts=stereo,asplit[a][b];" % chain
    parts = ("[a]atrim=%f:%f,asetpts=PTS-STARTPTS[body];[b]atrim=%f:%f,asetpts=PTS-STARTPTS[head];"
             "[body][head]acrossfade=d=%f:c1=qsin:c2=qsin" % (start + overlap, start + length, start, start + overlap, overlap))
    raw = os.path.join(SRC, "loop.%s.wav" % os.path.basename(out))
    ffmpeg("-i", sources, "-filter_complex", base + parts, "-c:a", "pcm_f32le", raw)
    now = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", ffmpeg("-i", raw, "-af", "ebur128=framelog=quiet", "-f", "null", "-").stderr.decode())[-1])
    ffmpeg("-i", raw, "-af", "volume=%fdB,alimiter=limit=0.8:level=disabled:latency=1" % (lufs - now), "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", str(quality), out)


def main():
    os.makedirs(OUT, exist_ok=True)
    jobs = [(n, i, d, x, t) for n, (d, x, takes) in CUTS.items() for i, t in enumerate(takes) if not ONLY or n in ONLY]
    with ThreadPoolExecutor(6) as pool:
        list(pool.map(cut, jobs))
        if ONLY:
            return
        forces, forest = os.path.join(SRC, "mus/forces.mp3"), glob.glob(os.path.join(SRC, "mus/c_dark-forest*.mp3"))[0]
        # The jet is the match flare slowed to a roar, over the fireplace's rumble.
        flare = os.path.join(SRC, "jet.wav")
        one = "[0:a]aformat=channel_layouts=mono,atrim=0.36:0.86,asetpts=PTS-STARTPTS,aresample=48000,asetrate=26400,aresample=48000,asplit=6"
        names = ["r%d" % i for i in range(6)]
        mix, last = "", names[0]
        for i in range(1, 6):
            mix += ";[%s][%s]acrossfade=d=0.3:c1=qsin:c2=qsin[x%d]" % (last, names[i], i)
            last = "x%d" % i
        ffmpeg("-i", os.path.join(SRC, "f_flare-ignition/ignition.flac"), "-ss", "4", "-t", "4", "-i", os.path.join(SRC, "f_fireplace-sound-loop/fire.wav"), "-filter_complex",
               one + "".join("[%s]" % n for n in names) + mix + ";[%s]lowpass=2600,volume=8dB[hiss];[1:a]aformat=channel_layouts=mono,lowpass=300,volume=20dB[low];[hiss][low]amix=2:normalize=0:duration=first" % last, flare)
        # The match track is steady: 120 s after its first beat is a whole number of bars.
        done = [pool.submit(loop, forces, OUT + "/music_match.ogg", 0.36, 120.02, 0.02, "anull", -18, 3),
                pool.submit(loop, forest, OUT + "/music_menu.ogg", 0, 92.6, 3.0, "anull", -18, 3),
                pool.submit(loop, flare, OUT + "/jet.ogg", 0.1, 3.3, 0.4, "highpass=60", -20, 2)]
        for d in done:
            d.result()
    for p in glob.glob(OUT + "/*.wav"):
        assert os.path.getsize(p) < 60000, p


main()
