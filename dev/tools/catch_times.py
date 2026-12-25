"""Prints how many ticks each catch took at each depletion level, from the games the Catch Recorder saved (the small
plugin in dev/catch_recorder, which logs every catch and click). The games saved so far are in dev/catch_records.db; new
ones are in the client's PluginData.db.

A catch was fished at the level shown at the catch before it. Only catches in a row at one habitat with one tackle
count, as a walk or a change of tackle takes time too. "Quick-cast" are the catches with Cast clicked since the one
before.

Usage: python -I dev/tools/catch_times.py [--game N] [--lines] [--db PATH] [--add PATH]
  --game N    only game N
  --lines     print each catch as it was recorded as well
  --add PATH  first copy the games from another database, such as the client's PluginData.db, into --db
"""
import argparse
import collections
import re
import shutil
import sqlite3
import statistics
import tempfile
from pathlib import Path

PLUGIN_ID = "Catch Recorder"
DEFAULT_DB = Path(__file__).resolve().parent.parent / "catch_records.db"
CAST_VERB = "Select"


def read_games(db_path):
    """Each saved game's lines, by game number."""
    # The client keeps its database open, so a copy is read.
    with tempfile.TemporaryDirectory() as folder:
        copy = Path(folder) / "PluginData.db"
        shutil.copyfile(db_path, copy)
        connection = sqlite3.connect(copy)
        rows = connection.execute("select Key, Value from DataStore where PluginID = ? and Key like 'game:%'",
                                  (PLUGIN_ID,)).fetchall()
        connection.close()
    # PersistentDB stores strings with a trailing NUL.
    return {int(key.split(":")[1]): value.decode("utf-8").rstrip("\x00").split("\n") for key, value in sorted(rows)}


def add_games(from_path, to_path):
    """Copies the games to_path doesn't have yet. They are numbered on from its last one, as the recorder starts at 1
    again once the client's data is cleared."""
    known = read_games(to_path) if to_path.exists() else {}
    added = [lines for _, lines in sorted(read_games(from_path).items()) if lines not in known.values()]
    connection = sqlite3.connect(to_path)
    connection.execute("create table if not exists DataStore (PluginID TEXT, Key TEXT, Type INTEGER, Value BLOB, "
                       "PRIMARY KEY(PluginID, Key))")
    first = max(known, default=0) + 1
    for number, lines in enumerate(added, first):
        connection.execute("insert into DataStore values (?, ?, 3, ?)",
                           (PLUGIN_ID, f"game:{number}", "\n".join(lines).encode("utf-8") + b"\x00"))
    connection.commit()
    connection.close()
    print(f"added {len(added)} games to {to_path}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--game", type=int)
    parser.add_argument("--lines", action="store_true")
    parser.add_argument("--db", type=Path, default=DEFAULT_DB)
    parser.add_argument("--add", type=Path)
    arguments = parser.parse_args()
    if arguments.add is not None:
        add_games(arguments.add, arguments.db)
    for number, lines in read_games(arguments.db).items():
        if arguments.game is not None and number != arguments.game:
            continue
        catches = [dict(re.findall(r"(\w+)=(\S*)", line)) for line in lines]
        print(f"== game {number}: {len(catches)} catches, {sum(int(catch['weight']) for catch in catches)} kg")
        if arguments.lines:
            print("\n".join(lines))
        groups = collections.defaultdict(list)
        for before, catch in zip(catches, catches[1:]):
            same = before["habitat"] == catch["habitat"] and before["tackle"] == catch["tackle"]
            if same and catch["big"] == "0" and before["level"].isdigit():
                quick = f":{CAST_VERB}" in catch["clicks"]
                groups[int(before["level"]), quick].append(int(catch["since"]))
        for (level, quick), ticks in sorted(groups.items()):
            kind = "quick-cast" if quick else "not clicked"
            print(f"  level {level}, {kind:11}: median {statistics.median(ticks):g} ticks a catch "
                  f"({min(ticks)} to {max(ticks)}, {len(ticks)} catches)")


if __name__ == "__main__":
    main()
