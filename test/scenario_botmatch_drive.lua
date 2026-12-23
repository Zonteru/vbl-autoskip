-- scenario_botmatch_drive.lua - arena bot tutorial terdeteksi tutorial & perintah diikuti.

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

local V = MOCK.env.VblAutoskip
MOCK.time = 0
MOCK.step(1)
check(V.area == "tutorial", "arena bot tutorial -> area=tutorial", tostring(V.area))
check(V.state == "bump_task", "perintah BUMP diikuti", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "bump", "BUMP diklik", table.concat(MOCK.clicks, ","))
check(#MOCK.taps == 0, "tidak ada tap buta", string.format("taps=%d", #MOCK.taps))

MOCK.setPhase("botmatch_dive")
MOCK.time = 5
MOCK.step(1)
check(V.state == "dive_task", "perintah DIVE diikuti", tostring(V.state))
check(#MOCK.clicks == 2 and MOCK.clicks[2] == "d_dive", "DIVE diklik", table.concat(MOCK.clicks, ","))

-- coach minta SET, lalu tiba-tiba banner SKIP TUTORIAL muncul -> harus skip dulu
MOCK.setPhase("botmatch_set")
MOCK.time = 10
MOCK.step(1)
check(V.state == "set_task", "perintah SET diikuti", tostring(V.state))
check(#MOCK.clicks == 3 and MOCK.clicks[3] == "s_set", "SET diklik", table.concat(MOCK.clicks, ","))

MOCK.setPhase("banner")
MOCK.time = 12
MOCK.step(1)
check(V.state == "skip_button", "banner SKIP TUTORIAL menang atas perintah", tostring(V.state))
check(#MOCK.clicks == 4 and MOCK.clicks[4] == "banner", "banner diklik", table.concat(MOCK.clicks, ","))
check(MOCK.phase == "skipdlg", "dialog konfirmasi terbuka", tostring(MOCK.phase))

MOCK.time = 14
MOCK.step(1)
check(V.state == "skip_confirm", "dialog konfirmasi terdeteksi", tostring(V.state))
check(#MOCK.clicks == 5 and MOCK.clicks[5] == "confirm_skip", "SKIP oranye diklik",
    table.concat(MOCK.clicks, ","))

print(string.format("%d passed, %d failed", pass, fail))
if fail > 0 then
    error("test failures")
end
