-- scenario_alive.lua - sesi lama masih hidup (heartbeat segar): loadstring ulang ditolak.
MOCK.setPhase("serve")
MOCK.oldStopped = false
MOCK.oldApi = {
    running = true,
    heartbeat = os.time(),
    stopped = false,
    stop = function()
        MOCK.oldStopped = true
    end,
}
MOCK.env.VblAutoskip = MOCK.oldApi
