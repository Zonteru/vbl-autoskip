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

0. **Auto-deteksi area saat start**: cuma jalan kalau layar sekarang area tutorial (teks/tombol
   tutorial, dialog coach, cutscene, hint, counter `SERVES/SETS/SPIKES`, tombol SKIP terdeteksi).
   Di lobby / match / area lain script **tidak melakukan tap/click apa pun** dan langsung berhenti
   (`getgenv().VblAutoskip.area` = `"lobby"` / `"other"`). Layar `other` (loading/transisi) dicek
   ulang tiap 0.5 dtk sampai `CONFIG.startupWait` (default 8 dtk); kalau tetap bukan tutorial → berhenti.
1. Dialog konfirmasi **"Head straight to a real match?"** → click tombol **SKIP** oranye di dialog.
   (Tidak pernah click KEEP PLAYING, judul dialog "SKIP TUTORIAL", atau tombol SKIP TUTORIAL di belakang dialog.)
2. Tombol **"SKIP TUTORIAL"** (pojok kanan atas / tengah atas layar) atau cutscene "PRESS ANY BUTTON TO SKIP" → click / tap tengah layar.
3. **Tutorialnya random** — script mengikuti apa pun yang diperintah Coach Taichou / hint pill.
   Kata perintah pertama di teks instruksi yang menang (`TOSS then JUMP then SPIKE to serve` → TOSS,
   `It dropped! ... set it.` → SET, `SPIKES 2/3` → JUMP, `BUMP! ...` → BUMP, `DIVE! ...` → DIVE):
   - `TOSS` / `SERVES x/3` / `CHOOSE POWER` → click tombol TOSS (fallback tap `(634, 658)`)
   - `BUMP!` / `DIVE!` / `SET!` di arena bot tutorial → click tombol HUD yang sesuai
     (BUMP / SET / DIVE; fallback tap `(543, 670)` / `(634, 655)` / `(743, 670)`)
   - "It dropped! ... set it." / `SETS x/3` → click tombol SET
   - `SPIKE` / `JUMP` / `SPIKES x/3` → tap JUMP (`TouchGui.JumpButton`, fallback `Humanoid.Jump`) tiap ±1.4 dtk
   - dialog Coach Taichou / "tap anywhere" / "CLICK TO CONTINUE" / `NEXT` → click tombol
     NEXT/OK/CONTINUE kalau ada, kalau tidak tap kotak dialog `(640, 470)` / tengah layar `(640, 360)`
   Tombol yang diklik = tombol asli di `PlayerGui` (cari dari text/nama); titik tap referensi cuma fallback.
4. Layar HUD match biasa (`HOME`–`AWAY`, `BUMP SET DIVE`, `RETURN TO LOBBY`, tanpa teks tutorial) →
   state `match`: diam menunggu sampai lobby, tidak ada tap/nudge.
5. Berhenti sendiri begitu layar lobby utama terdeteksi (Play, Abilities, Styles, Inventory, Shop, Career, Clan, Settings).

Alur skip yang terverifikasi live (MuMu bot 2, 20 Des 2026): tap **SKIP TUTORIAL** →
dialog `SKIP TUTORIAL / Head straight to a real match?` → tap **SKIP** oranye →
layar loading + tip → cutscene "PRESS ANY BUTTON TO SKIP" → real match → lobby
(bar Play / Abilities / Styles / Inventory / Shop / Career / Clan / Settings; popup Starter Pack boleh muncul).

Tekan tombol = `firesignal(MouseButton1Click / Activated)` ke tombol GUI game (kalau
tidak ada handler, fallback tap sintetis). Tap sintetis = `VirtualUser:ClickButton1` →
`VirtualInputManager` → `mouse1click` (yang tersedia di executor).

Kontrol di console executor:

| Perintah | Arti |
| --- | --- |
| `getgenv().VblAutoskip.state` | state terakhir (`skip_confirm`, `skip_button`, `skip_prompt`, `serve_task`, `bump_task`, `set_task`, `dive_task`, `spike_task`, `coach_dialog`, `continue_prompt`, `match`, `lobby`, ...) |
| `getgenv().VblAutoskip.area` | hasil auto-deteksi area saat start: `"tutorial"` / `"lobby"` / `"other"` |
| `getgenv().VblAutoskip.detectArea()` | cek area sekarang tanpa aksi → `area, sampleText` |
| `getgenv().VblAutoskip.dump()` | print semua text/tombol yang terbaca script |
| `getgenv().VblAutoskip.stop()` | stop loop |
| `getgenv().VblAutoskipConfig = { poll = 0.25, maxSeconds = 600, startupWait = 8, verbose = true }` | override config (set sebelum loadstring) |
| `getgenv().VblAutoskipTap = function(x, y) ... end` | tap sintetis custom (set sebelum loadstring) |

Test mock (Luau CLI):

```powershell
powershell -File D:\testing\vbl-autoskip\test\run.ps1                  # 76 check suite utama
powershell -File D:\testing\vbl-autoskip\test\run.ps1 -Scenario lobby  # start di lobby -> berhenti tanpa aksi
powershell -File D:\testing\vbl-autoskip\test\run.ps1 -Scenario match  # start di match -> tunggu 8 dtk lalu berhenti
powershell -File D:\testing\vbl-autoskip\test\run.ps1 -Scenario late   # start loading -> lalu tutorial -> jalan
powershell -File D:\testing\vbl-autoskip\test\run.ps1 -Scenario botmatch # arena bot tutorial: BUMP/SET/DIVE lalu banner skip
```

Semua lolos (76 + 6 + 7 + 6 + 13 check): state, click tombol, fallback tap, JumpButton,
Humanoid.Jump, skip cutscene/tombol, banner SKIP TUTORIAL → dialog konfirmasi → click SKIP oranye
(KEEP PLAYING tidak pernah disentuh, judul dialog tidak dipilih), fallback tap `(540,513)` kalau
tombol tanpa handler, teks tip loading diabaikan, nudge, perintah BUMP/SET/DIVE di arena bot
tutorial, tombol NEXT untuk continue, dialog coach tanpa kata perintah, state `match` diam, lobby.
**Belum diuji live di executor** (di MuMu bot 2 / bot 3 tidak ada executor terpasang; alur skip-nya
sendiri sudah diverifikasi live lewat ADB di bot 2); kalau ada layar yang tidak kebaca, jalankan
`getgenv().VblAutoskip.dump()` lalu kirim outputnya.

---

## Versi ADB / MuMu (Python)

Dijalankan dari PC lewat ADB. Nyambung ke instance MuMu berdasarkan **nama**
(mis. `bot 2`), lalu loop terus-menerus:

1. **Auto-deteksi area saat start** (`--startup-wait`, default 8 dtk): kalau layar sekarang
   BUKAN area tutorial (lobby, match, atau layar lain) → script **berhenti tanpa tap/click apa pun**
   dengan exit code `4`. Layar loading/unknown dicek ulang tiap 0.5 dtk sampai batas tunggu.
   Kalau area tutorial (termasuk dialog konfirmasi / cutscene skip / arena bot tutorial) → jalan.
2. Ambil screenshot display Android tempat Roblox tampil.
3. Klasifikasi layar lewat template matching (OpenCV) + OCR opsional (Windows OCR).
4. Dialog konfirmasi "Head straight to a real match?" → tap tombol SKIP oranye.
   Tombol "SKIP TUTORIAL" / tulisan **SKIP** → langsung di-tap.
5. Kalau masih di tugas tutorial dan skip tidak muncul → tunggu, lalu ikuti perintah
   Coach Taichou yang random: kata perintah pertama di teks instruksi yang menang
   (`TOSS then JUMP then SPIKE to serve` → TOSS, `It dropped! ... set it.` → SET,
   `BUMP! ...` → BUMP, `DIVE! ...` → DIVE, `SPIKES 2/3` → JUMP). Tombol yang dicari lewat OCR
   (label tombol berdiri sendiri di bagian bawah layar) atau titik referensi tetap.
   Prompt lanjut (`NEXT`/`OK`/`CLICK TO CONTINUE`) → tap katanya.
6. Layar HUD match biasa (`HOME`–`AWAY`, `BUMP SET DIVE`, `RETURN TO LOBBY`, tanpa teks tutorial)
   → state `match`: diam menunggu sampai lobby, tidak tap apa pun.
7. Berhenti sendiri begitu layar lobby utama terdeteksi (state `lobby`, exit 0).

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
| `--startup-wait DETIK` | Batas tunggu UI tutorial muncul saat start, default `8` (`0` = cek sekali); lewat dari ini & bukan tutorial → exit 4 |
| `--templates FOLDER` | Folder template lain (default `templates/` di sebelah script) |
| `--classify PNG [PNG ...]` | Mode offline: klasifikasi file screenshot lalu keluar |
| `--no-ocr` | Matikan OCR Windows (hanya template matching) |
| `-v`, `--verbose` | Tampilkan skor semua template tiap frame + status OCR |

Kode keluar: `0` = lobby tercapai (selesai) / `--once`, `1` = timeout `--max-seconds`,
`2` = gagal setup (MuMu/adb/template), `3` = Roblox tidak ada di foreground,
`4` = start di area bukan tutorial (tidak ada aksi sama sekali), `130` = Ctrl+C.

## Alur tutorial yang ditangani

Diukur langsung di MuMu Android 15 (Roblox tampil di display logis #2, layar 1280×720):

| Layar | State | Aksi |
| --- | --- | --- |
| Dialog "SKIP TUTORIAL / Head straight to a real match?" (tombol SKIP oranye + KEEP PLAYING hijau) | `skip_confirm` | tap tombol SKIP oranye (dicari via template; fallback `(540, 513)`); KEEP PLAYING tidak pernah disentuh |
| Tombol "SKIP TUTORIAL" (pojok kanan atas di bot 3, tengah atas di bot 2 — HUD Roblox mobile beda layout) | `skip_button` | tap titik tengah template yang cocok |
| `CHOOSE POWER` / gauge Hit Power / tombol TOSS | `serve_task` | tap TOSS `(634, 658)` |
| Coach Taichou: "It dropped! Stand on the spot and set it." / `SETS x/3` | `set_task` | tap SET `(634, 655)` |
| Judul `SPIKE` / `SPIKES x/3` / tombol JUMP–SPIKE | `spike_task` | tap JUMP `(1150, 650)` tiap ±1.4 dtk; 1 tap = 1 spike, 3× → layar gelap |
| Layar gelap / loading + tip | `transition` | tunggu |
| Cutscene "PRESS ANY BUTTON TO SKIP" | `skip_prompt` | tap tengah `(640, 360)` |
| Tombol/tulisan "SKIP/Skip" lain (via OCR) | `skip_button` | tap posisi kata "skip" |
| Coach Taichou: "BUMP! ..." / `BUMP` di HUD arena bot tutorial | `bump_task` | OCR: tap label BUMP di bawah layar; fallback `(543, 670)` (Lua: click tombolnya) |
| Coach Taichou: "DIVE! ..." | `dive_task` | OCR: tap label DIVE di bawah layar; fallback `(743, 670)` (Lua: click tombolnya) |
| Dialog Coach Taichou lain (tanpa kata perintah) | `coach_dialog` | tap kotak dialog `(640, 470)` |
| Prompt lanjut `NEXT`/`OK`/`CLICK TO CONTINUE` | `continue_prompt` | tap posisi katanya via OCR (kalau tidak ketemu → tap tengah) |
| HUD match biasa tanpa teks tutorial (HOME–AWAY, BUMP/SET/DIVE, RETURN TO LOBBY) | `match` | diam, tidak tap, tunggu lobby |
| Lobby utama (bar Play/Abilities/Styles/Inventory/Shop/Career/Clan/Settings) | `lobby` | selesai, exit 0 |
| Tidak dikenali | `unknown` | tunggu; kalau >12 dtk tetap unknown → tap nudge `(640, 470)` tiap 5 dtk |

Kata perintah yang dikenali (OCR): `TOSS`, `SERVE(S)`, `BUMP(S)`, `SET(S)`, `JUMP`, `SPIKE(S)`,
`BLOCK(S)`, `DIVE(S)`. Yang menang = kata perintah paling awal di teks instruksi (label lepas,
bukan isi tombol HUD). Cue tutorial untuk auto-deteksi area: kata `tutorial`, `coach`, `taichou`,
`serves/sets/spikes`, `choose power`, `it dropped`, `press any button`, `head straight`,
`keep playing`, `click then`, `... then ...` + kata aksi, `tap anywhere`.

Semua koordinat di atas relatif layar 1280×720 dan di-scale otomatis kalau ukuran
screenshot berbeda.

Setelah dialog SKIP dikonfirmasi, alur live-nya: layar loading + tip ("TIP: The receiving team
can't block or spike a serve.") → cutscene "PRESS ANY BUTTON TO SKIP" → real match → lobby
(popup Starter Pack boleh muncul di tengah, lobby tetap kedeteksi).

## Kalau muncul tombol SKIP baru yang tidak terdeteksi

Simpan crop tombol itu (dari screenshot 1280×720) ke folder `templates/` dengan nama
berawalan `skip_` (contoh `templates/skip_tutorial.png`). Script otomatis memuat semua
`templates/skip_*.png` (kecuali `skip_dialog*`), mencocokkannya tiap frame (threshold 0.78),
lalu tap titik tengah match-nya. Kalau HUD pindah posisi (layout Roblox mobile beda), tambah
crop baru dengan nama `skip_*.png` lain.

Template bawaan:

| File | Isi |
| --- | --- |
| `serve_title.png`, `toss_btn.png` | judul CHOOSE POWER & tombol TOSS |
| `setdlg.png`, `coach.png`, `sets_counter.png` | dialog set, papan nama Coach Taichou, counter SETS |
| `spike_title.png`, `spike_counter.png` | judul SPIKE & counter SPIKES |
| `skip.png` | teks "PRESS ANY BUTTON TO SKIP" |
| `skip_tutorial.png` | tombol "SKIP TUTORIAL" layout bot 3 (pojok kanan atas, 182×46) |
| `skip_tutorial2.png` | tombol "SKIP TUTORIAL" layout bot 2 (tengah atas, 156×40, HUD dengan topbar Roblox) |
| `skip_dialog.png` | teks dialog konfirmasi "Head straight to a real match?" |
| `skip_dialog_btn.png` | tombol SKIP oranye di dialog (crop 176×70, tengah `(540, 513)`) |
| `lobby.png` | bar menu lobby (Play/Abilities/...) |

## Cara kerja teknis (ringkas)

- **Cari device**: `MuMuManager.exe info -v all` → ambil `name` cocok → `adb_host_ip:adb_port` → `adb connect`.
- **Cari display game**: `dumpsys activity activities` cari `Display #N` yang `topResumedActivity`-nya `com.roblox.client`.
  Di MuMu Android 15 Roblox jalan di display sekunder (logis #2), bukan display 0.
- **Screenshot**: `adb exec-out screencap -p -d <uniqueId>` (uniqueId display diambil dari `dumpsys display`).
  Output adb bisa diawali baris peringatan teks sebelum signature PNG → dipotong di `\x89PNG`.
- **Tap**: `adb shell input -d <display_logis> tap X Y`.
- **Klasifikasi**: `cv2.matchTemplate` TM_CCOEFF_NORMED (grayscale) untuk 11 template.
  Urutan cek: dialog konfirmasi (`skip_dialog` ≥ 0.72 → tap `skip_dialog_btn` ≥ 0.70, fallback `(540, 513)`) →
  `skip` ≥ 0.74 → `skip_*` ≥ 0.78 → lobby ≥ 0.80 → serve ≥ 0.70/0.72 → set ≥ 0.72/0.66 →
  spike ≥ 0.80/0.64 → coach ≥ 0.78.
  (Pada screenshot uji: template cocok 0.94–1.00, state lain maksimal ~0.53; cutscene skip kena 0.79
  waktu teksnya kepotong sidebar MuMu, makanya threshold skip diturunkan ke 0.74.)
- **OCR (opsional)**: Windows OCR `en-US` via paket `winsdk`. Di semua state non-lobby/non-transition:
  cari `skip` (regex `\bskip\b`) → tap posisinya. Lalu digabung dengan klasifikasi template
  (`ocr_classify`): deteksi cue tutorial + perintah pertama (`_ocr_first_command`), cari label tombol
  berdiri sendiri di bawah layar (`TOSS`/`SET`/`BUMP`/`DIVE`), deteksi lobby via ≥4 kata menu, dan
  HUD match tanpa teks tutorial → `match`. Prompt lanjut (`continue|next|start|begin|got it|tap to
  continue|tap anywhere|ok`) dipakai saat state `unknown` atau cue tutorial tanpa perintah.
  Saat `skip_confirm` OCR dimatikan (judul dialognya juga bertuliskan "SKIP TUTORIAL" — dulu OCR
  malah nyangkut ke judul dialog). Kalau `winsdk`/OCR tidak tersedia, script jalan terus tanpa OCR
  (perintah random BUMP/DIVE yang tidak ada templatenya tidak akan kebaca — pasang `winsdk`).
- **Cooldown tap**: TOSS 6 dtk, SET 2 dtk, BUMP/DIVE 1.2 dtk, JUMP 1.4 dtk, skip/tap_at 1 dtk, dialog 1.5 dtk.
- **Auto-deteksi area** (`run_area_gate`): `area_of(cl)` → `tutorial` untuk state
  `TUTORIAL_STATES`, `lobby` untuk `lobby`, sisanya `other`. `other` diulang tiap 0.5 dtk sampai
  `--startup-wait` habis; hasil bukan `tutorial` → exit 4 tanpa aksi. `--once` melewati gate.

## Status verifikasi

- Klasifikasi offline: 29 screenshot asli dari sesi tutorial bot 2/bot 3 (`D:\testing\vbl_research\`)
  terklasifikasi benar semua (serve_task / set_task / spike_task / transition / skip_prompt /
  skip_button / skip_confirm / lobby / unknown), tanpa false positive OCR.
- Live di bot 2 (`127.0.0.1:16416`): resolusi device, deteksi display (`logical=2`),
  `screencap`, klasifikasi, loop, dan alur skip penuh sudah diuji: tap banner SKIP TUTORIAL
  `(640,74)` → dialog terbuka → tap tombol SKIP oranye `(540,513)` → loading tip → cutscene
  "PRESS ANY BUTTON TO SKIP" → real match → lobby (terdeteksi `state=lobby`, script exit 0).
- Layout HUD beda per device: bot 3 (fullscreen, tanpa sidebar) tombol SKIP TUTORIAL di pojok
  kanan atas `(1094–1272, 9–52)`; bot 2 (topbar Roblox mobile + sidebar MuMu) di tengah atas
  `(562–718, 54–94)`. Dua-duanya sudah ada template-nya (`skip_tutorial.png` & `skip_tutorial2.png`).
- **Belum diuji**: satu run penuh ujung-ke-ujung `python vbl_autoskip.py "bot 2"` mulai dari
  tutorial fresh sampai exit 0 (bagian-bagiannya sudah diuji live semua; kombinasi loop-nya
  belum diulang di tutorial yang baru di-reset). Jalankan pertama kali dengan `--dry-run` untuk
  memastikan state terbaca, lalu tanpa `--dry-run`.
- **Auto-deteksi area** (offline, 13 check `test_gate.py` + 29 screenshot asli lewat `ocr_classify`):
  layar tutorial (serve/dialog/banner/cutscene) → `tutorial`; lobby → `lobby`; match/black/loading →
  `other`; loading lalu tutorial → `tutorial`; loading terus sampai `--startup-wait` → `other`
  (16× tunggu). Skenario OCR sintetis (perintah BUMP/DIVE/SET, hint `TOSS then ...`, HUD match,
  lobby via OCR) semua lolos.
- **Belum diuji live**: variasi tutorial random yang baru (arena main bareng bot tutorial dengan
  perintah BUMP/DIVE, cutscene awal yang minta click, dsb) — semua instance MuMu sedang mati saat
  perubahan ini dibuat, jadi generalisasi perintah baru diverifikasi lewat mock/OCR offline.
  Kalau ada layar random yang belum kebaca: kirim screenshot 1280×720 (atau `VblAutoskip.dump()`
  untuk versi Lua) supaya cue/perintahnya ditambahkan.
