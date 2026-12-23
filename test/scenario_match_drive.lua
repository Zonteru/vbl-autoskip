-- scenario_match_drive.lua - start di match: tunggu startupWait lalu berhenti tanpa aksi.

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
MOCK.step(1)
check(V.area == nil, "area belum diputuskan (masih cek ulang)", tostring(V.area))
check(V.running == true, "masih menunggu UI tutorial muncul", tostring(V.running))
check(#MOCK.clicks == 0 and #MOCK.taps == 0, "tidak ada aksi saat menunggu", activity())

-- startupWait default 30 dtk -> 60 attempt x 0.5 dtk
MOCK.step(65)
check(V.area == "other", "area=other setelah startupWait habis", tostring(V.area))
check(V.stopReason == "not_tutorial", "stopReason=not_tutorial", tostring(V.stopReason))
check(V.running == false, "loop berhenti (match bukan tutorial)", tostring(V.running))
check(V.state == nil, "tidak ada state tutorial yang dijalankan", tostring(V.state))
check(#MOCK.clicks == 0 and #MOCK.taps == 0 and MOCK.lobbyClicks == 0,
    "tidak ada click/tap sama sekali", activity())
local info = V.statusGui and MOCK.find(V.statusGui, "Info")
check(info ~= nil and info.Text:find("berhenti: bukan tutorial", 1, true) ~= nil,
    "panel status bilang berhenti: bukan tutorial", info and info.Text)

print(string.format("%d passed, %d failed", pass, fail))
if fail > 0 then
    error("test failures")
end
