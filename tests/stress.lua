-- Optional workload for tests/run.lua --stress. Keep mock log growth out of the measurement.
return function(ns, fire, advance, timersPending, frameCount, log, baseline)
    local function kb()
        collectgarbage("collect")
        return collectgarbage("count")
    end

    local function burst()
        for i = 1, 10000 do
            fire("UNIT_COMBAT", "target", "WOUND", "", 100, i % 7)
        end
    end

    local function cycle()
        burst()
        advance(1)
        for _ = 1, 200 do
            fire("UNIT_SPELLCAST_SUCCEEDED", "player")
            fire("UNIT_COMBAT", "target", "WOUND", "CRITICAL", 200, 1)
            advance(0.01)
            local pop = assert(VoldeMiauPopup)
            assert(pop.v.shown)
            pop.scripts.OnUpdate(pop, 4)
            assert(not pop.v.shown)
            advance(4)
            ns.RefreshOptions()
        end
        assert(timersPending() == 0, "timer did not drain")
    end

    local sounds = 0
    PlaySoundFile = function()
        sounds = sounds + 1
        return true, sounds
    end
    ns.db.volume = 100
    cycle() -- warm up all sound, portrait and history slots
    local frames = frameCount()
    local before = kb()
    burst()
    local timers = timersPending()
    local retained = kb() - before
    log(("burst: %d pending timer(s), %+.2f KiB live Lua heap"):format(timers, retained))
    if not baseline then assert(timers == 1, "expected one shared kill timer") end
    advance(1)
    local start = kb()
    for block = 1, 10 do
        cycle()
        local delta = kb() - start
        log(("block %02d: %+.2f KiB after GC, %d frames, %d timers"):format(
            block, delta, frameCount(), timersPending()))
        assert(frameCount() == frames, "new frames in steady state")
        -- Allow for VM bookkeeping and string-table resizing. Run LuaJIT with -joff.
        assert(delta < 64, "unexpected retained memory, investigate heap growth")
    end
    assert(sounds == 2200)
    log("ok  120000 normal hits, 2200 crits, popups and settings refreshes")
end
