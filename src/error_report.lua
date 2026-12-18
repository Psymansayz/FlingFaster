-- The client drops an event handler that raises an error for the rest of the session, so one error would stop that
-- part of the plugin for good. The plugin's handlers therefore run through ErrorReport.guard: an error prints one line
-- for players to send in, and the handler keeps running on later events. The first time an error is seen, main.lua's
-- recovery runs too, to rebuild what the error may have left half made. The same error again in the same game, from
-- any handler, is neither printed nor recovered from, so one that repeats every tick costs nothing more.

local ErrorReport = {}

local seen = {} -- the errors already printed this game
ErrorReport.recover = nil -- set by main.lua: rebuilds the display

local function report(step, problem)
    problem = tostring(problem)
    if seen[problem] then return false end
    seen[problem] = true
    print("[Fling Faster] Error in " .. step .. ": " .. problem)
    return true
end

-- Called as each game starts, so an error that happens once a game is printed and recovered from in every game.
function ErrorReport.forget()
    seen = {}
end

function ErrorReport.run(step, fn, ...)
    local ran, problem = pcall(fn, ...)
    if not ran then report(step, problem) end
    return ran
end

function ErrorReport.guard(step, fn)
    return function(...)
        local ran, problem = pcall(fn, ...)
        if not ran and report(step, problem) then
            ErrorReport.run(step .. " (recovering)", ErrorReport.recover)
        end
    end
end

return ErrorReport
