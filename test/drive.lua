-- drive.lua - appended after vbl_autoskip.lua; asserts observable behaviour.

local pass, fail = 0, 0
local function check(cond, label, detail)
    if cond then
        pass = pass + 1
        print(string.format("  ok   %s", label))
    else
        fail = fail + 1
        print(string.format("  FAIL %s   %s", label, tostring(detail or "")))
    end
end

local function tapsAsText()
    local parts = {}
    for _, t in ipairs(MOCK.taps) do
        parts[#parts + 1] = string.format("%d,%d", t.x, t.y)
    end
    return table.concat(parts, " ")
end

local V = MOCK.env.VblAutoskip
check(type(V) == "table", "API exposed at getgenv().VblAutoskip")
check(V.running == true, "loop is running")
check(V.state == nil, "no state before first tick", tostring(V.state))

print("\n== serve phase ==")
MOCK.time = 0
MOCK.setPhase("serve")
MOCK.taps = {}
MOCK.clicks = {}
MOCK.step(1)
check(V.state == "serve_task", "serve state detected", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "toss", "TOSS button clicked via firesignal",
    table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 0, "no synthetic tap for TOSS card", tapsAsText())
MOCK.time = 1
MOCK.step(1)
check(#MOCK.clicks == 1, "toss cooldown holds", #MOCK.clicks)
MOCK.time = 7
MOCK.step(1)
check(#MOCK.clicks == 2, "toss clicks again after cooldown", #MOCK.clicks)

print("\n== set phase ==")
MOCK.setPhase("set")
MOCK.time = 20
MOCK.clicks = {}
MOCK.taps = {}
MOCK.step(1)
check(V.state == "set_task", "set state detected", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "set", "SET button clicked", table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 0, "no synthetic tap for SET card", tapsAsText())

print("\n== spy on wall: set button missing -> reference tap ==")
MOCK.setBtn.Visible = false
MOCK.time = 30
MOCK.taps = {}
MOCK.step(1)
check(V.state == "set_task", "set state still detected", tostring(V.state))
check(#MOCK.taps == 1 and MOCK.taps[1].x == 634 and MOCK.taps[1].y == 655, "fallback tap at SET point", tapsAsText())
MOCK.setBtn.Visible = true

print("\n== spike phase ==")
MOCK.setPhase("spike")
MOCK.time = 40
MOCK.taps = {}
MOCK.clicks = {}
MOCK.step(1)
check(V.state == "spike_task", "spike state detected", tostring(V.state))
check(#MOCK.taps == 1 and MOCK.taps[1].x == 1160 and MOCK.taps[1].y == 650,
    "tap on JumpButton center", tapsAsText())
check(#MOCK.clicks == 0, "spike card not clicked", table.concat(MOCK.clicks, ","))
MOCK.time = 41
MOCK.step(1)
check(#MOCK.taps == 1, "spike cooldown 1.4s holds", tapsAsText())
MOCK.time = 42
MOCK.step(1)
check(#MOCK.taps == 2, "second jump after cooldown", tapsAsText())

print("\n== spike without TouchGui: Humanoid.Jump fallback ==")
MOCK.touchGui.Parent = nil
MOCK.time = 50
MOCK.taps = {}
MOCK.step(1)
check(V.state == "spike_task", "spike state still detected", tostring(V.state))
check(MOCK.hum.Jump == true, "Humanoid.Jump set", tostring(MOCK.hum.Jump))
check(#MOCK.taps == 0, "no synthetic tap without JumpButton", tapsAsText())
MOCK.hum.Jump = false
MOCK.touchGui.Parent = MOCK.playerGui

print("\n== skip prompt (cutscene label + loading tip) ==")
MOCK.setPhase("skip")
MOCK.time = 60
MOCK.taps = {}
MOCK.step(1)
check(V.state == "skip_prompt", "skip prompt detected", tostring(V.state))
check(#MOCK.taps == 1 and MOCK.taps[1].x == 640 and MOCK.taps[1].y == 360,
    "tap screen center for cutscene skip", tapsAsText())

print("\n== skip button ==")
MOCK.setPhase("skipbtn")
MOCK.time = 70
MOCK.clicks = {}
MOCK.taps = {}
MOCK.step(1)
check(V.state == "skip_button", "skip button state detected", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "skipbtn", "SKIP button clicked", table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 0, "no center tap when skip button exists", tapsAsText())

print("\n== SKIP TUTORIAL banner -> confirm dialog -> orange SKIP ==")
MOCK.setPhase("banner")
MOCK.time = 74
MOCK.clicks = {}
MOCK.taps = {}
MOCK.step(1)
check(V.state == "skip_button", "banner state detected", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "banner", "SKIP TUTORIAL banner clicked", table.concat(MOCK.clicks, ","))
check(MOCK.phase == "skipdlg", "dialog opened by banner click", tostring(MOCK.phase))
check(#MOCK.taps == 0, "banner handled by click, no blind tap", tapsAsText())
MOCK.time = 75.5
MOCK.step(1)
check(V.state == "skip_confirm", "confirm dialog state detected", tostring(V.state))
check(#MOCK.clicks == 2 and MOCK.clicks[2] == "confirm_skip", "orange SKIP clicked", table.concat(MOCK.clicks, ","))
local kept = false
for _, c in ipairs(MOCK.clicks) do
    if c == "keep" then kept = true end
end
check(not kept, "KEEP PLAYING never clicked", table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 0, "dialog handled by click, no blind tap", tapsAsText())
MOCK.setPhase("loading")
MOCK.time = 78
MOCK.clicks = {}
MOCK.step(1)
check(V.state == "transition", "after SKIP -> loading tip -> transition", tostring(V.state))
check(#MOCK.clicks == 0, "nothing clicked on loading screen", table.concat(MOCK.clicks, ","))

print("\n== confirm dialog without clickable button -> tap orange SKIP point ==")
MOCK.setPhase("skipdlg_plain")
MOCK.time = 79
MOCK.taps = {}
MOCK.clicks = {}
MOCK.step(1)
check(V.state == "skip_confirm", "dialog state detected (labels only)", tostring(V.state))
check(#MOCK.taps == 1 and MOCK.taps[1].x == 540 and MOCK.taps[1].y == 513,
    "fallback tap at orange SKIP point", tapsAsText())
check(#MOCK.clicks == 0, "no button click in plain dialog", table.concat(MOCK.clicks, ","))

print("\n== loading screen (tip text only) ==")
MOCK.setPhase("loading")
MOCK.time = 80
MOCK.taps = {}
MOCK.clicks = {}
MOCK.step(1)
check(V.state == "transition", "tip text ignored -> transition", tostring(V.state))
check(#MOCK.taps == 0 and #MOCK.clicks == 0, "no action during loading", tapsAsText())

print("\n== unknown state + nudge ==")
MOCK.setPhase("unknown")
MOCK.time = 90
MOCK.taps = {}
MOCK.step(1)
check(V.state == "unknown", "unknown state detected", tostring(V.state))
check(#MOCK.taps == 0, "no tap before nudge threshold", tapsAsText())
MOCK.time = 91.2
MOCK.step(1)
check(V.state == "unknown", "still unknown", tostring(V.state))
check(#MOCK.taps == 1 and MOCK.taps[1].x == 640 and MOCK.taps[1].y == 470, "nudge taps the dialog point", tapsAsText())
MOCK.time = 91.5
MOCK.step(1)
check(#MOCK.taps == 1, "nudge cooldown holds", tapsAsText())
MOCK.time = 95
MOCK.step(1)
check(#MOCK.taps == 2, "nudge repeats after cooldown", tapsAsText())

print("\n== continue prompt ==")
MOCK.setPhase("continue")
MOCK.time = 100
MOCK.taps = {}
MOCK.step(1)
check(V.state == "continue_prompt", "continue prompt detected", tostring(V.state))
check(#MOCK.taps == 1 and MOCK.taps[1].x == 640 and MOCK.taps[1].y == 360, "tap center to continue", tapsAsText())

print("\n== continue prompt with NEXT button ==")
MOCK.setPhase("continuebtn")
MOCK.time = 102
MOCK.taps = {}
MOCK.clicks = {}
MOCK.step(1)
check(V.state == "continue_prompt", "continue prompt (NEXT button) detected", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "nextbtn", "NEXT button clicked", table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 0, "no center tap when NEXT button exists", tapsAsText())

print("\n== coach intro (dialog without command word) ==")
MOCK.setPhase("coachintro")
MOCK.time = 105
MOCK.taps = {}
MOCK.clicks = {}
MOCK.step(1)
check(V.state == "coach_dialog", "coach intro -> coach_dialog", tostring(V.state))
check(#MOCK.taps == 1 and MOCK.taps[1].x == 640 and MOCK.taps[1].y == 470, "tap dialog to advance", tapsAsText())
check(#MOCK.clicks == 0, "nothing clicked in coach intro", table.concat(MOCK.clicks, ","))

print("\n== tutorial bot match: BUMP command ==")
MOCK.setPhase("botmatch_bump")
MOCK.time = 110
MOCK.clicks = {}
MOCK.taps = {}
MOCK.step(1)
check(V.state == "bump_task", "bump task detected", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "bump", "BUMP button clicked", table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 0, "no fallback tap when BUMP button exists", tapsAsText())
MOCK.time = 110.5
MOCK.step(1)
check(#MOCK.clicks == 1, "bump cooldown holds", #MOCK.clicks)
MOCK.time = 112
MOCK.step(1)
check(#MOCK.clicks == 2, "bump clicks again after cooldown", #MOCK.clicks)

print("\n== tutorial bot match: SET command ==")
MOCK.setPhase("botmatch_set")
MOCK.time = 115
MOCK.clicks = {}
MOCK.taps = {}
MOCK.step(1)
check(V.state == "set_task", "set task detected in arena", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "s_set", "HUD SET button clicked", table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 0, "no fallback tap when HUD SET exists", tapsAsText())

print("\n== tutorial bot match: DIVE command ==")
MOCK.setPhase("botmatch_dive")
MOCK.time = 120
MOCK.clicks = {}
MOCK.taps = {}
MOCK.step(1)
check(V.state == "dive_task", "dive task detected", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "d_dive", "DIVE button clicked", table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 0, "no fallback tap when DIVE button exists", tapsAsText())

print("\n== status panel ==")
check(V.version == "v3", "version v3", tostring(V.version))
check(V.statusGui ~= nil and V.statusGui.Parent == MOCK.hui, "status ScreenGui dibuat di gethui",
    tostring(V.statusGui and V.statusGui.Parent))
check(V.statusGui ~= nil and V.statusGui:GetAttribute("VblAutoskipUi") == true,
    "panel ditandai attribute VblAutoskipUi")
local info = V.statusGui and MOCK.find(V.statusGui, "Info")
local infoText = info and info.Text or ""
check(info ~= nil and infoText:find("VBL Autoskip v3", 1, true) ~= nil, "label menampilkan versi", infoText)
check(infoText:find("area: tutorial", 1, true) ~= nil, "label menampilkan area", infoText)
check(infoText:find("state: dive_task", 1, true) ~= nil, "label menampilkan state", infoText)
check(infoText:find("tekan DIVE", 1, true) ~= nil, "label menampilkan aksi terakhir", infoText)
check(type(V.heartbeat) == "number", "heartbeat terisi", tostring(V.heartbeat))

-- panel fallback di PlayerGui dengan teks menyesatkan tidak boleh ikut kebaca scanUi
if info ~= nil then
    info.Text = "SKIP TUTORIAL | Head straight to a real match? | KEEP PLAYING"
    V.statusGui.Parent = MOCK.playerGui
    local st, act = V.classify()
    check(st == "dive_task", "teks panel di PlayerGui diabaikan classify", tostring(st))
    check(act == "tap_dive", "aksi tetap perintah coach, bukan skip", tostring(act))
    MOCK.time = 122
    MOCK.clicks = {}
    MOCK.taps = {}
    MOCK.step(1)
    check(V.state == "dive_task", "state tetap dive_task walau panel di PlayerGui", tostring(V.state))
    check(#MOCK.clicks == 1 and MOCK.clicks[1] == "d_dive", "yang diklik tetap DIVE",
        table.concat(MOCK.clicks, ","))
    check(#MOCK.taps == 0, "tidak ada tap SKIP andalan panel", tapsAsText())
    info.Text = "VBL Autoskip v3"
    V.statusGui.Parent = MOCK.hui
end

print("\n== TOSS card only listens on Activated (MouseButton1Click has 0 connections) ==")
MOCK.setPhase("activated")
MOCK.time = 123
MOCK.clicks = {}
MOCK.taps = {}
MOCK.step(1)
check(V.state == "serve_task", "state serve_task", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "activated_toss",
    "Activated fired when MouseButton1Click has 0 handlers", table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 0, "no synthetic tap needed", tapsAsText())

print("\n== TOSS card with no signal handlers: fallback tap at button center ==")
MOCK.setPhase("deadbtn")
MOCK.time = 130
MOCK.clicks = {}
MOCK.taps = {}
MOCK.step(1)
check(V.state == "serve_task", "state serve_task", tostring(V.state))
check(#MOCK.clicks == 0, "nothing fired on dead signals", table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 1 and MOCK.taps[1].x == 634 and MOCK.taps[1].y == 658,
    "rawTap at TOSS card center", tapsAsText())

print("\n== real match HUD: wait quietly ==")
MOCK.setPhase("match")
MOCK.time = 140
MOCK.clicks = {}
MOCK.taps = {}
MOCK.step(1)
check(V.state == "match", "match state detected", tostring(V.state))
check(V.running == true, "loop keeps running in match", tostring(V.running))
check(#MOCK.clicks == 0 and #MOCK.taps == 0, "no click/tap in match", tapsAsText())
MOCK.time = 160
MOCK.step(1)
check(V.state == "match", "still match", tostring(V.state))
check(#MOCK.clicks == 0 and #MOCK.taps == 0, "no nudge tap in match after long wait", tapsAsText())

print("\n== lobby ==")
MOCK.setPhase("lobby")
MOCK.time = 170
MOCK.taps = {}
MOCK.clicks = {}
MOCK.step(1)
check(V.state == "lobby", "lobby detected", tostring(V.state))
check(V.running == false, "loop stopped at lobby", tostring(V.running))
check(V.stopReason == "lobby", "stopReason=lobby", tostring(V.stopReason))
check(#MOCK.clicks == 0 and #MOCK.taps == 0, "no click/tap in lobby", tapsAsText())
check(MOCK.lobbyClicks == 0, "lobby buttons untouched", MOCK.lobbyClicks)
MOCK.time = 200
MOCK.step(3)
check(#MOCK.clicks == 0 and #MOCK.taps == 0, "stays stopped after lobby", tapsAsText())
check(info ~= nil and info.Text:find("selesai: lobby", 1, true) ~= nil,
    "panel status akhir: selesai lobby", info and info.Text)

print("\n== detectArea: cue tutorial menang atas kata lobby ==")
MOCK.setPhase("serve")
MOCK.guis.lobby.Enabled = true
local area2 = V.detectArea()
check(area2 == "tutorial", "layar tutorial + bar lobby -> tetap tutorial", tostring(area2))
MOCK.guis.lobby.Enabled = false
MOCK.setPhase("lobby")
local area3 = V.detectArea()
check(area3 == "lobby", "lobby murni -> lobby", tostring(area3))
MOCK.setPhase("serve")

print(string.format("\n%d passed, %d failed", pass, fail))
if fail > 0 then
    error("test failures")
end
