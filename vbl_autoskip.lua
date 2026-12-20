--[[
    VBL Autoskip - Volleyball Legends (auto-skip / auto-selesai tutorial)
    Single-file Luau script. No key, no external dependencies.

    Use in Delta / Xeno / Wave / Solara and similar executors while in Volleyball Legends:
        loadstring(game:HttpGet("https://raw.githubusercontent.com/Zonteru/vbl-autoskip/main/vbl_autoskip.lua"))()

    How it works (loop every CONFIG.poll seconds, reads the game's own PlayerGui):
        * confirm dialog "Head straight to a real match?"  -> click its orange SKIP button
          (never KEEP PLAYING, never the dialog title / the banner behind it)
        * "SKIP TUTORIAL" banner button / "PRESS ANY BUTTON TO SKIP" -> press it (or tap screen center)
        * CHOOSE POWER / SERVES x/3 / TOSS                    -> click the TOSS button
        * "It dropped! ... set it." / SETS x/3                -> click the SET button
        * SPIKE / SPIKES x/3                                  -> tap JUMP (TouchGui JumpButton / Humanoid.Jump)
        * other Coach Taichou dialog / "tap anywhere" prompts -> tap the dialog / center
        * lobby UI (Play, Abilities, Styles, Shop, ...)       -> done, script stops by itself

    Live skip flow on Volleyball Legends (verified on MuMu bot 2, 2026-12-20):
        tap "SKIP TUTORIAL" banner -> dialog "SKIP TUTORIAL / Head straight to a real match?"
        -> tap orange "SKIP" -> loading tip -> cutscene "PRESS ANY BUTTON TO SKIP"
        -> real match -> lobby (Play / Abilities / Styles / ... bar). Never tap KEEP PLAYING.

    Console controls (executor):
        getgenv().VblAutoskip.state     -- last detected state
        getgenv().VblAutoskip.dump()    -- print every text/button the script can see
        getgenv().VblAutoskip.stop()    -- stop the loop
    Optional overrides before loadstring:
        getgenv().VblAutoskipConfig = { poll = 0.25, maxSeconds = 600, verbose = true }
        getgenv().VblAutoskipTap = function(x, y) ... end   -- custom synthetic tap
]]

local CONFIG = {
    poll = 0.25,                 -- seconds between UI scans
    maxSeconds = 600,            -- 0 = no timeout
    tossCooldown = 6.0,
    setCooldown = 2.0,
    spikeCooldown = 1.4,         -- JUMP -> stay airborne -> auto spike
    skipCooldown = 1.0,
    confirmCooldown = 1.2,       -- tombol SKIP oranye di dialog konfirmasi
    dialogCooldown = 1.5,
    unknownNudgeAfter = 12.0,    -- unknown state for this long -> tap dialog once in a while
    nudgeCooldown = 5.0,
    verbose = false,
}

local VERSION = "v2"
local BASE_W, BASE_H = 1280, 720   -- reference layout (screenshots were 1280x720)

-- Reference tap points on the 1280x720 layout (scaled to the real viewport).
local POINT = {
    toss = { 634, 658 },     -- TOSS button (bottom center, serve phase)
    set = { 634, 655 },      -- SET button (bottom center, set phase)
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

if type(env.VblAutoskip) == "table" and env.VblAutoskip.running == true then
    print("[VBL Autoskip] already running - call getgenv().VblAutoskip.stop() before reloading.")
    return
end

if type(env.VblAutoskipConfig) == "table" then
    for k, v in pairs(env.VblAutoskipConfig) do
        CONFIG[k] = v
    end
end

local function log(msg)
    print("[VBL Autoskip] " .. tostring(msg))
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

-- Returns true only when a real handler was invoked.
local function clickButton(btn)
    if not btn or not btn.Parent then
        return false
    end
    local clickSig = btn.MouseButton1Click
    local clickCount = countConnections(clickSig)
    if clickCount == nil then
        -- no getconnections in this executor: trust firesignal
        return fireEvent(clickSig)
    end
    if clickCount > 0 then
        return fireEvent(clickSig)
    end
    local actSig = btn.Activated
    local actCount = countConnections(actSig)
    if actCount and actCount > 0 then
        return fireEvent(actSig)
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
        if okGui and isGui and isVisible(d) and not underTouchGui(d, pg) then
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
    local lobbyHits = 0
    for _, w in ipairs(LOBBY_WORDS) do
        if hasWord(joined, w) then
            lobbyHits = lobbyHits + 1
        end
    end
    if lobbyHits >= 4 then
        return "lobby", nil, {}
    end

    -- 3) serve phase (CHOOSE POWER / SERVES x/3 / TOSS button)
    if joined:find("choose power", 1, true) ~= nil or hasWord(joined, "serves")
        or hasWord(joined, "toss") then
        return "serve_task", "tap_toss", { btn = findButtonByWord(entries, "toss") }
    end

    -- 4) set phase ("It dropped! Stand on the spot and set it." / SETS x/3)
    if joined:find("it dropped", 1, true) ~= nil or hasWord(joined, "sets") then
        return "set_task", "tap_set", { btn = findButtonByWord(entries, "set") }
    end

    -- 5) spike phase (SPIKE / SPIKES x/3)
    if hasWord(joined, "spike") or hasWord(joined, "spikes") then
        return "spike_task", "tap_jump", {}
    end

    -- 6) any other Coach Taichou dialog
    if joined:find("taichou", 1, true) ~= nil or joined:find("coach", 1, true) ~= nil then
        return "coach_dialog", "tap_dialog", {}
    end

    -- 7) generic continue prompt
    for _, w in ipairs(CONTINUE_WORDS) do
        if joined:find(w, 1, true) ~= nil then
            return "continue_prompt", "tap_center", {}
        end
    end

    -- 8) nothing readable -> loading / black screen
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
    lastAction = nil,
}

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
    elseif action == "tap_dialog" then
        key = "tap_dialog"
        cooldown = CONFIG.dialogCooldown
        px, py = POINT.dialog[1], POINT.dialog[2]
        desc = "tap dialog coach"
    elseif action == "tap_center" then
        key = "tap_center"
        cooldown = CONFIG.skipCooldown
        px, py = POINT.center[1], POINT.center[2]
        desc = "tap tengah layar (lanjut)"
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
end

local function runLoop()
    local poll = math.max(0.05, tonumber(CONFIG.poll) or 0.25)
    local ctx = {
        t0 = nowTime(),
        lastAction = {},
        lastState = nil,
        unknownSince = nil,
        done = false,
        timedOut = false,
    }
    log(string.format("%s aktif - auto-skip tutorial (poll %.2fs). stop: getgenv().VblAutoskip.stop()",
        VERSION, poll))
    while not API.stopped and not ctx.done and not ctx.timedOut do
        local ok, err = pcall(iterate, ctx)
        if not ok then
            log("error: " .. tostring(err))
        end
        if ctx.done or ctx.timedOut then
            break
        end
        task.wait(poll)
    end
    API.running = false
    if not ctx.done and not ctx.timedOut then
        log("dihentikan (stop).")
    end
end

API.stop = stopLoop
API.dump = dumpUi
API.classify = function()
    local state, action, info = classify()
    return state, action, info
end

env.VblAutoskip = API
task.spawn(runLoop)
