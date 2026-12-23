--[[
    VBL Autoskip - Volleyball Legends (auto-skip / auto-selesai tutorial)
    Single-file Luau script. No key, no external dependencies.

    Use in Delta / Xeno / Wave / Solara and similar executors while in Volleyball Legends:
        loadstring(game:HttpGet("https://raw.githubusercontent.com/Zonteru/vbl-autoskip/main/vbl_autoskip.lua"))()

    How it works (loop every CONFIG.poll seconds, reads the game's own PlayerGui):
        * START: auto-detects the area first. Only runs if the current screen is the
          tutorial (tutorial texts/dialog/cutscene/hint detected). In lobby / match /
          any other area the script does nothing at all and stops
          (API.area = "lobby"/"other").
        * confirm dialog "Head straight to a real match?"  -> click its orange SKIP button
          (never KEEP PLAYING, never the dialog title / the banner behind it)
        * "SKIP TUTORIAL" banner button / "PRESS ANY BUTTON TO SKIP" -> press it (or tap screen center)
        * the tutorial flow is random, so the script follows whatever Coach Taichou /
          the hint pill says. First command word in the instruction text wins:
            TOSS / SERVE x/3 / CHOOSE POWER        -> click TOSS button
            BUMP / DIVE / SET / SPIKE (match HUD)  -> click the matching action button
            "It dropped! ... set it." / SETS x/3   -> click SET button
            SPIKE / JUMP / SPIKES x/3              -> tap JUMP (TouchGui JumpButton / Humanoid.Jump)
          the real button on screen is clicked when found (by text/name in PlayerGui);
          otherwise a reference tap point is used.
        * coach dialog / "tap anywhere" / "CLICK TO CONTINUE" / NEXT -> click the
          NEXT/OK/CONTINUE button if present, else tap dialog / center
        * real match HUD (HOME - AWAY, BUMP SET DIVE, RETURN TO LOBBY, no tutorial text)
          -> wait quietly, no taps, until lobby
        * lobby UI (Play, Abilities, Styles, Shop, ...)       -> done, script stops by itself

    Live skip flow on Volleyball Legends (verified on MuMu bot 2, 2026-12-20):
        tap "SKIP TUTORIAL" banner -> dialog "SKIP TUTORIAL / Head straight to a real match?"
        -> tap orange "SKIP" -> loading tip -> cutscene "PRESS ANY BUTTON TO SKIP"
        -> real match -> lobby (Play / Abilities / Styles / ... bar). Never tap KEEP PLAYING.

    Console controls (executor):
        getgenv().VblAutoskip.state     -- last detected state
        getgenv().VblAutoskip.area      -- area detected at start: "tutorial" | "lobby" | "other"
        getgenv().VblAutoskip.stopReason -- "lobby" | "not_tutorial" | "timeout" | "stop"
        getgenv().VblAutoskip.lastAction -- { key, desc, how, at } aksi terakhir yang berhasil
        getgenv().VblAutoskip.heartbeat -- os.time() terakhir loop hidup (deteksi sesi basi)
        getgenv().VblAutoskip.dump()    -- print every text/button the script can see
        getgenv().VblAutoskip.detectArea() -- cek area sekarang tanpa aksi ("tutorial"/"lobby"/"other", sample text)
        getgenv().VblAutoskip.stop()    -- stop the loop
        getgenv().VblAutoskip.destroyStatus() -- hapus panel status di layar
    Status panel (on-screen, small, pojok kiri atas): shows version, area, state,
    aksi terakhir, dan alasan berhenti. Panel ditandai attribute "VblAutoskipUi"
    dan tidak pernah ikut dibaca scanUi/classify.
    Optional overrides before loadstring:
        getgenv().VblAutoskipConfig = { poll = 0.25, maxSeconds = 600, verbose = true, startupWait = 30, statusGui = true }
        getgenv().VblAutoskipTap = function(x, y) ... end   -- custom synthetic tap
    Reload aman: loadstring ulang otomatis mengambil alih kalau sesi lama sudah
    tidak heartbeat (mis. error / hang). Sesi lama yang masih hidup ditolak.
]]

local function main()
local CONFIG = {
    poll = 0.25,                 -- seconds between UI scans
    maxSeconds = 600,            -- 0 = no timeout
    tossCooldown = 6.0,
    setCooldown = 2.0,
    bumpCooldown = 1.2,
    diveCooldown = 1.2,
    spikeCooldown = 1.4,         -- JUMP -> stay airborne -> auto spike
    skipCooldown = 1.0,
    confirmCooldown = 1.2,       -- tombol SKIP oranye di dialog konfirmasi
    dialogCooldown = 1.5,
    unknownNudgeAfter = 12.0,    -- unknown state for this long -> tap dialog once in a while
    nudgeCooldown = 5.0,
    startupWait = 30.0,          -- auto-deteksi area saat start: tunggu UI tutorial max sekian detik
    heartbeatStale = 4.0,        -- sesi lama dianggap mati kalau heartbeat lebih tua dari ini (dtk)
    statusGui = true,            -- panel status on-screen
    statusHideOnDone = true,     -- sembunyikan panel 6 dtk setelah sampai lobby
    verbose = false,
}

local VERSION = "v3"
local BASE_W, BASE_H = 1280, 720   -- reference layout (screenshots were 1280x720)

-- Reference tap points on the 1280x720 layout (scaled to the real viewport).
local POINT = {
    toss = { 634, 658 },     -- TOSS button (serve phase)
    set = { 634, 655 },      -- SET button (bottom center, set phase / match HUD)
    bump = { 543, 670 },     -- BUMP button (match HUD: BUMP / SET / DIVE)
    dive = { 743, 670 },     -- DIVE button (match HUD: BUMP / SET / DIVE)
    jump = { 1150, 650 },    -- JUMP button (bottom right, spike phase)
    center = { 640, 360 },   -- screen center (skip cutscene)
    dialog = { 640, 470 },   -- Coach Taichou dialog box
    confirmSkip = { 540, 513 }, -- tombol SKIP oranye di dialog "Head straight to a real match?"
}

local CONTINUE_WORDS = { "continue", "tap anywhere", "next", "got it" }

local LOBBY_WORDS = {
    "play", "abilities", "ability", "styles", "style",
    "inventory", "shop", "career", "clan", "settings",
}

-- Kata perintah (whole word) -> jenis aksi. Dipakai buat mengikuti perintah
-- Coach Taichou / hint pill yang sifatnya random ("BUMP!", "TOSS then JUMP
-- then SPIKE to serve", "It dropped! ... set it.", "SPIKES 2/3", dst).
local COMMAND_WORDS = {
    toss = "toss", serve = "toss", serves = "toss",
    bump = "bump", bumps = "bump", pass = "bump",
    set = "set", sets = "set",
    jump = "jump", spike = "jump", spikes = "jump", block = "jump",
    dive = "dive", dives = "dive",
}

-- cmd -> state/action/titik fallback/tombol yang dicari/durasi cooldown
local COMMANDS = {
    toss = { state = "serve_task", action = "tap_toss", point = POINT.toss, button = "toss",
        cooldownKey = "tossCooldown", label = "TOSS" },
    bump = { state = "bump_task", action = "tap_bump", point = POINT.bump, button = "bump",
        cooldownKey = "bumpCooldown", label = "BUMP" },
    set = { state = "set_task", action = "tap_set", point = POINT.set, button = "set",
        cooldownKey = "setCooldown", label = "SET" },
    jump = { state = "spike_task", action = "tap_jump", point = POINT.jump, button = "jump",
        cooldownKey = "spikeCooldown", label = "JUMP/SPIKE" },
    dive = { state = "dive_task", action = "tap_dive", point = POINT.dive, button = "dive",
        cooldownKey = "diveCooldown", label = "DIVE" },
}

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

if not LocalPlayer then
    warn("[VBL Autoskip] LocalPlayer not found - join Volleyball Legends first.")
    return
end

local WS = workspace
if not WS then
    pcall(function()
        WS = game:GetService("Workspace")
    end)
end

-- ---------------------------------------------------------------- environment

local env = _G
pcall(function()
    local g = getgenv()
    if type(g) == "table" then
        env = g
    end
end)

if type(env.VblAutoskipConfig) == "table" then
    for k, v in pairs(env.VblAutoskipConfig) do
        CONFIG[k] = v
    end
end

-- Jam dinding (os.time) buat heartbeat: bisa dibandingkan antar loadstring.
local function wallTime()
    local ok, t = pcall(function()
        return os.time()
    end)
    if ok and type(t) == "number" then
        return t
    end
    return os.clock()
end

local function log(msg)
    print("[VBL Autoskip] " .. tostring(msg))
end

-- Sesi lama: kalau heartbeat-nya masih segar berarti loop lama memang hidup -> tolak.
-- Kalau heartbeat basi / tidak ada (loop lama error/hang tanpa set running=false),
-- hentikan & ambil alih, jangan diam-diam return ("already running").
do
    local prev = env.VblAutoskip
    if type(prev) == "table" and prev.running == true then
        local hb = tonumber(prev.heartbeat)
        local age = hb and (wallTime() - hb) or nil
        local staleAfter = tonumber(CONFIG.heartbeatStale) or 4
        if age ~= nil and age <= staleAfter then
            log(string.format("already running (heartbeat %.1fs lalu) - panggil getgenv().VblAutoskip.stop() dulu.",
                age))
            return
        end
        pcall(function()
            if type(prev.stop) == "function" then
                prev.stop()
            end
        end)
        pcall(function()
            if prev.statusGui ~= nil then
                prev.statusGui:Destroy()
            end
        end)
        log(string.format("sesi lama tidak aktif (heartbeat %s) - ambil alih.",
            hb and string.format("%.0fs lalu", age) or "tidak ada"))
    end
end

local function clean(text)
    if type(text) ~= "string" then
        return ""
    end
    local s = text:gsub("<[^>]->", "")
    s = s:gsub("%s+", " ")
    s = s:gsub("^%s+", "")
    s = s:gsub("%s+$", "")
    return s
end

-- ---------------------------------------------------------------- status panel

local STATUS_ATTR = "VblAutoskipUi"
local statusState = { gui = nil, label = nil, text = nil }

-- True kalau obj ada di dalam panel status kita (biar tidak ikut kebaca scanUi).
local function isAutoskipUi(obj)
    local node = obj
    local depth = 0
    while node and depth < 40 do
        depth = depth + 1
        local okN, name = pcall(function()
            return node.Name
        end)
        if okN and name == "VblAutoskipStatus" then
            return true
        end
        local okA, v = pcall(function()
            return node:GetAttribute(STATUS_ATTR)
        end)
        if okA and v == true then
            return true
        end
        local okP, parent = pcall(function()
            return node.Parent
        end)
        if not okP then
            break
        end
        node = parent
    end
    return false
end

local function destroyStatus()
    local g = statusState.gui
    statusState.gui, statusState.label, statusState.text = nil, nil, nil
    if g then
        pcall(function()
            g:Destroy()
        end)
    end
end

local function pickStatusParent(gui)
    local candidates = {}
    if type(gethui) == "function" then
        local ok, h = pcall(gethui)
        if ok and h ~= nil then
            candidates[#candidates + 1] = h
        end
    end
    local okC, core = pcall(function()
        return game:GetService("CoreGui")
    end)
    if okC and core ~= nil then
        candidates[#candidates + 1] = core
    end
    local okP, pg = pcall(function()
        return LocalPlayer:FindFirstChild("PlayerGui")
    end)
    if okP and pg ~= nil then
        candidates[#candidates + 1] = pg
    end
    for _, parent in ipairs(candidates) do
        local ok = pcall(function()
            gui.Parent = parent
        end)
        if ok and gui.Parent ~= nil then
            return parent
        end
    end
    return nil
end

local function createStatus()
    destroyStatus()
    if CONFIG.statusGui == false then
        return nil
    end
    pcall(function()
        local gui = Instance.new("ScreenGui")
        gui.Name = "VblAutoskipStatus"
        gui.Enabled = true
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 999999
        pcall(function()
            gui:SetAttribute(STATUS_ATTR, true)
        end)
        if pickStatusParent(gui) == nil then
            return
        end
        local frame = Instance.new("Frame")
        frame.Name = "Panel"
        frame.Position = UDim2.new(0, 10, 0, 10)
        frame.Size = UDim2.new(0, 340, 0, 96)
        frame.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
        frame.BackgroundTransparency = 0.15
        frame.BorderSizePixel = 0
        frame.Parent = gui
        local label = Instance.new("TextLabel")
        label.Name = "Info"
        label.BackgroundTransparency = 1
        label.Position = UDim2.new(0, 8, 0, 5)
        label.Size = UDim2.new(1, -16, 1, -10)
        label.Font = Enum.Font.Gotham
        label.TextSize = 12
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextYAlignment = Enum.TextYAlignment.Top
        label.TextWrapped = true
        label.TextColor3 = Color3.fromRGB(235, 240, 250)
        label.Text = "VBL Autoskip " .. VERSION
        label.Parent = frame
        statusState.gui, statusState.label = gui, label
    end)
    return statusState.gui
end

local function setStatus(text)
    local label = statusState.label
    if not label or statusState.text == text then
        return
    end
    statusState.text = text
    pcall(function()
        label.Text = text
    end)
end

-- Whole-word match (non-alphanumeric boundaries on both sides).
local function hasWord(hay, word)
    if hay == nil or word == nil or word == "" then
        return false
    end
    return hay:find("%f[%w]" .. word .. "%f[%W]") ~= nil
end

local function nowTime()
    if type(CONFIG.now) == "function" then
        return CONFIG.now()
    end
    return os.clock()
end

local function vectorXY(v)
    if v == nil then
        return nil
    end
    local ok, x, y = pcall(function()
        return v.X, v.Y
    end)
    if ok and type(x) == "number" and type(y) == "number" then
        return x, y
    end
    return nil
end

-- ---------------------------------------------------------------- synthetic input

local function rawTap(x, y)
    local override = env.VblAutoskipTap
    if type(override) == "function" then
        local ok = pcall(override, x, y)
        if ok then
            return "VblAutoskipTap"
        end
    end
    -- 1) VirtualUser: the mobile "tap" controller (works on phones / emulators)
    local okVu = pcall(function()
        local vu = game:GetService("VirtualUser")
        vu:CaptureController()
        vu:ClickButton1(Vector2.new(x, y))
    end)
    if okVu then
        return "VirtualUser"
    end
    -- 2) VirtualInputManager: mouse down/up at screen position
    local okVim = pcall(function()
        local vim = game:GetService("VirtualInputManager")
        vim:SendMouseButtonEvent(x, y, 0, true, game, 0)
        vim:SendMouseButtonEvent(x, y, 0, false, game, 0)
    end)
    if okVim then
        return "VirtualInputManager"
    end
    -- 3) executor mouse helpers (desktop executors)
    if type(mousemoveabs) == "function" and type(mouse1click) == "function" then
        local ok = pcall(function()
            mousemoveabs(x, y)
            mouse1click()
        end)
        if ok then
            return "mouse1click"
        end
    end
    return nil
end

-- ---------------------------------------------------------------- executor signals / clicks

local function fireEvent(sig, ...)
    if sig == nil then
        return false
    end
    if type(firesignal) == "function" then
        local args = table.pack(...)
        local ok = pcall(function()
            firesignal(sig, table.unpack(args, 1, args.n))
        end)
        if ok then
            return true
        end
    end
    if type(getconnections) == "function" then
        local ok, list = pcall(getconnections, sig)
        if ok and type(list) == "table" then
            local args = table.pack(...)
            for _, conn in ipairs(list) do
                pcall(function()
                    if type(conn.Function) == "function" then
                        conn.Function(table.unpack(args, 1, args.n))
                    end
                end)
            end
            return #list > 0
        end
    end
    return false
end

local function countConnections(sig)
    if sig == nil or type(getconnections) ~= "function" then
        return nil
    end
    local ok, list = pcall(getconnections, sig)
    if ok and type(list) == "table" then
        return #list
    end
    return nil
end

-- Returns true only when a handler was actually invoked. Kalau getconnections
-- tersedia dan DUA sinyal (MouseButton1Click & Activated) sama-sama 0 koneksi,
-- balikin false supaya doAction jatuh ke tap di titik tombol.
local function clickButton(btn)
    if not btn or not btn.Parent then
        return false
    end
    local clickSig = btn.MouseButton1Click
    local actSig = btn.Activated
    local clickCount = countConnections(clickSig)
    local actCount = countConnections(actSig)
    if clickCount ~= nil and actCount ~= nil and clickCount == 0 and actCount == 0 then
        return false
    end
    local first, second = clickSig, actSig
    if clickCount ~= nil and actCount ~= nil and clickCount == 0 and actCount > 0 then
        first, second = actSig, clickSig
    end
    if fireEvent(first) then
        return true
    end
    if second ~= nil and second ~= first and fireEvent(second) then
        return true
    end
    return false
end

-- ---------------------------------------------------------------- game UI search

local function isVisible(inst)
    local node = inst
    local depth = 0
    while node and depth < 80 do
        depth = depth + 1
        local okGui, isGui = pcall(function()
            return node:IsA("GuiObject")
        end)
        if okGui and isGui and node.Visible == false then
            return false
        end
        local okLayer, isLayer = pcall(function()
            return node:IsA("LayerCollector")
        end)
        if okLayer and isLayer and node.Enabled == false then
            return false
        end
        node = node.Parent
    end
    return true
end

local function isTextClass(obj)
    local ok, res = pcall(function()
        return obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")
    end)
    return ok and res == true
end

local function isButtonClass(obj)
    local ok, res = pcall(function()
        return obj:IsA("TextButton") or obj:IsA("ImageButton")
    end)
    return ok and res == true
end

local function nearestButton(obj)
    local node = obj
    local depth = 0
    while node and depth < 10 do
        depth = depth + 1
        if isButtonClass(node) then
            return node
        end
        node = node.Parent
    end
    return nil
end

local function centerOf(obj)
    local ok, pos, size = pcall(function()
        return obj.AbsolutePosition, obj.AbsoluteSize
    end)
    if not ok then
        return nil
    end
    local px, py = vectorXY(pos)
    local sx, sy = vectorXY(size)
    if not (px and py and sx and sy) then
        return nil
    end
    return px + sx / 2, py + sy / 2
end

local function underTouchGui(obj, pg)
    local node = obj
    local depth = 0
    while node and node ~= pg and depth < 10 do
        depth = depth + 1
        if node.Name == "TouchGui" then
            return true
        end
        node = node.Parent
    end
    return false
end

-- Every visible label/button/textbox under PlayerGui, with a lowercase text blob.
-- TouchGui (stock mobile controls) is skipped here; the jump button is found separately.
local function scanUi()
    local entries = {}
    local okPg, pg = pcall(function()
        return LocalPlayer:FindFirstChild("PlayerGui")
    end)
    if not okPg or not pg then
        return entries
    end
    local okDesc, desc = pcall(function()
        return pg:GetDescendants()
    end)
    if not okDesc or not desc then
        return entries
    end
    for _, d in ipairs(desc) do
        local okGui, isGui = pcall(function()
            return d:IsA("GuiObject")
        end)
        if okGui and isGui and isVisible(d) and not underTouchGui(d, pg) and not isAutoskipUi(d) then
            local isBtn = isButtonClass(d)
            local isTxt = isTextClass(d)
            if isBtn or isTxt then
                local text = ""
                if isTxt then
                    text = clean(d.Text)
                end
                if isBtn then
                    local parts = {}
                    if text ~= "" then
                        parts[#parts + 1] = text
                    end
                    local okKids, kids = pcall(function()
                        return d:GetDescendants()
                    end)
                    if okKids and kids then
                        for _, k in ipairs(kids) do
                            if isTextClass(k) then
                                local kt = clean(k.Text)
                                if kt ~= "" then
                                    parts[#parts + 1] = kt
                                end
                            end
                        end
                    end
                    text = clean(table.concat(parts, " "))
                end
                if text ~= "" or isBtn then
                    local lower = string.lower(text)
                    entries[#entries + 1] = {
                        obj = d,
                        isButton = isBtn,
                        text = lower,
                        name = string.lower(tostring(d.Name or "")),
                        hay = lower .. " " .. string.lower(tostring(d.Name or "")),
                        tip = lower:sub(1, 4) == "tip:",
                    }
                end
            end
        end
    end
    return entries
end

local function findButtonByWord(entries, word)
    local best, bestScore = nil, 0
    for _, e in ipairs(entries) do
        if e.isButton and not e.tip then
            local score = 0
            if e.text == word or hasWord(e.text, word) then
                score = 100
            end
            if e.name == word or e.name == word .. "button" or e.name == word .. "btn"
                or e.name == word .. "_button" then
                score = math.max(score, 95)
            elseif e.name:find(word, 1, true) ~= nil then
                score = math.max(score, 50)
            end
            if word == "set" and (e.name:find("setting", 1, true) ~= nil
                or e.text:find("setting", 1, true) ~= nil) then
                score = 0
            end
            if score > bestScore then
                best, bestScore = e, score
            end
        end
    end
    return best and best.obj or nil
end

-- Kata perintah pertama (paling kiri) dalam sebuah teks -> jenis aksi.
-- "TOSS then JUMP then SPIKE to serve" -> "toss"; "SPIKES 2/3" -> "jump".
local function firstCommand(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    local lower = string.lower(text)
    local bestPos, bestCmd = nil, nil
    for word, cmd in pairs(COMMAND_WORDS) do
        local s = lower:find("%f[%w]" .. word .. "%f[%W]")
        if s ~= nil and (bestPos == nil or s < bestPos) then
            bestPos, bestCmd = s, cmd
        end
    end
    return bestCmd
end

-- Kata/frasa yang cuma muncul di area tutorial (dipakai buat auto-deteksi area
-- saat script start: kalau bukan area tutorial, script tidak jalan sama sekali).
local TUTORIAL_PHRASES = {
    "skip tutorial", "head straight", "keep playing", "press any button",
    "choose power", "coach taichou", "it dropped", "hit power", "click to continue",
    "click then", "try again", "tap anywhere",
}
local TUTORIAL_WORDS = { "serves", "sets", "spikes", "tutorial", "coach" }

-- Apakah layar ini jelas UI tutorial? (bukan match biasa / lobby)
local function hasTutorialCue(entries, joined)
    for _, p in ipairs(TUTORIAL_PHRASES) do
        if joined:find(p, 1, true) ~= nil then
            return true
        end
    end
    for _, w in ipairs(TUTORIAL_WORDS) do
        if hasWord(joined, w) then
            return true
        end
    end
    -- tombol / tulisan SKIP apa pun (banner SKIP TUTORIAL, tombol SKIP, cutscene)
    if hasWord(joined, "skip") then
        return true
    end
    -- hint pill: "... then ..." + kata aksi (mis. "TOSS then JUMP then SPIKE to serve")
    if joined:find(" then ", 1, true) ~= nil and firstCommand(joined) ~= nil then
        return true
    end
    -- judul fase: label lepas (bukan tombol / isi tombol) yang isinya persis satu kata aksi
    for _, e in ipairs(entries) do
        if not e.tip and not e.isButton and e.text ~= "" and COMMAND_WORDS[e.text] ~= nil
            and e.text:find(" ", 1, true) == nil and nearestButton(e.obj) == nil then
            return true
        end
    end
    return false
end

local function countLobbyWords(joined)
    local hits = 0
    for _, w in ipairs(LOBBY_WORDS) do
        if hasWord(joined, w) then
            hits = hits + 1
        end
    end
    return hits
end

-- Returns "tutorial" | "lobby" | "other", plus teks yang terlihat (buat log).
local function detectArea()
    local entries = scanUi()
    local parts = {}
    for _, e in ipairs(entries) do
        if not e.tip and e.text ~= "" then
            parts[#parts + 1] = e.text
        end
    end
    local joined = table.concat(parts, " | ")
    -- Sama seperti Python (ocr_classify): sinyal tutorial/skip dicek DULU, baru lobby.
    -- Jadi layar tutorial yang kebetulan memuat kata lobby tetap dianggap tutorial,
    -- dan di lobby murni tidak ada cue tutorial -> tetap "lobby".
    if hasTutorialCue(entries, joined) then
        return "tutorial", joined
    end
    if countLobbyWords(joined) >= 4 then
        return "lobby", joined
    end
    return "other", joined
end

-- Returns state, action, info
local function classify()
    local entries = scanUi()
    local parts = {}
    local usable = 0
    for _, e in ipairs(entries) do
        if not e.tip then
            usable = usable + 1
            if e.text ~= "" then
                parts[#parts + 1] = e.text
            end
        end
    end
    local joined = table.concat(parts, " | ")

    -- 0) dialog konfirmasi "SKIP TUTORIAL - Head straight to a real match?" (SKIP / KEEP PLAYING)
    --    Dialog HARUS dicek sebelum tombol SKIP TUTORIAL: waktu dialog terbuka, tombol
    --    SKIP TUTORIAL di pojok masih kelihatan di belakangnya, dan judul dialog juga
    --    bertulisan "SKIP TUTORIAL". Yang ditekan cuma tombol aksi "SKIP" oranye, JANGAN
    --    "KEEP PLAYING", jangan judul dialog, jangan tombol pojok.
    local dialogOpen = false
    for _, e in ipairs(entries) do
        if not e.tip and (e.text:find("head straight", 1, true) ~= nil
            or e.text:find("keep playing", 1, true) ~= nil) then
            dialogOpen = true
            break
        end
    end
    if dialogOpen then
        local actionBtn = nil
        for pass = 1, 2 do
            for _, e in ipairs(entries) do
                if not e.tip and e.text ~= ""
                    and e.text:find("tutorial", 1, true) == nil
                    and e.text:find("keep playing", 1, true) == nil
                    and e.text:find("press any button", 1, true) == nil
                    and (e.text == "skip" or (pass == 2 and hasWord(e.text, "skip"))) then
                    local btn = e.isButton and e.obj or nearestButton(e.obj)
                    if btn then
                        actionBtn = btn
                        break
                    end
                end
            end
            if actionBtn then
                break
            end
        end
        return "skip_confirm", "confirm_skip", { btn = actionBtn }
    end

    -- 1) tombol SKIP TUTORIAL / tulisan "PRESS ANY BUTTON TO SKIP" / SKIP lain
    local skipBtn, skipLabel = nil, nil
    for _, e in ipairs(entries) do
        if not e.tip then
            local inText = e.text ~= "" and (
                hasWord(e.text, "skip") or e.text:find("press any button", 1, true) ~= nil)
            local inName = e.name:find("skip", 1, true) ~= nil
            if inText or inName then
                local btn = e.isButton and e.obj or nearestButton(e.obj)
                if btn then
                    skipBtn = btn
                    break
                end
                if not skipLabel then
                    skipLabel = e.obj
                end
            end
        end
    end
    if skipBtn then
        return "skip_button", "skip", { btn = skipBtn }
    end
    if skipLabel then
        return "skip_prompt", "skip", { btn = nil }
    end

    -- 2) lobby -> finished (Play, Abilities, Styles, Inventory, Shop, Career, Clan, Settings)
    if countLobbyWords(joined) >= 4 then
        return "lobby", nil, {}
    end

    -- 3) perintah Coach Taichou / tugas tutorial (random: serve, set, spike, bump, dive, jump)
    --    Kata perintah pertama di teks instruksi yang menang, contoh:
    --      "SERVES 1/3 | CHOOSE POWER | Click then TOSS ..."   -> toss
    --      "It dropped! Stand on the spot and set it."         -> set
    --      "SPIKES 2/3 | SPIKE | JUMP then SPIKE to spike"     -> jump
    --      "BUMP! Get under the ball"                          -> bump
    --    Teks instruksi = label lepas (bukan tombol / bukan isi tombol), jadi label
    --    tombol HUD (BUMP/SET/DIVE) tidak ikut kebaca sebagai perintah.
    local cmdKind = nil
    do
        local instr = {}
        for _, e in ipairs(entries) do
            if not e.tip and not e.isButton and e.text ~= "" and nearestButton(e.obj) == nil then
                instr[#instr + 1] = e.text
            end
        end
        cmdKind = firstCommand(table.concat(instr, " | "))
    end
    if cmdKind ~= nil and COMMANDS[cmdKind] ~= nil then
        local c = COMMANDS[cmdKind]
        local btn = nil
        if c.action ~= "tap_jump" then
            btn = findButtonByWord(entries, c.button)
        end
        -- Sinyal kuat bahwa perintah ini memang tugas aktif (bukan cuma coach ngobrol
        -- "ayo serve!"): counter (SERVES/SETS/SPIKES), judul fase (TOSS/SPIKE/...),
        -- atau frasa khas (CHOOSE POWER / HIT POWER / It dropped).
        local strong = false
        for _, e in ipairs(entries) do
            if not e.tip and e.text ~= "" and nearestButton(e.obj) == nil then
                if (cmdKind == "toss" and hasWord(e.text, "serves"))
                    or (cmdKind == "set" and hasWord(e.text, "sets"))
                    or (cmdKind == "jump" and hasWord(e.text, "spikes"))
                    or (not e.isButton and e.text:find(" ", 1, true) == nil
                        and COMMAND_WORDS[e.text] == cmdKind)
                    or (cmdKind == "toss" and (e.text:find("choose power", 1, true) ~= nil
                        or e.text:find("hit power", 1, true) ~= nil))
                    or (cmdKind == "set" and e.text:find("it dropped", 1, true) ~= nil) then
                    strong = true
                    break
                end
            end
        end
        -- Spike/jump selalu bisa (JumpButton/Humanoid ada). Perintah lain cuma
        -- dijalankan kalau tombolnya kelihatan atau ada sinyal kuat; kalau tidak,
        -- biar jatuh ke penanganan dialog coach di bawah (tap dialog buat lanjut).
        if btn ~= nil or c.action == "tap_jump" or strong then
            return c.state, c.action, { btn = btn, cmd = cmdKind }
        end
    end

    -- 4) HUD match / arena (HOME - AWAY, BUMP SET DIVE, RETURN TO LOBBY) tanpa teks
    --    tutorial -> tunggu sampai lobby, jangan tap apa pun.
    local isMatch = (hasWord(joined, "home") and hasWord(joined, "away"))
        or joined:find("return to lobby", 1, true) ~= nil
        or (hasWord(joined, "bump") and hasWord(joined, "dive"))
    if isMatch and not hasTutorialCue(entries, joined) then
        return "match", nil, {}
    end

    -- 5) Coach Taichou dialog lain (intro / ngobrol tanpa perintah aksi)
    if joined:find("taichou", 1, true) ~= nil or joined:find("coach", 1, true) ~= nil then
        return "coach_dialog", "tap_dialog", {}
    end

    -- 6) generic continue prompt (klik tombol NEXT/OK/CONTINUE kalau ada, kalau tidak tap tengah)
    for _, w in ipairs(CONTINUE_WORDS) do
        if joined:find(w, 1, true) ~= nil then
            local cbtn = nil
            for _, wd in ipairs({ "continue", "next", "ok", "got it" }) do
                cbtn = findButtonByWord(entries, wd)
                if cbtn ~= nil then
                    break
                end
            end
            return "continue_prompt", "tap_center", { btn = cbtn }
        end
    end

    -- 7) nothing readable -> loading / black screen
    if usable == 0 then
        return "transition", nil, {}
    end
    return "unknown", nil, {}
end

-- ---------------------------------------------------------------- actions

local function viewport()
    local w, h = BASE_W, BASE_H
    local ok, cam = pcall(function()
        return WS and WS.CurrentCamera
    end)
    if ok and cam then
        local okVs, vs = pcall(function()
            return cam.ViewportSize
        end)
        if okVs then
            local vx, vy = vectorXY(vs)
            if vx and vy and vx > 0 and vy > 0 then
                w, h = vx, vy
            end
        end
    end
    return w, h
end

local function scaled(px, py)
    local w, h = viewport()
    return math.floor(px * w / BASE_W + 0.5), math.floor(py * h / BASE_H + 0.5)
end

local function findJumpButton()
    local okPg, pg = pcall(function()
        return LocalPlayer:FindFirstChild("PlayerGui")
    end)
    if not okPg or not pg then
        return nil
    end
    local okTg, tg = pcall(function()
        return pg:FindFirstChild("TouchGui")
    end)
    if not okTg or not tg then
        return nil
    end
    local okDesc, desc = pcall(function()
        return tg:GetDescendants()
    end)
    if not okDesc or not desc then
        return nil
    end
    for _, d in ipairs(desc) do
        if string.lower(tostring(d.Name or "")) == "jumpbutton" then
            return d
        end
    end
    for _, d in ipairs(desc) do
        if isButtonClass(d) and string.lower(tostring(d.Name or "")):find("jump", 1, true) ~= nil then
            return d
        end
    end
    return nil
end

local function doJump()
    local jb = findJumpButton()
    if jb then
        local cx, cy = centerOf(jb)
        if cx and cy then
            local how = rawTap(cx, cy)
            if how then
                return string.format("tap JUMP (%.0f,%.0f) via %s", cx, cy, how)
            end
        end
    end
    local char = LocalPlayer.Character
    if char then
        local okH, hum = pcall(function()
            return char:FindFirstChild("Humanoid")
        end)
        if okH and hum then
            local okJ = pcall(function()
                hum.Jump = true
            end)
            if okJ then
                return "Humanoid.Jump = true"
            end
        end
    end
    local ax, ay = scaled(POINT.jump[1], POINT.jump[2])
    local how = rawTap(ax, ay)
    if how then
        return string.format("tap JUMP (%d,%d) via %s", ax, ay, how)
    end
    return nil
end

local function doAction(key, btn, px, py)
    if key == "tap_jump" then
        return doJump()
    end
    if btn ~= nil then
        if clickButton(btn) then
            return "click " .. tostring(btn.Name)
        end
        local cx, cy = centerOf(btn)
        if cx and cy then
            px, py = cx, cy
        end
    end
    local ax, ay = scaled(px, py)
    local how = rawTap(ax, ay)
    if how then
        return string.format("tap (%d,%d) via %s", ax, ay, how)
    end
    return nil
end

-- ---------------------------------------------------------------- main loop

local API = {
    version = VERSION,
    running = true,
    stopped = false,
    state = nil,
    area = nil,       -- hasil auto-deteksi area saat start: "tutorial" | "lobby" | "other"
    lastAction = nil,
    stopReason = nil, -- "lobby" | "not_tutorial" | "timeout" | "stop"
    lastError = nil,
    heartbeat = wallTime(),
    statusGui = nil,
}

local function statusText(area, state, lastAction, phase)
    local lines = {}
    lines[#lines + 1] = "VBL Autoskip " .. VERSION .. "  [" .. tostring(phase) .. "]"
    lines[#lines + 1] = "area: " .. tostring(area or "?") .. "   state: " .. tostring(state or "-")
    if lastAction then
        lines[#lines + 1] = "aksi: " .. tostring(lastAction.desc) .. " -> " .. tostring(lastAction.how)
    else
        lines[#lines + 1] = "aksi: (belum ada)"
    end
    return table.concat(lines, "\n")
end

local function stopLoop()
    API.stopped = true
end

local function dumpUi()
    local entries = scanUi()
    log("dump: " .. tostring(#entries) .. " visible object")
    for _, e in ipairs(entries) do
        local cx, cy = centerOf(e.obj)
        log(string.format("  %s name=%-22s text=\"%s\" pos=%s,%s%s",
            e.isButton and "BTN" or "TXT",
            e.name,
            e.text,
            cx and tostring(math.floor(cx)) or "?",
            cy and tostring(math.floor(cy)) or "?",
            e.tip and "  [tip]" or ""))
    end
end

local function iterate(ctx)
    local now = nowTime()
    local elapsed = now - ctx.t0
    local maxSeconds = tonumber(CONFIG.maxSeconds) or 600

    if maxSeconds > 0 and elapsed > maxSeconds then
        log(string.format("[%05.1fs] TIMEOUT %.0f dtk tanpa sampai lobby. State terakhir: %s",
            elapsed, maxSeconds, tostring(ctx.lastState)))
        ctx.timedOut = true
        API.stopReason = "timeout"
        setStatus(statusText(API.area, API.state, API.lastAction, "berhenti: timeout"))
        return
    end

    local state, action, info = classify()
    info = info or {}
    API.state = state

    if state == "unknown" then
        if ctx.unknownSince == nil then
            ctx.unknownSince = now
        end
    else
        ctx.unknownSince = nil
    end

    if state ~= ctx.lastState or CONFIG.verbose then
        log(string.format("[%05.1fs] state=%s", elapsed, state))
    end
    ctx.lastState = state

    if state == "lobby" then
        log(string.format("[%05.1fs] LOBBY terdeteksi - tutorial selesai.", elapsed))
        ctx.done = true
        API.stopReason = "lobby"
        setStatus(statusText(API.area, state, API.lastAction, "selesai: lobby"))
        return
    end

    local key, cooldown, desc, btn = nil, 0, nil, nil
    local px, py = POINT.center[1], POINT.center[2]

    if action == "confirm_skip" then
        key = "confirm_skip"
        cooldown = CONFIG.confirmCooldown
        btn = info.btn
        if btn then
            desc = "konfirmasi SKIP di dialog (" .. tostring(btn.Name) .. ")"
        else
            px, py = POINT.confirmSkip[1], POINT.confirmSkip[2]
            desc = "tap tombol SKIP oranye di dialog"
        end
    elseif action == "skip" then
        key = "skip"
        cooldown = CONFIG.skipCooldown
        btn = info.btn
        if btn then
            desc = "tekan tombol SKIP (" .. tostring(btn.Name) .. ")"
        else
            desc = "tap tengah layar (skip cutscene)"
        end
    elseif action == "tap_toss" then
        key = "tap_toss"
        cooldown = CONFIG.tossCooldown
        btn = info.btn
        px, py = POINT.toss[1], POINT.toss[2]
        desc = "tekan TOSS"
    elseif action == "tap_set" then
        key = "tap_set"
        cooldown = CONFIG.setCooldown
        btn = info.btn
        px, py = POINT.set[1], POINT.set[2]
        desc = "tekan SET"
    elseif action == "tap_jump" then
        key = "tap_jump"
        cooldown = CONFIG.spikeCooldown
        px, py = POINT.jump[1], POINT.jump[2]
        desc = "tap JUMP/SPIKE"
    elseif action == "tap_bump" then
        key = "tap_bump"
        cooldown = tonumber(CONFIG.bumpCooldown) or 1.2
        btn = info.btn
        px, py = POINT.bump[1], POINT.bump[2]
        desc = "tekan BUMP"
    elseif action == "tap_dive" then
        key = "tap_dive"
        cooldown = tonumber(CONFIG.diveCooldown) or 1.2
        btn = info.btn
        px, py = POINT.dive[1], POINT.dive[2]
        desc = "tekan DIVE"
    elseif action == "tap_dialog" then
        key = "tap_dialog"
        cooldown = CONFIG.dialogCooldown
        px, py = POINT.dialog[1], POINT.dialog[2]
        desc = "tap dialog coach"
    elseif action == "tap_center" then
        key = "tap_center"
        cooldown = CONFIG.skipCooldown
        btn = info.btn
        px, py = POINT.center[1], POINT.center[2]
        if btn then
            desc = "tekan tombol lanjut (" .. tostring(btn.Name) .. ")"
        else
            desc = "tap tengah layar (lanjut)"
        end
    elseif state == "unknown" and ctx.unknownSince ~= nil
        and (now - ctx.unknownSince) >= (tonumber(CONFIG.unknownNudgeAfter) or 12) then
        key = "nudge"
        cooldown = CONFIG.nudgeCooldown
        px, py = POINT.dialog[1], POINT.dialog[2]
        desc = "nudge (state unknown) tap dialog"
    end

    if key ~= nil then
        local last = ctx.lastAction[key]
        if last == nil or (now - last) >= cooldown then
            local how = doAction(key, btn, px, py)
            if how ~= nil then
                ctx.lastAction[key] = now
                API.lastAction = { key = key, desc = desc, how = how, at = elapsed }
                log(string.format("[%05.1fs]   -> %s: %s", elapsed, desc, how))
            elseif CONFIG.verbose then
                log(string.format("[%05.1fs]   !! gagal %s (tidak ada cara tap)", elapsed, tostring(desc)))
            end
        end
    end

    setStatus(statusText(API.area, API.state, API.lastAction, "aktif"))
end

local function runLoop()
    local poll = math.max(0.05, tonumber(CONFIG.poll) or 0.25)
    local startupWait = tonumber(CONFIG.startupWait) or 30
    local attempts = math.max(1, math.floor(startupWait / 0.5 + 0.5))

    API.statusGui = createStatus()

    -- auto-deteksi area saat start: cuma jalan kalau layar sekarang area tutorial.
    -- Lobby / match / area lain -> berhenti tanpa aksi. "other" (mis. masih loading)
    -- ditunggu ulang tiap 0.5 dtk sampai startupWait habis.
    local area, sample = "other", ""
    for attempt = 1, attempts do
        API.heartbeat = wallTime()
        setStatus(statusText(area, nil, nil, string.format("cek area %d/%d", attempt, attempts)))
        local ok, a, s = pcall(detectArea)
        if ok then
            area, sample = a, s
        end
        if ok and area ~= "other" then
            break
        end
        if attempt < attempts then
            task.wait(0.5)
        end
    end
    API.area = area
    if area ~= "tutorial" then
        API.stopReason = "not_tutorial"
        log(string.format("%s TIDAK jalan: area=%s (bukan area tutorial) - tidak ada aksi/tap.",
            VERSION, tostring(area)))
        if type(sample) == "string" and sample ~= "" then
            log("  teks terlihat: " .. sample:sub(1, 140))
        end
        API.running = false
        API.stopped = true
        setStatus(statusText(area, nil, nil, "berhenti: bukan tutorial (" .. tostring(area) .. ")"))
        return
    end

    local ctx = {
        t0 = nowTime(),
        lastAction = {},
        lastState = nil,
        unknownSince = nil,
        done = false,
        timedOut = false,
    }
    log(string.format("%s aktif - area tutorial terdeteksi, auto-skip jalan (poll %.2fs). stop: getgenv().VblAutoskip.stop()",
        VERSION, poll))
    setStatus(statusText(area, nil, nil, "aktif"))
    while not API.stopped and not ctx.done and not ctx.timedOut do
        API.heartbeat = wallTime()
        local ok, err = pcall(iterate, ctx)
        if not ok then
            API.lastError = tostring(err)
            log("error: " .. tostring(err))
        end
        if ctx.done or ctx.timedOut then
            break
        end
        task.wait(poll)
    end
    API.running = false
    API.heartbeat = wallTime()
    if ctx.done then
        API.stopReason = API.stopReason or "lobby"
        setStatus(statusText(API.area, API.state, API.lastAction, "selesai: lobby"))
        if CONFIG.statusHideOnDone ~= false and statusState.gui ~= nil and type(task.delay) == "function" then
            task.delay(6, function()
                if statusState.gui ~= nil then
                    pcall(function()
                        statusState.gui.Enabled = false
                    end)
                end
            end)
        end
    elseif ctx.timedOut then
        API.stopReason = "timeout"
        setStatus(statusText(API.area, API.state, API.lastAction, "berhenti: timeout"))
    else
        API.stopReason = "stop"
        log("dihentikan (stop).")
        setStatus(statusText(API.area, API.state, API.lastAction, "dihentikan (stop)"))
    end
end

API.stop = stopLoop
API.dump = dumpUi
API.destroyStatus = destroyStatus
API.classify = function()
    local state, action, info = classify()
    return state, action, info
end
API.detectArea = function()
    local area, sample = detectArea()
    return area, sample
end

env.VblAutoskip = API
task.spawn(runLoop)
end

main()
