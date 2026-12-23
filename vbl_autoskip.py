#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
vbl_autoskip.py - Auto-skip / auto-complete tutorial Volleyball Legends di MuMu Player.

Cara kerja singkat:
  * Nyambung ke instance MuMu berdasarkan NAMA (contoh: "bot 2") lewat MuMuManager,
    atau langsung ke serial adb (contoh: 127.0.0.1:16416).
  * Cari display Android tempat Roblox tampil (MuMu Android 15 pakai display sekunder).
  * Loop: screenshot display itu -> klasifikasi state tutorial -> tap tombol yang sesuai.

Yang ditangani:
  * Auto-deteksi area saat start: kalau layar sekarang BUKAN area tutorial (lobby,
    match, atau layar lain) -> script berhenti tanpa tap/click apa pun (exit 4).
    Kalau area tutorial (termasuk dialog konfirmasi / cutscene skip) -> langsung jalan.
  * Tombol/tulisan "SKIP" atau layar "PRESS ANY BUTTON TO SKIP" -> auto tap.
  * Tombol "SKIP TUTORIAL" (pojok kanan atas / tengah atas) -> tap, lalu dialog konfirmasi
    "Head straight to a real match?" -> tap tombol SKIP oranye (bukan KEEP PLAYING).
  * Tugas tutorial random - script mengikuti perintah Coach Taichou / hint pill
    (kata perintah pertama di teks instruksi menang):
      - TOSS / SERVE x/3 / CHOOSE POWER        -> tap TOSS
      - BUMP / DIVE / SET / SPIKE di HUD match -> tap tombol aksinya
        (BUMP/SET/DIVE lewat OCR kalau templatenya tidak cocok)
      - "It dropped! Stand on the spot and set it." / SETS x/3 -> tap SET
      - SPIKE / SPIKES x/3 / JUMP              -> tap JUMP (1 tap = 1 spike)
      - dialog Coach Taichou / "tap anywhere" / "CLICK TO CONTINUE" / NEXT
                                               -> tap prompt/tombolnya
  * Cutscene awal ("PRESS ANY BUTTON TO SKIP") dan banner "SKIP TUTORIAL" -> tap.
  * Layar HUD match biasa (HOME - AWAY, BUMP/SET/DIVE, RETURN TO LOBBY) tanpa
    teks tutorial -> diam menunggu sampai lobby (tidak tap apa pun).
  * Selesai kalau layar lobby utama terdeteksi (tombol Play muncul).

Dependensi: opencv-python, numpy, pillow.  Opsional: winsdk (OCR Windows untuk
mendeteksi tulisan "SKIP" di posisi mana pun, deteksi prompt NEXT/OK saat state
belum dikenali).  Kalau ada tombol skip baru yang tidak kebaca OCR, taruh crop
tombol itu sebagai templates/skip_<nama>.png (layar 1280x720) - otomatis dipakai.
"""
import argparse
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

import cv2
import numpy as np
from PIL import Image

BASE_W, BASE_H = 1280, 720
ROBLOX_PKG = "com.roblox.client"

TEMPLATE_NAMES = (
    "serve_title", "toss_btn", "setdlg", "coach", "sets_counter",
    "spike_title", "spike_counter", "skip", "lobby",
    "skip_dialog", "skip_dialog_btn",
)

# Threshold skor TM_CCOEFF_NORMED. Diukur dari screenshot asli: template yang cocok
# dapat 0.98-1.00, state lain maksimal ~0.61.
SKIP_T = 0.74
EXTRA_SKIP_T = 0.78
SKIP_DIALOG_T = 0.72
SKIP_DIALOG_BTN_T = 0.70
LOBBY_T = 0.80
SERVE_TITLE_T = 0.70
TOSS_T = 0.72
SETDLG_T = 0.72
SETS_T = 0.66
SPIKE_TITLE_T = 0.80
SPIKE_COUNTER_T = 0.64
COACH_T = 0.78

# Koordinat di layar 1280x720 (landscape), sudah diuji di MuMu Android 15 (1280x720).
POINT_TOSS = (634, 658)     # tombol TOSS (bawah tengah, fase serve)
POINT_SET = (634, 655)      # tombol SET / Shift (bawah tengah, fase set)
POINT_BUMP = (543, 670)     # tombol BUMP (HUD match: BUMP / SET / DIVE)
POINT_DIVE = (743, 670)     # tombol DIVE (HUD match: BUMP / SET / DIVE)
POINT_JUMP = (1150, 650)    # tombol JUMP besar (kanan bawah, fase spike)
POINT_CENTER = (640, 360)   # tengah layar (skip cutscene)
POINT_DIALOG = (640, 470)   # kotak dialog Coach Taichou
POINT_SKIP_CONFIRM = (540, 513)  # tombol SKIP oranye di dialog "Head straight to a real match?"

# action -> (titik tap, cooldown detik, deskripsi)
ACTIONS = {
    "tap_center": (POINT_CENTER, 1.0, "tap tengah layar (skip cutscene)"),
    "tap_toss": (POINT_TOSS, 6.0, "tap TOSS"),
    "tap_set": (POINT_SET, 2.0, "tap SET"),
    "tap_bump": (POINT_BUMP, 1.2, "tap BUMP"),
    "tap_dive": (POINT_DIVE, 1.2, "tap DIVE"),
    "tap_jump": (POINT_JUMP, 1.4, "tap JUMP/SPIKE"),
    "tap_dialog": (POINT_DIALOG, 1.5, "tap dialog coach"),
}

# State yang cuma ada di area tutorial. Script hanya mau jalan kalau salah satu
# state ini (atau teks SKIP/CONTINUE/perintah via OCR) terbaca saat start; kalau
# layar sudah lobby / match / area lain, script berhenti tanpa aksi apa pun.
TUTORIAL_STATES = (
    "skip_confirm", "skip_prompt", "skip_button",
    "serve_task", "set_task", "spike_task",
    "bump_task", "dive_task",
    "coach_dialog", "continue_prompt",
)
EXIT_NOT_TUTORIAL = 4    # exit code: start di area bukan tutorial (tidak ada aksi)


def area_of(cl):
    """'tutorial' / 'lobby' / 'other' dari hasil classify (termasuk hasil OCR)."""
    if cl.state == "lobby":
        return "lobby"
    if cl.state in TUTORIAL_STATES:
        return "tutorial"
    return "other"


def run_area_gate(classify_once, wait_seconds, sleep_fn=time.sleep, now_fn=time.time, poll=0.5):
    """Auto-deteksi area saat start.

    classify_once() -> Classified | None (None = frame gagal diambil).
    Return (area, state): area 'tutorial' | 'lobby' | 'other'.
    'tutorial' / 'lobby' langsung dikembalikan; 'other' (loading/unknown) diulang
    tiap poll detik sampai wait_seconds habis.
    """
    deadline = now_fn() + max(0.0, wait_seconds)
    area, state = "other", None
    while True:
        try:
            cl = classify_once()
        except Exception:
            cl = None
        if cl is not None:
            state = cl.state
            area = area_of(cl)
            if area != "other":
                return area, state
        if now_fn() >= deadline:
            return area, state
        sleep_fn(poll)


class Classified(object):
    def __init__(self, state, action, extra, scores):
        self.state = state
        self.action = action
        self.extra = extra or {}
        self.scores = scores or {}


def log(msg):
    sys.stdout.write(msg + "\n")
    sys.stdout.flush()


# --------------------------------------------------------------------------- #
# MuMu / ADB
# --------------------------------------------------------------------------- #

def find_mumu_manager():
    env = os.environ.get("MUMU_MANAGER")
    if env and os.path.isfile(env):
        return env
    cands = []
    for base in (r"C:\Program Files\Netease", r"C:\Program Files", r"C:\Program Files (x86)"):
        try:
            for name in sorted(os.listdir(base)):
                if name.lower().startswith("mumu"):
                    cands.append(os.path.join(base, name, "nx_main", "MuMuManager.exe"))
        except OSError:
            pass
    for cand in cands:
        if os.path.isfile(cand):
            return cand
    return None


def mumu_instances(manager):
    p = subprocess.run([manager, "info", "-v", "all"], capture_output=True, timeout=30)
    out = p.stdout.decode("utf-8", "replace").strip() or p.stderr.decode("utf-8", "replace").strip()
    try:
        data = json.loads(out)
    except ValueError:
        raise RuntimeError("gagal parse output MuMuManager: %s" % out[:160])
    if not isinstance(data, dict):
        raise RuntimeError("output MuMuManager tidak dikenali")
    return data


def list_instances():
    manager = find_mumu_manager()
    if not manager:
        log("MuMuManager.exe tidak ditemukan.")
        return 1
    data = mumu_instances(manager)
    log("%-6s %-18s %-8s %-10s %s" % ("index", "name", "running", "adb_port", "state"))
    for key in sorted(data, key=lambda k: int(k) if str(k).isdigit() else 99):
        v = data[key]
        log("%-6s %-18s %-8s %-10s %s" % (
            v.get("index", key), v.get("name", "?"),
            "yes" if v.get("is_process_started") else "no",
            v.get("adb_port", "-"), v.get("player_state", "-")))
    return 0


def resolve_device(name=None, index=None, serial=None):
    """Kembalikan (adb_serial, label, mumu_root)."""
    if serial:
        return serial, serial, None
    if name and re.match(r"^[\w.\-]+:\d+$", name):
        return name, name, None
    manager = find_mumu_manager()
    if not manager:
        raise RuntimeError("MuMuManager.exe tidak ditemukan; kasih serial adb host:port langsung")
    data = mumu_instances(manager)
    chosen = None
    if index is not None:
        chosen = data.get(str(index))
    elif name:
        for key, val in data.items():
            if str(val.get("name", "")).strip().lower() == str(name).strip().lower():
                chosen = val
                break
        if chosen is None and str(name) in data:
            chosen = data[str(name)]
    if chosen is None:
        names = ", ".join("%s (index %s)" % (v.get("name", "?"), k) for k, v in sorted(data.items()))
        raise RuntimeError("instance '%s' tidak ada. Yang tersedia: %s" % (name, names))
    label_name = chosen.get("name", "?")
    label_idx = chosen.get("index", "?")
    if not chosen.get("is_process_started") and not chosen.get("is_android_started"):
        raise RuntimeError("instance '%s' (index %s) tidak jalan" % (label_name, label_idx))
    host = chosen.get("adb_host_ip") or "127.0.0.1"
    port = chosen.get("adb_port")
    if not port:
        raise RuntimeError("adb_port belum ada untuk instance '%s' (mungkin masih start)" % label_name)
    serial = "%s:%s" % (host, port)
    root = os.path.dirname(os.path.dirname(manager))
    return serial, "MuMu '%s' (index %s) @ %s" % (label_name, label_idx, serial), root


def find_adb(mumu_root=None):
    cands = [os.environ.get("ADB")]
    if mumu_root:
        cands += [os.path.join(mumu_root, "nx_main", "adb.exe"),
                  os.path.join(mumu_root, "shell", "adb.exe"),
                  os.path.join(mumu_root, "adb.exe")]
    cands += [r"C:\Program Files\Netease\MuMuPlayerGlobal-12.0\nx_main\adb.exe",
              r"C:\Program Files\Netease\MuMuPlayerGlobal-12.0\shell\adb.exe",
              shutil.which("adb")]
    for cand in cands:
        if cand and os.path.isfile(cand):
            return cand
    raise RuntimeError("adb.exe tidak ditemukan; set env ADB ke path adb.exe")


def adb_connect(adb_path, serial):
    p = subprocess.run([adb_path, "connect", serial], capture_output=True, timeout=30)
    msg = (p.stdout + p.stderr).decode("utf-8", "replace").strip()
    for _ in range(12):
        r = subprocess.run([adb_path, "devices"], capture_output=True, timeout=30)
        txt = r.stdout.decode("utf-8", "replace")
        for line in txt.splitlines():
            if line.startswith(serial) and "\tdevice" in line:
                return True, msg
        time.sleep(0.5)
    return False, msg


class Adb(object):
    def __init__(self, path, serial):
        self.path = path
        self.serial = serial

    def run(self, args, timeout=60, binary=False):
        cmd = [self.path, "-s", self.serial] + list(args)
        p = subprocess.run(cmd, capture_output=True, timeout=timeout)
        if binary:
            return p.returncode, p.stdout
        return p.returncode, p.stdout.decode("utf-8", "replace")

    def shell(self, cmd, timeout=60):
        rc, out = self.run(["shell", cmd], timeout=timeout, binary=False)
        return out


def detect_game_display(adb):
    """Cari display Android yang top activity-nya Roblox."""
    out = adb.shell("dumpsys activity activities", timeout=60)
    cur = None
    found = None
    for line in out.splitlines():
        m = re.search(r"Display #(\d+) \(activities from top to bottom\)", line)
        if m:
            cur = int(m.group(1))
            continue
        m = re.search(r"topResumedActivity=ActivityRecord\{\S+ u\d+ ([\w.]+)/", line)
        if m and cur is not None and found is None and m.group(1) == ROBLOX_PKG:
            found = cur
    return found


def detect_display_uids(adb):
    """Map logical display id -> uniqueId 'local:NNN' (dipakai screencap -d)."""
    out = adb.shell("dumpsys display", timeout=60)
    mapping = {}
    cur = None
    for line in out.splitlines():
        m = re.match(r"\s*mDisplayId=(\d+)\s*$", line)
        if m:
            cur = int(m.group(1))
            continue
        if cur is not None and 'uniqueId "local:' in line:
            m2 = re.search(r'uniqueId "local:(\d+)"', line)
            if m2 and cur not in mapping:
                mapping[cur] = m2.group(1)
                cur = None
    return mapping


def grab(adb, uid):
    args = ["exec-out", "screencap", "-p"]
    if uid:
        args += ["-d", uid]
    rc, data = adb.run(args, timeout=30, binary=True)
    i = data.find(b"\x89PNG\r\n\x1a\n")
    if i < 0:
        raise RuntimeError("screencap gagal: %s" % data[:160].decode("utf-8", "replace"))
    return Image.open(io.BytesIO(data[i:])).convert("RGB")


def input_tap(adb, display, x, y):
    args = ["shell", "input"]
    if display:
        args += ["-d", str(display)]
    args += ["tap", str(int(x)), str(int(y))]
    return adb.run(args, timeout=30, binary=False)


def scale_point(x, y, fw, fh):
    return int(round(x * fw / float(BASE_W))), int(round(y * fh / float(BASE_H)))


# --------------------------------------------------------------------------- #
# OCR opsional untuk tombol "SKIP" generik
# --------------------------------------------------------------------------- #

class ScreenOcr(object):
    def __init__(self):
        self.ok = False
        self.tmp = os.path.join(tempfile.gettempdir(), "vbl_autoskip_ocr.png")
        try:
            import asyncio
            from winsdk.windows.media.ocr import OcrEngine
            from winsdk.windows.globalization import Language
            from winsdk.windows.graphics.imaging import BitmapDecoder
            from winsdk.windows.storage import StorageFile, FileAccessMode
        except Exception:
            return
        engine = None
        try:
            engine = OcrEngine.try_create_from_language(Language("en-US"))
        except Exception:
            engine = None
        if engine is None:
            try:
                engine = OcrEngine.try_create_from_user_profile_languages()
            except Exception:
                engine = None
        if engine is None:
            return
        self.engine = engine
        self.StorageFile = StorageFile
        self.FileAccessMode = FileAccessMode
        self.BitmapDecoder = BitmapDecoder
        self.loop = asyncio.new_event_loop()
        self.ok = True

    async def _recognize(self, path):
        f = await self.StorageFile.get_file_from_path_async(path)
        stream = await f.open_async(self.FileAccessMode.READ)
        dec = await self.BitmapDecoder.create_async(stream)
        bmp = await dec.get_software_bitmap_async()
        res = await self.engine.recognize_async(bmp)
        lines = []
        for line in res.lines:
            words = [(w.text, w.bounding_rect.x, w.bounding_rect.y,
                      w.bounding_rect.width, w.bounding_rect.height) for w in line.words]
            lines.append((line.text, words))
        return lines

    def read(self, pil_image):
        """OCR satu frame. Kembalikan list (line_text, words) atau None kalau gagal.

        words = list of (text, x, y, w, h) dalam koordinat piksel frame.
        """
        if not self.ok:
            return None
        try:
            pil_image.save(self.tmp)
            return self.loop.run_until_complete(self._recognize(self.tmp))
        except Exception:
            return None


SKIP_RE = re.compile(r"\bskip\b", re.I)
CONTINUE_RE = re.compile(r"\b(continue|next|start|begin|got it|tap to continue|tap anywhere|ok)\b", re.I)


def find_word(lines, pattern):
    """Cari kata di hasil OCR yang cocok dengan pattern.

    Kembalikan (cx, cy, line_text) atau None.
    """
    if not lines:
        return None
    for text, words in lines:
        if not pattern.search(text):
            continue
        for wt, x, y, w, h in words:
            if pattern.search(wt):
                return (x + w / 2.0, y + h / 2.0, text)
        if words:
            xs = [w[1] for w in words]
            ys = [w[2] for w in words]
            xe = [w[1] + w[3] for w in words]
            ye = [w[2] + w[4] for w in words]
            return ((min(xs) + max(xe)) / 2.0, (min(ys) + max(ye)) / 2.0, text)
    return None


# --------------------------------------------------------------------------- #
# OCR: perintah Coach Taichou / deteksi area (alur tutorial random)
# --------------------------------------------------------------------------- #

OCR_CMD_RE = re.compile(r"\b(toss|serves?|bumps?|sets?|jumps?|spikes?|blocks?|dives?)\b", re.I)
OCR_CMD_MAP = {
    "toss": "toss", "serve": "toss", "serves": "toss",
    "bump": "bump", "bumps": "bump",
    "set": "set", "sets": "set",
    "jump": "jump", "spike": "jump", "spikes": "jump", "block": "jump", "blocks": "jump",
    "dive": "dive", "dives": "dive",
}
# cmd -> (state, action, label tombol yang dicari di layar)
OCR_COMMANDS = {
    "toss": ("serve_task", "tap_toss", "TOSS"),
    "bump": ("bump_task", "tap_bump", "BUMP"),
    "set": ("set_task", "tap_set", "SET"),
    "jump": ("spike_task", "tap_jump", None),
    "dive": ("dive_task", "tap_dive", "DIVE"),
}
# Teks yang cuma muncul di UI tutorial (bukan HUD match biasa / lobby).
OCR_TUTORIAL_RE = re.compile(
    r"(\btutorial\b|\bcoach\b|\btaichou\b|choose power|it dropped|press any button"
    r"|head straight|keep playing|\bserves\b|\bsets\b|\bspikes\b|click then"
    r"|\bthen\b.*\b(toss|jump|spike|bump|set|dive)\b)",
    re.I)
OCR_LOBBY_RE = re.compile(
    r"\b(play|abilities|ability|styles|style|inventory|shop|career|clan|settings)\b", re.I)


def _ocr_first_command(lines):
    """Kata perintah pertama (urutan baris OCR) -> (cmd, (cx, cy, line, word))."""
    for text, words in lines:
        m = OCR_CMD_RE.search(text)
        if not m:
            continue
        tok = m.group(1).lower()
        cmd = OCR_CMD_MAP.get(tok)
        if not cmd:
            continue
        hit = None
        for wt, x, y, w, h in words:
            if wt.lower().strip(".,!?:;'\"") == tok:
                hit = (x + w / 2.0, y + h / 2.0, text, wt)
                break
        if hit is None and words:
            xs = [w[1] for w in words]
            ys = [w[2] for w in words]
            xe = [w[1] + w[3] for w in words]
            ye = [w[2] + w[4] for w in words]
            hit = ((min(xs) + max(xe)) / 2.0, (min(ys) + max(ye)) / 2.0, text, m.group(1))
        return cmd, hit
    return None, None


def _ocr_label_button(lines, label, height=BASE_H):
    """Cari label tombol (TOSS/SET/BUMP/DIVE) yang berdiri sendiri di bagian bawah layar.

    Baris harus persis labelnya (mis. "TOSS", "DIVE") - kata "set" di tengah kalimat
    dialog ("and set it.") tidak dianggap tombol.
    """
    if not label:
        return None
    best = None
    for text, words in lines:
        if re.sub(r"[^A-Za-z]", "", text).upper() != label.upper():
            continue
        for wt, x, y, w, h in words:
            if re.sub(r"[^A-Za-z]", "", wt).upper() != label.upper():
                continue
            cx, cy = x + w / 2.0, y + h / 2.0
            if cy >= height * 0.62 and (best is None or cy > best[1]):
                best = (cx, cy, text)
    return best


def ocr_classify(lines, cl):
    """Gabungkan hasil OCR dengan klasifikasi template (state/aksi/koordinat tap)."""
    if not lines:
        return cl
    joined = " | ".join(text for text, _ in lines)

    # 1) kata SKIP selalu prioritas (kecuali state yang memang sudah soal skip/lobby)
    if cl.state not in ("skip_prompt", "skip_button", "skip_confirm", "lobby", "transition"):
        hit = find_word(lines, SKIP_RE)
        if hit is not None:
            cx, cy, text = hit
            return Classified("skip_button", "tap_at",
                              {"x": cx, "y": cy, "text": text, "kind": "skip"}, cl.scores)
    if cl.state in ("lobby", "skip_confirm", "transition", "skip_prompt", "skip_button"):
        return cl

    tutorial_cue = OCR_TUTORIAL_RE.search(joined) is not None
    lobby_hits = set(m.group(1).lower() for m in OCR_LOBBY_RE.finditer(joined))
    is_match = (bool(re.search(r"\bhome\b", joined, re.I)) and bool(re.search(r"\baway\b", joined, re.I))) \
        or bool(re.search(r"return to lobby", joined, re.I)) \
        or (bool(re.search(r"\bbump\b", joined, re.I)) and bool(re.search(r"\bdive\b", joined, re.I)))

    if cl.state == "unknown" and len(lobby_hits) >= 4:
        return Classified("lobby", None, {}, cl.scores)
    # HUD match biasa tanpa teks tutorial -> tunggu diam sampai lobby
    if is_match and not tutorial_cue and cl.state in ("unknown", "coach_dialog", "continue_prompt"):
        return Classified("match", None, {}, cl.scores)

    if tutorial_cue:
        cmd, hit = _ocr_first_command(lines)
        if cmd is not None:
            state, action, label = OCR_COMMANDS[cmd]
            extra = {"cmd": cmd}
            bh = _ocr_label_button(lines, label) if label else None
            if bh is not None:
                extra = {"x": bh[0], "y": bh[1], "text": bh[2], "kind": "cmd", "cmd": cmd}
            return Classified(state, action, extra, cl.scores)
        hit = find_word(lines, CONTINUE_RE)
        if hit is not None and cl.state == "unknown":
            cx, cy, text = hit
            return Classified("continue_prompt", "tap_at",
                              {"x": cx, "y": cy, "text": text, "kind": "continue"}, cl.scores)
        if cl.state == "unknown":
            return Classified("coach_dialog", "tap_dialog", {}, cl.scores)
        return cl

    if cl.state == "unknown":
        hit = find_word(lines, CONTINUE_RE)
        if hit is not None:
            cx, cy, text = hit
            return Classified("continue_prompt", "tap_at",
                              {"x": cx, "y": cy, "text": text, "kind": "continue"}, cl.scores)
    return cl


# --------------------------------------------------------------------------- #
# Klasifikasi state
# --------------------------------------------------------------------------- #

def load_templates(tdir):
    tpls = {}
    for name in TEMPLATE_NAMES:
        path = os.path.join(tdir, name + ".png")
        if not os.path.isfile(path):
            raise RuntimeError("template hilang: %s" % path)
        img = cv2.imread(path, cv2.IMREAD_GRAYSCALE)
        if img is None:
            raise RuntimeError("template rusak: %s" % path)
        tpls[name] = img
    extra_skip = []
    try:
        for fn in sorted(os.listdir(tdir)):
            low = fn.lower()
            # skip_dialog* = template khusus dialog konfirmasi (dipakai di classify, bukan tombol skip generik)
            if low.startswith("skip_") and not low.startswith("skip_dialog") and low.endswith(".png"):
                img = cv2.imread(os.path.join(tdir, fn), cv2.IMREAD_GRAYSCALE)
                if img is not None:
                    extra_skip.append((fn, img))
    except OSError:
        pass
    return tpls, extra_skip


def match(gray, tpl):
    if gray.shape[0] < tpl.shape[0] or gray.shape[1] < tpl.shape[1]:
        return 0.0, (0, 0)
    res = cv2.matchTemplate(gray, tpl, cv2.TM_CCOEFF_NORMED)
    _, mx, _, loc = cv2.minMaxLoc(res)
    if mx != mx:
        return 0.0, (0, 0)
    return float(mx), loc


def classify(gray, tpls, extra_skip=()):
    scores = {}
    locs = {}
    for name, tpl in tpls.items():
        s, p = match(gray, tpl)
        scores[name] = s
        locs[name] = p
    for name, tpl in extra_skip:
        s, p = match(gray, tpl)
        scores[name] = s
        locs[name] = p

    def center_of(name):
        tpl = tpls.get(name)
        if tpl is None:
            tpl = dict(extra_skip)[name]
        x, y = locs[name]
        return x + tpl.shape[1] / 2.0, y + tpl.shape[0] / 2.0

    # 0) dialog konfirmasi "SKIP TUTORIAL - Head straight to a real match?" (SKIP / KEEP PLAYING)
    #    -> tap tombol SKIP oranye di kiri bawah dialog, JANGAN tombol SKIP TUTORIAL di pojok
    #    (tombol pojok itu masih kelihatan di belakang dialog dan cuma buka dialog ini lagi).
    if scores.get("skip_dialog", 0.0) >= SKIP_DIALOG_T:
        bx, by = locs.get("skip_dialog_btn", (0, 0))
        btn_tpl = tpls.get("skip_dialog_btn")
        if btn_tpl is not None and scores.get("skip_dialog_btn", 0.0) >= SKIP_DIALOG_BTN_T:
            cx = bx + btn_tpl.shape[1] / 2.0
            cy = by + btn_tpl.shape[0] / 2.0
        else:
            cx, cy = POINT_SKIP_CONFIRM
        return Classified("skip_confirm", "tap_at",
                          {"x": cx, "y": cy, "text": "skip_confirm", "kind": "skip"}, scores)

    # 1) skip selalu prioritas
    if scores.get("skip", 0.0) >= SKIP_T:
        return Classified("skip_prompt", "tap_center", {}, scores)
    for name, _tpl in extra_skip:
        if scores.get(name, 0.0) >= EXTRA_SKIP_T:
            cx, cy = center_of(name)
            return Classified("skip_button", "tap_at", {"x": cx, "y": cy, "text": name}, scores)
    # 2) sudah di lobby -> selesai
    if scores.get("lobby", 0.0) >= LOBBY_T:
        return Classified("lobby", None, {}, scores)
    # 3) fase serve (CHOOSE POWER / tombol TOSS)
    if scores.get("serve_title", 0.0) >= SERVE_TITLE_T or scores.get("toss_btn", 0.0) >= TOSS_T:
        return Classified("serve_task", "tap_toss", {}, scores)
    # 4) fase set ("It dropped! Stand on the spot and set it." / SETS x/3)
    if scores.get("setdlg", 0.0) >= SETDLG_T or scores.get("sets_counter", 0.0) >= SETS_T:
        return Classified("set_task", "tap_set", {}, scores)
    # 5) fase spike (SPIKE / SPIKES x/3)
    if scores.get("spike_title", 0.0) >= SPIKE_TITLE_T or scores.get("spike_counter", 0.0) >= SPIKE_COUNTER_T:
        return Classified("spike_task", "tap_jump", {}, scores)
    # 6) dialog coach lain (mis. intro) -> tap kotak dialog untuk lanjut
    if scores.get("coach", 0.0) >= COACH_T:
        return Classified("coach_dialog", "tap_dialog", {}, scores)
    # 7) layar gelap / transisi
    if float(gray.mean()) < 8.0:
        return Classified("transition", None, {}, scores)
    return Classified("unknown", None, {}, scores)


def fmt_scores(scores, names=None):
    if names is None:
        names = ("serve_title", "toss_btn", "setdlg", "sets_counter",
                 "spike_title", "spike_counter", "skip", "skip_dialog",
                 "skip_tutorial.png", "skip_tutorial2.png", "lobby", "coach")
    parts = []
    for n in names:
        if n in scores:
            parts.append("%s=%.2f" % (n, scores[n]))
    return " ".join(parts)


# --------------------------------------------------------------------------- #
# Main loop
# --------------------------------------------------------------------------- #

def main(argv=None):
    ap = argparse.ArgumentParser(
        description="Auto-skip / auto-complete tutorial Volleyball Legends di MuMu Player (ADB).")
    ap.add_argument("device", nargs="?", help="nama instance MuMu (mis. \"bot 2\") atau serial adb host:port")
    ap.add_argument("-d", "--device", dest="device_opt", help="nama instance MuMu atau serial adb")
    ap.add_argument("--index", type=int, help="index instance MuMu (alternatif nama)")
    ap.add_argument("--serial", help="serial adb langsung (mis. 127.0.0.1:16416)")
    ap.add_argument("--dry-run", action="store_true", help="hanya deteksi, jangan tap")
    ap.add_argument("--once", action="store_true", help="satu frame saja lalu keluar")
    ap.add_argument("--interval", type=float, default=0.5, help="jeda antar frame (detik), default 0.5")
    ap.add_argument("--max-seconds", type=float, default=420.0, help="batas waktu total (detik), default 420")
    ap.add_argument("--startup-wait", type=float, default=8.0,
                    help="batas tunggu UI tutorial muncul saat start (detik), default 8 (0 = cek sekali)")
    ap.add_argument("--templates", default=None, help="folder template (default: templates/ di sebelah script)")
    ap.add_argument("--classify", nargs="+", metavar="PNG", help="mode offline: klasifikasi file screenshot lalu keluar")
    ap.add_argument("--no-ocr", action="store_true", help="matikan OCR pencari tombol SKIP")
    ap.add_argument("-v", "--verbose", action="store_true", help="print skor template tiap frame")
    args = ap.parse_args(argv)

    here = os.path.dirname(os.path.abspath(__file__))
    tdir = args.templates or os.path.join(here, "templates")

    # ---- mode offline: klasifikasi screenshot
    if args.classify:
        tpls, extra_skip = load_templates(tdir)
        for path in args.classify:
            try:
                img = Image.open(path).convert("RGB")
            except Exception as exc:
                log("%-24s ERROR %s" % (os.path.basename(path), exc))
                continue
            if img.size != (BASE_W, BASE_H):
                img = img.resize((BASE_W, BASE_H), Image.BILINEAR)
            gray = cv2.cvtColor(np.asarray(img), cv2.COLOR_RGB2GRAY)
            cl = classify(gray, tpls, extra_skip)
            log("%-24s state=%-13s %s" % (os.path.basename(path), cl.state, fmt_scores(cl.scores)))
        return 0

    name = args.device_opt or args.device
    serial = args.serial
    if not name and args.index is None and not serial:
        return list_instances()

    # ---- resolve device & adb
    try:
        serial, label, mumu_root = resolve_device(name=name, index=args.index, serial=serial)
        adb_path = find_adb(mumu_root)
    except RuntimeError as exc:
        log("ERROR: %s" % exc)
        return 2
    ok, msg = adb_connect(adb_path, serial)
    if not ok:
        log("ERROR: gagal connect adb ke %s (%s)" % (serial, msg))
        return 2
    adb = Adb(adb_path, serial)
    log("device : %s" % label)
    log("adb    : %s" % adb_path)

    # ---- cari display Roblox
    disp = detect_game_display(adb)
    if disp is None:
        log("ERROR: Roblox (%s) tidak ada di foreground di device ini." % ROBLOX_PKG)
        return 3
    uids = detect_display_uids(adb)
    uid = uids.get(disp)
    if uid is None:
        log("WARN: uniqueId display %s tidak ketemu, coba screencap display default." % disp)
    log("display: logical=%s uniqueId=%s" % (disp, uid))

    try:
        tpls, extra_skip = load_templates(tdir)
    except RuntimeError as exc:
        log("ERROR: %s" % exc)
        return 2

    ocr = None
    if not args.no_ocr:
        ocr = ScreenOcr()
        if args.verbose:
            log("ocr    : %s" % ("aktif (winsdk)" if ocr.ok else "tidak tersedia (lanjut tanpa OCR)"))

    def grab_classify():
        """Screenshot + klasifikasi + OCR (dipakai gate area & loop utama)."""
        img = grab(adb, uid)
        fw, fh = img.size
        if (fw, fh) == (BASE_W, BASE_H):
            base_img = img
        else:
            base_img = img.resize((BASE_W, BASE_H), Image.BILINEAR)
        gray = cv2.cvtColor(np.asarray(base_img), cv2.COLOR_RGB2GRAY)

        cl = classify(gray, tpls, extra_skip)

        # OCR: cari tombol/tulisan SKIP generik di posisi mana pun, perintah Coach
        # Taichou random (TOSS/SET/SPIKE/BUMP/DIVE/...), prompt lanjut (NEXT/OK),
        # dan bedakan HUD match biasa dari layar tutorial.
        # State skip_confirm / lobby / transition / skip_* tidak lewat OCR (di dialog
        # konfirmasi ada judul "SKIP TUTORIAL" yang bikin OCR nyangkut ke judul).
        if ocr is not None and ocr.ok and cl.state not in ("skip_prompt", "skip_button", "skip_confirm", "lobby", "transition"):
            ocr_lines = ocr.read(base_img)
            cl = ocr_classify(ocr_lines, cl)
        return base_img, fw, fh, cl

    # ---- gate area: cuma jalan kalau layar sekarang area tutorial.
    # Lobby / match / area lain langsung berhenti tanpa aksi. State transition/
    # unknown (mis. masih loading) ditunggu sampai --startup-wait detik.
    if not args.once:
        def gate_once():
            try:
                return grab_classify()[3]
            except Exception as exc:
                log("screencap gagal saat cek area: %s" % exc)
                return None

        area, gate_state = run_area_gate(gate_once, args.startup_wait)
        if area != "tutorial":
            log("area   : %s (state=%s) - BUKAN area tutorial, script tidak jalan / tidak ada aksi."
                % (area, gate_state or "?"))
            return EXIT_NOT_TUTORIAL
        log("area   : tutorial (state=%s) - mulai auto-skip" % gate_state)

    log("mulai  : auto-skip tutorial (Ctrl+C untuk stop)")
    t0 = time.time()
    last_action = {}
    last_state = None
    unknown_since = None
    UNKNOWN_NUDGE_AFTER = 12.0   # detik state unknown berturut-turut sebelum tap nudge
    NUDGE_COOLDOWN = 5.0
    diffs = []

    while True:
        elapsed = time.time() - t0
        if elapsed > args.max_seconds:
            log("[%05.1fs] TIMEOUT %.0f detik tanpa sampai lobby. State terakhir: %s"
                % (elapsed, args.max_seconds, last_state))
            return 1

        try:
            base_img, fw, fh, cl = grab_classify()
        except Exception as exc:
            log("[%05.1fs] screencap gagal: %s" % (elapsed, exc))
            time.sleep(0.8)
            continue

        if cl.state == "unknown":
            if unknown_since is None:
                unknown_since = time.time()
        else:
            unknown_since = None

        if args.once or cl.state != last_state or args.verbose:
            line = "[%05.1fs] state=%s" % (elapsed, cl.state)
            if args.verbose:
                line += "  " + fmt_scores(cl.scores)
            log(line)
        last_state = cl.state

        if cl.state == "lobby":
            log("[%05.1fs] LOBBY terdeteksi - tutorial selesai." % elapsed)
            return 0

        if args.once:
            return 0

        # tentukan aksi
        key = None
        coords = None
        cooldown = 0.0
        desc = None
        if cl.action == "tap_at":
            x, y = cl.extra["x"], cl.extra["y"]
            key = "tap_at:%d:%d" % (int(x), int(y))
            coords = (x, y)
            cooldown = 1.0
            if cl.extra.get("kind") == "continue":
                desc = "tap prompt lanjut di (%.0f,%.0f) [%s]" % (x, y, cl.extra.get("text", ""))
            elif cl.extra.get("kind") == "cmd":
                desc = "tap tombol %s di (%.0f,%.0f) [%s]" % (
                    cl.extra.get("cmd", "aksi").upper(), x, y, cl.extra.get("text", ""))
            else:
                desc = "tap tombol SKIP di (%.0f,%.0f) [%s]" % (x, y, cl.extra.get("text", "skip"))
        elif cl.action in ACTIONS:
            (px, py), cooldown, desc = ACTIONS[cl.action]
            key = cl.action
            coords = (px, py)
        elif cl.state == "unknown" and unknown_since is not None and (time.time() - unknown_since) >= UNKNOWN_NUDGE_AFTER:
            # state tak dikenali terlalu lama (mis. popup/dialog baru yang menutupi
            # layar tutorial) -> tap kotak dialog sekali-sekali biar lanjut.
            (px, py), _cd, desc = ACTIONS["tap_dialog"]
            key = "nudge"
            cooldown = NUDGE_COOLDOWN
            coords = (px, py)
            desc = "nudge (state unknown) tap dialog"

        if key is not None:
            if time.time() - last_action.get(key, -1e9) >= cooldown:
                ax, ay = scale_point(coords[0], coords[1], fw, fh)
                if args.dry_run:
                    log("[%05.1fs]   (dry-run) mau %s @ (%d,%d)" % (elapsed, desc, ax, ay))
                else:
                    input_tap(adb, disp, ax, ay)
                    log("[%05.1fs]   -> %s @ (%d,%d)" % (elapsed, desc, ax, ay))
                last_action[key] = time.time()

        time.sleep(max(0.1, args.interval))


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        log("\nstop (Ctrl+C).")
        sys.exit(130)
