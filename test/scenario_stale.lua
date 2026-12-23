-- scenario_stale.lua - sesi lama meninggalkan running=true tanpa heartbeat segar (error/hang).
-- Script baru harus ambil alih, bukan diam karena "already running".
MOCK.setPhase("serve")
MOCK.oldStopped = false
local oldGui = MOCK.new("ScreenGui")
oldGui.Name = "OldStatus"
oldGui.Parent = MOCK.hui
MOCK.oldGui = oldGui
MOCK.oldApi = {
    running = true,
    heartbeat = os.time() - 120,
    statusGui = oldGui,
    stop = function()
        MOCK.oldStopped = true
    end,
}
MOCK.env.VblAutoskip = MOCK.oldApi
