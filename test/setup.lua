-- setup.lua - fake tutorial UI for the vbl_autoskip mock harness.
-- Every phase lives in its own ScreenGui; MOCK.setPhase() enables just one.

local function inst(cls, props)
    local o = MOCK.new(cls)
    for k, v in pairs(props or {}) do
        o[k] = v
    end
    return o
end

local function vec(x, y)
    return Vector2.new(x, y)
end

local pg = MOCK.playerGui

MOCK.time = 0
MOCK.taps = {}
MOCK.clicks = {}
MOCK.lobbyClicks = 0

local guis = {}
MOCK.guis = guis

local function makeGui(key, name)
    local g = inst("ScreenGui", { Name = name, Enabled = false, Parent = pg })
    guis[key] = g
    return g
end

-- serve phase: CHOOSE POWER / SERVES x/3 / instruction pill / TOSS card
local serveGui = makeGui("serve", "TutorialServe")
inst("TextLabel", { Name = "Counter", Text = "SERVES 1/3", Parent = serveGui })
inst("TextLabel", { Name = "Title", Text = "CHOOSE POWER", Parent = serveGui })
inst("TextLabel", { Name = "Hint", Text = "Click then TOSS then to serve", Parent = serveGui })
local tossBtn = inst("ImageButton", {
    Name = "TossButton",
    AbsolutePosition = vec(594, 628),
    AbsoluteSize = vec(80, 60),
    Parent = serveGui,
})
inst("TextLabel", { Name = "TossLabel", Text = "TOSS", Parent = tossBtn })
tossBtn.MouseButton1Click:Connect(function()
    MOCK.clicks[#MOCK.clicks + 1] = "toss"
end)
MOCK.tossBtn = tossBtn

-- set phase: Coach Taichou dialog + SETS x/3 + SET card
local setGui = makeGui("set", "TutorialSet")
inst("TextLabel", { Name = "Speaker", Text = "COACH TAICHOU", Parent = setGui })
inst("TextLabel", { Name = "Line", Text = "It dropped! Stand on the spot and set it.", Parent = setGui })
inst("TextLabel", { Name = "Counter", Text = "SETS 0/3", Parent = setGui })
local setBtn = inst("ImageButton", {
    Name = "SetButton",
    AbsolutePosition = vec(594, 625),
    AbsoluteSize = vec(80, 60),
    Parent = setGui,
})
inst("TextLabel", { Name = "SetLabel", Text = "SET", Parent = setBtn })
setBtn.MouseButton1Click:Connect(function()
    MOCK.clicks[#MOCK.clicks + 1] = "set"
end)
MOCK.setBtn = setBtn

-- spike phase: SPIKE title / SPIKES x/3 / instruction pill / SPIKE action card
local spikeGui = makeGui("spike", "TutorialSpike")
inst("TextLabel", { Name = "Counter", Text = "SPIKES 2/3", Parent = spikeGui })
inst("TextLabel", { Name = "Title", Text = "SPIKE", Parent = spikeGui })
inst("TextLabel", { Name = "Hint", Text = "JUMP then SPIKE to spike", Parent = spikeGui })
local spikeBtn = inst("ImageButton", {
    Name = "SpikeCard",
    AbsolutePosition = vec(1015, 590),
    AbsoluteSize = vec(80, 60),
    Parent = spikeGui,
})
inst("TextLabel", { Name = "SpikeLabel", Text = "SPIKE", Parent = spikeBtn })
spikeBtn.MouseButton1Click:Connect(function()
    MOCK.clicks[#MOCK.clicks + 1] = "spikecard"
end)
MOCK.spikeBtn = spikeBtn

-- skip prompt (label, not a button) + the loading-screen tip that must be ignored
local skipGui = makeGui("skip", "CutsceneSkip")
inst("TextLabel", { Name = "SkipLabel", Text = "PRESS ANY BUTTON TO SKIP", Parent = skipGui })
local tipGui = makeGui("tip", "LoadingTip")
inst("TextLabel", { Name = "TipLabel", Text = "TIP: Toss, jump and spike to serve.", Parent = tipGui })

-- separate screen with a real SKIP button (optional skip button variant)
local skipBtnGui = makeGui("skipbtn", "TutorialSkipButton")
local skipButton = inst("TextButton", {
    Name = "SkipButton",
    Text = "SKIP",
    Parent = skipBtnGui,
})
skipButton.MouseButton1Click:Connect(function()
    MOCK.clicks[#MOCK.clicks + 1] = "skipbtn"
end)
MOCK.skipButton = skipButton

-- generic continue prompt
local continueGui = makeGui("continue", "DialogContinue")
inst("TextLabel", { Name = "Prompt", Text = "Tap anywhere to continue", Parent = continueGui })

-- "SKIP TUTORIAL" banner (TextButton, top-right pill) -> opens the confirm dialog
local bannerGui = makeGui("banner", "TutorialSkipBanner")
local bannerBtn = inst("TextButton", {
    Name = "SkipTutorialButton",
    Text = "SKIP TUTORIAL",
    AbsolutePosition = vec(1090, 8),
    AbsoluteSize = vec(182, 44),
    Parent = bannerGui,
})
bannerBtn.MouseButton1Click:Connect(function()
    MOCK.clicks[#MOCK.clicks + 1] = "banner"
    MOCK.openSkipDialog()
end)
MOCK.bannerBtn = bannerBtn

-- confirm dialog: title "SKIP TUTORIAL" + question + ImageButtons SKIP (orange) / KEEP PLAYING.
-- Like the real game, the banner stays visible behind the dialog.
local dlgGui = makeGui("skipdlg", "SkipConfirmDialog")
inst("TextLabel", { Name = "Title", Text = "SKIP TUTORIAL", Parent = dlgGui })
inst("TextLabel", { Name = "Question", Text = "Head straight\nto a real\nmatch?", Parent = dlgGui })
local keepBtn = inst("ImageButton", {
    Name = "KeepPlayingButton",
    AbsolutePosition = vec(650, 476),
    AbsoluteSize = vec(170, 70),
    Parent = dlgGui,
})
inst("TextLabel", { Name = "KeepLabel", Text = "KEEP PLAYING", Parent = keepBtn })
keepBtn.MouseButton1Click:Connect(function()
    MOCK.clicks[#MOCK.clicks + 1] = "keep"
    MOCK.closeSkipDialog()
end)
local confirmBtn = inst("ImageButton", {
    Name = "ConfirmSkipButton",
    AbsolutePosition = vec(452, 478),
    AbsoluteSize = vec(176, 70),
    Parent = dlgGui,
})
inst("TextLabel", { Name = "ConfirmLabel", Text = "SKIP", Parent = confirmBtn })
confirmBtn.MouseButton1Click:Connect(function()
    MOCK.clicks[#MOCK.clicks + 1] = "confirm_skip"
    MOCK.closeSkipDialog()
end)
MOCK.keepBtn = keepBtn
MOCK.confirmBtn = confirmBtn

-- same dialog rendered with plain labels only (no clickable handlers) -> fallback tap
local plainGui = makeGui("skipdlg_plain", "SkipConfirmPlain")
inst("TextLabel", { Name = "Title", Text = "SKIP TUTORIAL", Parent = plainGui })
inst("TextLabel", { Name = "Question", Text = "Head straight to a real match?", Parent = plainGui })
inst("TextLabel", { Name = "SkipWord", Text = "SKIP", Parent = plainGui })
inst("TextLabel", { Name = "KeepWord", Text = "KEEP PLAYING", Parent = plainGui })

-- pure unknown screen
local unknownGui = makeGui("unknown", "Mystery")
inst("TextLabel", { Name = "Weird", Text = "Something weird", Parent = unknownGui })

-- lobby bottom bar
local lobbyGui = makeGui("lobby", "LobbyBar")
for _, label in ipairs({ "Play", "Abilities", "Styles", "Inventory", "Shop", "Career", "Clan", "Settings" }) do
    local b = inst("TextButton", { Name = label, Text = label, Parent = lobbyGui })
    b.MouseButton1Click:Connect(function()
        MOCK.lobbyClicks = MOCK.lobbyClicks + 1
    end)
end

-- mobile controls: PlayerGui.TouchGui.TouchControlFrame.JumpButton
local touchGui = inst("ScreenGui", { Name = "TouchGui", Enabled = true, Parent = pg })
local touchFrame = inst("Frame", { Name = "TouchControlFrame", Parent = touchGui })
local jumpBtn = inst("ImageButton", {
    Name = "JumpButton",
    AbsolutePosition = vec(1120, 610),
    AbsoluteSize = vec(80, 80),
    Parent = touchFrame,
})
jumpBtn.MouseButton1Click:Connect(function()
    MOCK.clicks[#MOCK.clicks + 1] = "jumpbtn"
end)
MOCK.touchGui = touchGui
MOCK.jumpBtn = jumpBtn

-- TOSS card yang cuma dengerin Activated (MouseButton1Click 0 koneksi)
local actGui = makeGui("activated", "TutorialActivated")
inst("TextLabel", { Name = "Counter", Text = "SERVES 2/3", Parent = actGui })
inst("TextLabel", { Name = "Title", Text = "CHOOSE POWER", Parent = actGui })
local actBtn = inst("ImageButton", {
    Name = "TossButton",
    AbsolutePosition = vec(594, 628),
    AbsoluteSize = vec(80, 60),
    Parent = actGui,
})
inst("TextLabel", { Name = "TossLabel", Text = "TOSS", Parent = actBtn })
actBtn.Activated:Connect(function()
    MOCK.clicks[#MOCK.clicks + 1] = "activated_toss"
end)
MOCK.actBtn = actBtn

-- TOSS card tanpa handler sama sekali di dua sinyal -> clickButton false -> rawTap tengah tombol
local deadGui = makeGui("deadbtn", "TutorialDeadButton")
inst("TextLabel", { Name = "Counter", Text = "SERVES 3/3", Parent = deadGui })
inst("TextLabel", { Name = "Title", Text = "CHOOSE POWER", Parent = deadGui })
local deadBtn = inst("ImageButton", {
    Name = "TossButton",
    AbsolutePosition = vec(594, 628),
    AbsoluteSize = vec(80, 60),
    Parent = deadGui,
})
inst("TextLabel", { Name = "TossLabel", Text = "TOSS", Parent = deadBtn })
MOCK.deadBtn = deadBtn

-- character with humanoid (Humanoid.Jump fallback)
local char = inst("Model", { Name = "LocalPlayer", Parent = workspace })
local hum = inst("Humanoid", { Name = "Humanoid", Parent = char })
hum.Jump = false
MOCK.lp.Character = char
MOCK.hum = hum

-- VirtualUser: records every synthetic tap
local vu = game:GetService("VirtualUser")
rawset(vu, "CaptureController", function() end)
rawset(vu, "ClickButton1", function(self, pos)
    MOCK.taps[#MOCK.taps + 1] = { x = pos.X, y = pos.Y }
    return true
end)

-- config: deterministic clock + small nudge threshold
MOCK.env.VblAutoskipConfig = {
    now = function()
        return MOCK.time
    end,
    verbose = false,
    poll = 0.25,
    unknownNudgeAfter = 1.0,
    nudgeCooldown = 0.5,
}

function MOCK.setPhase(name)
    MOCK.phase = name
    for _, g in pairs(guis) do
        g.Parent = pg
        g.Enabled = false
    end
    if name == "skip" then
        guis.skip.Enabled = true
        guis.tip.Enabled = true
    elseif name == "loading" then
        guis.tip.Enabled = true
    elseif guis[name] then
        guis[name].Enabled = true
    end
end

function MOCK.openSkipDialog()
    MOCK.phase = "skipdlg"
    guis.skipdlg.Enabled = true
end

function MOCK.closeSkipDialog()
    guis.skipdlg.Enabled = false
end

-- match HUD (non-tutorial, non-lobby area): HOME/AWAY score, BUMP/SET/DIVE, RETURN TO LOBBY
local matchGui = makeGui("match", "MatchHud")
inst("TextLabel", { Name = "Home", Text = "HOME", Parent = matchGui })
inst("TextLabel", { Name = "Score", Text = "0 - 15", Parent = matchGui })
inst("TextLabel", { Name = "Away", Text = "AWAY", Parent = matchGui })
inst("TextButton", { Name = "Bump", Text = "BUMP", Parent = matchGui })
inst("TextButton", { Name = "SetMid", Text = "SET", Parent = matchGui })
inst("TextButton", { Name = "Dive", Text = "DIVE", Parent = matchGui })
inst("TextButton", { Name = "ReturnLobby", Text = "RETURN TO LOBBY", Parent = matchGui })
inst("TextLabel", { Name = "TipMatch", Text = "TIP: The receiving team can't block or spike a serve.", Parent = matchGui })

-- tutorial arena: main bareng bot tutorial -> HUD match + perintah Coach Taichou random.
-- Ada tombol HUD BUMP / SET / DIVE; yang diklik harus yang diperintah coach.
local function addHudButtons(g, prefix)
    for _, d in ipairs({ { "Bump", "BUMP" }, { "Set", "SET" }, { "Dive", "DIVE" } }) do
        local b = inst("TextButton", { Name = d[1], Text = d[2], Parent = g })
        b.MouseButton1Click:Connect(function()
            MOCK.clicks[#MOCK.clicks + 1] = (prefix or "") .. string.lower(d[2])
        end)
    end
end

local function makeBotMatch(key, name, line, prefix)
    local g = makeGui(key, name)
    inst("TextLabel", { Name = "Home", Text = "HOME", Parent = g })
    inst("TextLabel", { Name = "Score", Text = "0 - 3", Parent = g })
    inst("TextLabel", { Name = "Away", Text = "AWAY", Parent = g })
    inst("TextLabel", { Name = "Speaker", Text = "COACH TAICHOU", Parent = g })
    inst("TextLabel", { Name = "Line", Text = line, Parent = g })
    inst("TextButton", { Name = "ReturnLobby", Text = "RETURN TO LOBBY", Parent = g })
    addHudButtons(g, prefix)
end

makeBotMatch("botmatch_bump", "TutorialBotMatchBump", "BUMP! Get under the ball and bump it back.", "")
makeBotMatch("botmatch_set", "TutorialBotMatchSet", "SET! Set it high for your teammate.", "s_")
makeBotMatch("botmatch_dive", "TutorialBotMatchDive", "DIVE! It is going short, dive for it.", "d_")

-- Coach Taichou ngobrol tanpa kata perintah -> tap dialog buat lanjut
local coachIntroGui = makeGui("coachintro", "CoachIntro")
inst("TextLabel", { Name = "Speaker", Text = "COACH TAICHOU", Parent = coachIntroGui })
inst("TextLabel", { Name = "Line", Text = "Welcome to the court! Let me show you around first.", Parent = coachIntroGui })

-- continue prompt with a real NEXT button (instructions panel)
local nextGui = makeGui("continuebtn", "InstructionsPanel")
inst("TextLabel", { Name = "Head", Text = "INSTRUCTIONS", Parent = nextGui })
inst("TextLabel", { Name = "Body", Text = "Click NEXT to continue", Parent = nextGui })
local nextBtn = inst("TextButton", {
    Name = "NextButton",
    Text = "NEXT",
    AbsolutePosition = vec(240, 400),
    AbsoluteSize = vec(90, 40),
    Parent = nextGui,
})
nextBtn.MouseButton1Click:Connect(function()
    MOCK.clicks[#MOCK.clicks + 1] = "nextbtn"
end)

MOCK.setPhase(MOCK.initialPhase or "serve")
