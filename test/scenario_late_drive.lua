-- scenario_late_drive.lua - start loading, lalu UI tutorial muncul -> tetap jalan.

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
MOCK.step(2)
check(V.area == nil, "loading -> masih menunggu (2 attempt)", tostring(V.area))
check(V.stopReason == nil, "belum ada stopReason saat menunggu", tostring(V.stopReason))
check(V.running == true, "loop masih hidup saat loading", tostring(V.running))
check(#MOCK.clicks == 0 and #MOCK.taps == 0, "tidak ada aksi selama loading",
    string.format("clicks=%d taps=%d", #MOCK.clicks, #MOCK.taps))

MOCK.setPhase("serve")
MOCK.step(1)
check(V.area == "tutorial", "serve muncul -> area=tutorial", tostring(V.area))
check(V.state == "serve_task", "serve task langsung dijalankan", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "toss", "TOSS diklik setelah loading",
    table.concat(MOCK.clicks, ","))

print(string.format("%d passed, %d failed", pass, fail))
if fail > 0 then
    error("test failures")
end
