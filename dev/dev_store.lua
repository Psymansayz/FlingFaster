-- Development only, kept for reference with dev/game_data_log.lua, which uses it: keeps a game's records in memory and
-- saves them to PersistentDB in one entry when the game ends, as saving each record when it happened (two writes each,
-- about 16 records a catch) cost the game time. Game n is under "dev:game:<n>", one record a line, and
-- "dev:game:count" holds the number of games; the earlier dev build's event log is under "dev:event:<n>". The records
-- saved so far are in dev/records.db, and dev/tools/read_dev_data.py reads them back (new ones with --db and the
-- client's PluginData.db).

local DevStore = {}

local GAME_COUNT_KEY = "dev:game:count"

local records = {}

function DevStore.record(tag, text)
    records[#records + 1] = tag .. "|" .. text
end

function DevStore.save()
    if #records == 0 then return end
    local number = (PersistentDB:GetInt(GAME_COUNT_KEY) or 0) + 1
    local saved = PersistentDB:SetString("dev:game:" .. number, table.concat(records, "\n"))
    if saved then PersistentDB:SetInt(GAME_COUNT_KEY, number) end
    print("[fishflingers] DEV|" .. (saved and "saved" or "could not save") .. " game " .. number .. ", " .. #records
        .. " records")
    records = {}
end

-- Calls fn with the text of each saved record of the tag, oldest first.
function DevStore.eachSavedRecord(tag, fn)
    local prefix = tag .. "|"
    for number = 1, PersistentDB:GetInt(GAME_COUNT_KEY) or 0 do
        for record in string.gmatch(PersistentDB:GetString("dev:game:" .. number) or "", "[^\n]+") do
            if string.sub(record, 1, #prefix) == prefix then fn(string.sub(record, #prefix + 1)) end
        end
    end
end

return DevStore
