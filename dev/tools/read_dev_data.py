"""Prints the dev data the dev build saved in PersistentDB (dev/dev_store.lua): one entry per game, saved when the
game ends, under "dev:game:<n>". The event log and lists of the earlier dev build ("dev:event:<n>",
"dev:list:<name>:<n>") are printed with --old. The records saved so far are kept in dev/records.db, which is read
unless --db names another database, such as the client's PluginData.db.

Usage: python -I dev/tools/read_dev_data.py [--game N] [--tag TAG ...] [--old [--boot N] [--no-lists]] [--db PATH]
  --game N    only game N (the last game is the highest number)
  --tag TAG   only records with these tags (START, CATCH, FRAMES, END, CASTTEST; for --old also VAR, ANYVAR, UI, ...)
  --old       print the old event log instead
  --boot N    with --old, only events from boot N on (the first event of each plugin load is BOOT|N)
  --no-lists  with --old, leave out the names, fishcompvars and locs lists
"""
import argparse
import shutil
import sqlite3
import tempfile
from pathlib import Path

PLUGIN_ID = "Fling Faster"
DEFAULT_DB = Path(__file__).resolve().parent.parent / "records.db"
INTEGER_TYPE = 1


def read_entries(db_path):
    # The client keeps its database open, so a copy is read.
    with tempfile.TemporaryDirectory() as folder:
        copy = Path(folder) / "PluginData.db"
        shutil.copyfile(db_path, copy)
        connection = sqlite3.connect(copy)
        rows = connection.execute("select Key, Type, Value from DataStore where PluginID = ?", (PLUGIN_ID,)).fetchall()
        connection.close()
    entries = {}
    for key, value_type, value in rows:
        if value_type == INTEGER_TYPE:
            entries[key] = int.from_bytes(value, "little", signed=True)
        else:
            # PersistentDB stores strings with a trailing NUL.
            entries[key] = (value.decode("utf-8") if isinstance(value, bytes) else str(value)).rstrip("\x00")
    return entries


def read_games(entries):
    """Each saved game's records, in order, by game number."""
    count = entries.get("dev:game:count", 0)
    return {number: entries.get(f"dev:game:{number}", "").split("\n") for number in range(1, count + 1)}


def print_old(entries, arguments, tags):
    if not arguments.no_lists:
        for name in ("names", "fishcompvars", "locs"):
            count = entries.get(f"dev:list:{name}:count", 0)
            print(f"== list {name} ({count})")
            for index in range(1, count + 1):
                print(entries.get(f"dev:list:{name}:{index}", "(missing)"))
    count = entries.get("dev:event:count", 0)
    print(f"== events ({count}, boots {entries.get('dev:boot:count', 0)})")
    boot = 0
    for index in range(1, count + 1):
        event = entries.get(f"dev:event:{index}", "(missing)")
        tag = event.split("|", 1)[0]
        if tag == "BOOT":
            boot = int(event.split("|", 1)[1])
        if boot >= arguments.boot and (tags is None or tag in tags or tag == "BOOT"):
            print(f"{index}|{event}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--game", type=int)
    parser.add_argument("--tag", nargs="*")
    parser.add_argument("--old", action="store_true")
    parser.add_argument("--boot", type=int, default=1)
    parser.add_argument("--no-lists", action="store_true")
    parser.add_argument("--db", type=Path, default=DEFAULT_DB)
    arguments = parser.parse_args()
    entries = read_entries(arguments.db)
    tags = {tag.upper() for tag in arguments.tag} if arguments.tag else None
    if arguments.old:
        print_old(entries, arguments, tags)
        return
    for number, records in read_games(entries).items():
        if arguments.game is not None and number != arguments.game:
            continue
        print(f"== game {number} ({len(records)} records)")
        for record in records:
            if tags is None or record.split("|", 1)[0] in tags:
                print(record)


if __name__ == "__main__":
    main()
