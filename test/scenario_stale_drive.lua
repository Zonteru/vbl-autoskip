-- scenario_stale_drive.lua - heartbeat basi -> sesi baru ambil alih & langsung kerja.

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
check(V ~= MOCK.oldApi, "API baru mengambil alih", tostring(V))
check(MOCK.oldStopped == true, "API lama di-stop", tostring(MOCK.oldStopped))
check(MOCK.oldGui.Parent == nil, "panel status lama dihapus", tostring(MOCK.oldGui.Parent))
check(V.running == true, "loop baru jalan", tostring(V.running))
check(type(V.heartbeat) == "number" and os.time() - V.heartbeat <= 2,
    "heartbeat baru segar", tostring(V.heartbeat))

MOCK.time = 0
MOCK.step(1)
check(V.area == "tutorial", "area=tutorial", tostring(V.area))
check(V.state == "serve_task", "state=serve_task", tostring(V.state))
check(#MOCK.clicks == 1 and MOCK.clicks[1] == "toss", "TOSS diklik", table.concat(MOCK.clicks, ","))

print(string.format("%d passed, %d failed", pass, fail))
if fail > 0 then
    error("test failures")
end
