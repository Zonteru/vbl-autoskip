-- scenario_alive_drive.lua - heartbeat segar -> API lama dipertahankan, tidak ada aksi ganda.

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
check(V == MOCK.oldApi, "API lama dipertahankan", tostring(V))
MOCK.step(3)
check(MOCK.oldStopped == false, "API lama tidak di-stop", tostring(MOCK.oldStopped))
check(MOCK.env.VblAutoskip == MOCK.oldApi, "API lama masih terpasang", tostring(MOCK.env.VblAutoskip))
check(#MOCK.clicks == 0 and #MOCK.taps == 0, "tidak ada aksi dari loadstring kedua",
    string.format("clicks=%d taps=%d", #MOCK.clicks, #MOCK.taps))
check(MOCK.find(MOCK.hui, "VblAutoskipStatus") == nil, "tidak ada panel status ganda", "ada")

print(string.format("%d passed, %d failed", pass, fail))
if fail > 0 then
    error("test failures")
end
