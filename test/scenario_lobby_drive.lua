-- scenario_lobby_drive.lua - start di lobby: auto-deteksi area -> berhenti tanpa aksi.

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

local function activity()
    return string.format("clicks=%d taps=%d lobbyClicks=%d", #MOCK.clicks, #MOCK.taps, MOCK.lobbyClicks)
end

local V = MOCK.env.VblAutoskip
check(type(V) == "table" and V.running == true, "loop spawned", tostring(V and V.running))

MOCK.step(1)
check(V.area == "lobby", "area=lobby", tostring(V.area))
check(V.stopReason == "not_tutorial", "stopReason=not_tutorial", tostring(V.stopReason))
check(V.running == false, "loop berhenti (tidak jalan di lobby)", tostring(V.running))
check(V.state == nil, "tidak ada state tutorial yang dijalankan", tostring(V.state))
check(#MOCK.clicks == 0 and #MOCK.taps == 0 and MOCK.lobbyClicks == 0,
    "tidak ada click/tap sama sekali", activity())
local info = V.statusGui and MOCK.find(V.statusGui, "Info")
check(info ~= nil and info.Text:find("area: lobby", 1, true) ~= nil,
    "panel status menampilkan area: lobby", info and info.Text)

MOCK.time = 5
MOCK.step(5)
check(#MOCK.clicks == 0 and #MOCK.taps == 0 and MOCK.lobbyClicks == 0,
    "tetap diam setelah beberapa step", activity())

print(string.format("%d passed, %d failed", pass, fail))
if fail > 0 then
    error("test failures")
end
