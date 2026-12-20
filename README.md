# vbl-autoskip

Script auto-skip / auto-selesai tutorial **Volleyball Legends** (Roblox). Ada dua versi:

| File | Jalan di | Cara pakai |
| --- | --- | --- |
| `vbl_autoskip.lua` | Executor (Delta / Xeno / Wave / Solara, mobile/PC) | `loadstring` (lihat di bawah) |
| `vbl_autoskip.py` | PC lewat ADB ke MuMu Player | `python vbl_autoskip.py "bot 2"` |

## Versi executor (loadstring)

Paste di executor saat sudah masuk Volleyball Legends:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Zonteru/vbl-autoskip/main/vbl_autoskip.lua"))()
```

Cara kerja (loop tiap 0.25 dtk, baca GUI game di `PlayerGui`):

1. Ada tombol / tulisan **SKIP** (termasuk cutscene "PRESS ANY BUTTON TO SKIP") → langsung ditekan / di-tap.
2. Kalau masih di tugas tutorial dan skip tidak muncul → kerjakan otomatis:
   - `CHOOSE POWER` / `SERVES x/3` / tombol `TOSS` → click tombol TOSS
   - "It dropped! ... set it." / `SETS x/3` → click tombol SET
   - `SPIKE` / `SPIKES x/3` → tap JUMP (`TouchGui.JumpButton`, fallback `Humanoid.Jump`) tiap ±1.4 dtk
   - dialog Coach Taichou lain / prompt "continue" → tap kotak dialog / tengah layar
3. Berhenti sendiri begitu layar lobby utama terdeteksi (Play, Abilities, Styles, Shop, ...).

Tekan tombol = `firesignal(MouseButton1Click / Activated)` ke tombol GUI game (kalau
tidak ada handler, fallback tap sintetis). Tap sintetis = `VirtualUser:ClickButton1` →
`VirtualInputManager` → `mouse1click` (yang tersedia di executor).

Kontrol di console executor:

| Perintah | Arti |
| --- | --- |
| `getgenv().VblAutoskip.state` | state terakhir (`serve_task`, `set_task`, `spike_task`, `skip_prompt`, `lobby`, ...) |
| `getgenv().VblAutoskip.dump()` | print semua text/tombol yang terbaca script |
| `getgenv().VblAutoskip.stop()` | stop loop |
| `getgenv().VblAutoskipConfig = { poll = 0.25, maxSeconds = 600, verbose = true }` | override config (set sebelum loadstring) |
| `getgenv().VblAutoskipTap = function(x, y) ... end` | tap sintetis custom (set sebelum loadstring) |

Test mock (Luau CLI): `powershell -File D:\testing\vbl-autoskip\test\run.ps1` — 41 check
semua lolos (state, click tombol, fallback tap, JumpButton, Humanoid.Jump, skip cutscene/tombol,
teks tip loading diabaikan, nudge, lobby). **Belum diuji live di executor** (di MuMu bot 2 / bot 3
tidak ada executor terpasang); kalau ada layar yang tidak kebaca, jalankan
`getgenv().VblAutoskip.dump()` lalu kirim outputnya.

---

## Versi ADB / MuMu (Python)

Dijalankan dari PC lewat ADB. Nyambung ke instance MuMu berdasarkan **nama**
(mis. `bot 2`), lalu loop terus-menerus:

1. Ambil screenshot display Android tempat Roblox tampil.
2. Klasifikasi layar lewat template matching (OpenCV) + OCR opsional (Windows OCR).
3. Kalau ada tombol/tulisan **SKIP** → langsung di-tap.
4. Kalau masih di tugas tutorial dan skip tidak muncul → tap tombol yang dibutuhkan
   sampai selesai (TOSS → SET → JUMP/SPIKE ×3).
5. Berhenti sendiri begitu layar lobby utama terdeteksi (tombol Play hijau di kiri bawah).

## Kebutuhan

- Windows + MuMu Player 12 (terinstall di `C:\Program Files\Netease\MuMuPlayer*`, atau set env `MUMU_MANAGER` ke `MuMuManager.exe`).
- `adb.exe` dari MuMu (dicari otomatis di folder MuMu; atau set env `ADB`).
- Python 3.10+ dengan paket:
  ```
  pip install opencv-python numpy pillow
  pip install winsdk        # opsional: OCR Windows (deteksi tulisan SKIP di posisi mana pun)
  ```

## Cara pakai

```powershell
# lihat daftar instance MuMu (nama, index, status, adb_port)
python D:\testing\vbl-autoskip\vbl_autoskip.py

# jalankan untuk instance bernama "bot 2" (Roblox harus di foreground / display yang aktif)
python D:\testing\vbl-autoskip\vbl_autoskip.py "bot 2"

# alternatif: langsung ke serial adb, atau lewat index MuMu
python D:\testing\vbl-autoskip\vbl_autoskip.py --serial 127.0.0.1:16416
python D:\testing\vbl-autoskip\vbl_autoskip.py --index 1

# cek state sekali saja tanpa tap (aman untuk device yang sedang dipakai)
python D:\testing\vbl-autoskip\vbl_autoskip.py "bot 2" --once -v

# simulasi: deteksi + log rencana tap, tanpa benar-benar tap
python D:\testing\vbl-autoskip\vbl_autoskip.py "bot 2" --dry-run --max-seconds 30

# klasifikasi offline file screenshot (tidak perlu device)
python D:\testing\vbl-autoskip\vbl_autoskip.py --classify D:\testing\vbl_research\s4b.png
```

Stop kapan saja dengan `Ctrl+C`.

### Opsi

| Opsi | Arti |
| --- | --- |
| `device` (posisi) / `-d`, `--device` | Nama instance MuMu (mis. `"bot 2"`) atau serial `host:port` |
| `--index N` | Pilih instance berdasarkan index MuMu |
| `--serial host:port` | Langsung pakai serial adb (lewati MuMuManager) |
| `--dry-run` | Deteksi dan log rencana tap, tidak mengirim tap |
| `--once` | Satu frame lalu keluar (exit 0; lihat baris `state=...` di log) |
| `--interval DETIK` | Jeda antar frame, default `0.5` |
| `--max-seconds DETIK` | Batas total waktu, default `420` (7 menit) |
| `--templates FOLDER` | Folder template lain (default `templates/` di sebelah script) |
| `--classify PNG [PNG ...]` | Mode offline: klasifikasi file screenshot lalu keluar |
| `--no-ocr` | Matikan OCR Windows (hanya template matching) |
| `-v`, `--verbose` | Tampilkan skor semua template tiap frame + status OCR |

Kode keluar: `0` = lobby tercapai (selesai) / `--once`, `1` = timeout `--max-seconds`,
`2` = gagal setup (MuMu/adb/template), `3` = Roblox tidak ada di foreground, `130` = Ctrl+C.

## Alur tutorial yang ditangani

Diukur langsung di MuMu Android 15 (Roblox tampil di display logis #2, layar 1280×720):

| Layar | State | Aksi |
| --- | --- | --- |
| `CHOOSE POWER` / gauge Hit Power / tombol TOSS | `serve_task` | tap TOSS `(634, 658)` |
| Coach Taichou: "It dropped! Stand on the spot and set it." / `SETS x/3` | `set_task` | tap SET `(634, 655)` |
| Judul `SPIKE` / `SPIKES x/3` / tombol JUMP–SPIKE | `spike_task` | tap JUMP `(1150, 650)` tiap ±1.4 dtk; 1 tap = 1 spike, 3× → layar gelap |
| Layar gelap / loading | `transition` | tunggu |
| Cutscene "PRESS ANY BUTTON TO SKIP" | `skip_prompt` | tap tengah `(640, 360)` |
| Tombol/tulisan "SKIP/Skip" lain (via OCR) | `skip_button` | tap posisi kata "skip" |
| Dialog Coach Taichou lain | `coach_dialog` | tap kotak dialog `(640, 470)` |
| Lobby utama (tombol Play hijau kiri-bawah) | `lobby` | selesai, exit 0 |
| Tidak dikenali | `unknown` | tunggu; kalau kata NEXT/OK/CONTINUE/START/BEGIN terlihat via OCR → tap; kalau >12 dtk tetap unknown → tap nudge `(640, 470)` tiap 5 dtk |

Semua koordinat di atas relatif layar 1280×720 dan di-scale otomatis kalau ukuran
screenshot berbeda.

## Kalau muncul tombol SKIP baru yang tidak terdeteksi

Simpan crop tombol itu (dari screenshot 1280×720) ke folder `templates/` dengan nama
berawalan `skip_` (contoh `templates/skip_tutorial.png`). Script otomatis memuat semua
`templates/skip_*.png`, mencocokkannya tiap frame (threshold 0.78), lalu tap titik tengah
match-nya.

Template bawaan:

| File | Isi |
| --- | --- |
| `serve_title.png`, `toss_btn.png` | judul CHOOSE POWER & tombol TOSS |
| `setdlg.png`, `coach.png`, `sets_counter.png` | dialog set, papan nama Coach Taichou, counter SETS |
| `spike_title.png`, `spike_counter.png` | judul SPIKE & counter SPIKES |
| `skip.png` | teks "PRESS ANY BUTTON TO SKIP" |
| `lobby.png` | tombol Play di lobby |

## Cara kerja teknis (ringkas)

- **Cari device**: `MuMuManager.exe info -v all` → ambil `name` cocok → `adb_host_ip:adb_port` → `adb connect`.
- **Cari display game**: `dumpsys activity activities` cari `Display #N` yang `topResumedActivity`-nya `com.roblox.client`.
  Di MuMu Android 15 Roblox jalan di display sekunder (logis #2), bukan display 0.
- **Screenshot**: `adb exec-out screencap -p -d <uniqueId>` (uniqueId display diambil dari `dumpsys display`).
  Output adb bisa diawali baris peringatan teks sebelum signature PNG → dipotong di `\x89PNG`.
- **Tap**: `adb shell input -d <display_logis> tap X Y`.
- **Klasifikasi**: `cv2.matchTemplate` TM_CCOEFF_NORMED (grayscale) untuk 9 template.
  Tinggi: skip ≥ 0.80, lobby ≥ 0.80, serve ≥ 0.70/0.72, set ≥ 0.72/0.66, spike ≥ 0.80/0.64, coach ≥ 0.78.
  (Pada screenshot uji: template cocok 0.98–1.00, state lain maksimal ~0.61.)
- **OCR (opsional)**: Windows OCR `en-US` via paket `winsdk`. Mencari kata `skip`
  (regex `\bskip\b`) di semua state non-lobby, dan prompt lanjut (`continue|next|start|begin|got it|tap to continue|tap anywhere|ok`)
  hanya saat state `unknown`. Kalau `winsdk`/OCR tidak tersedia, script jalan terus tanpa OCR.
- **Cooldown tap**: TOSS 6 dtk, SET 2 dtk, JUMP 1.4 dtk, skip 1 dtk, dialog 1.5 dtk.

## Status verifikasi

- Klasifikasi offline: 19 screenshot asli dari sesi tutorial bot 2 (`D:\testing\vbl_research\`)
  terklasifikasi benar semua (serve_task / set_task / spike_task / transition / skip_prompt / lobby / unknown),
  tanpa false positive OCR.
- Live di bot 2 (`127.0.0.1:16416`): resolusi device, deteksi display (`logical=2`),
  `screencap`, klasifikasi, dan loop (`--once`, `--dry-run`, termasuk nudge) sudah diuji.
- **Belum diuji**: satu run penuh ujung-ke-ujung di akun yang baru mulai tutorial, karena
  saat script dibuat tutorial bot 2 dan bot 3 sudah selesai (bot 2 sekarang di match).
  Jalankan pertama kali dengan `--dry-run` untuk memastikan state terbaca, lalu tanpa `--dry-run`.
