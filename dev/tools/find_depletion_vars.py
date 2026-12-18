"""Looks for a variable that holds depletion, from the dev data: for each variable recorded in games (VAR and ANYVAR
events), how often it changed together with the status overlay's depletion bar or level (UI events), and the values
side by side for the best matches.

Usage: python -I dev/tools/find_depletion_vars.py [--db PATH] [--window N] [--top N]
"""
import argparse
import collections
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from read_dev_data import DEFAULT_DB, read_entries  # noqa: E402

BAR = "FISHCOMP_OVERLAY__RED_LARGE_PROGRESS_TEXT"
LEVEL = "FISHCOMP_OVERLAY__DEPLETION_LEVEL_TEXT"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--db", type=Path, default=DEFAULT_DB)
    parser.add_argument("--window", type=int, default=6, help="events either side that count as together")
    parser.add_argument("--top", type=int, default=12)
    arguments = parser.parse_args()
    entries = read_entries(arguments.db)
    count = entries.get("dev:event:count", 0)
    events = [entries.get(f"dev:event:{index}", "") for index in range(1, count + 1)]

    in_game = False
    depletion = []  # (event index, bar percent or None, level or None, tile)
    changes = collections.defaultdict(list)  # variable -> [(event index, old, new)]
    for index, event in enumerate(events):
        if event.startswith("START|"):
            in_game = True
        elif event.startswith(("END|", "BOOT|")):
            in_game = False
        if not in_game:
            continue
        ui = re.match(r"UI\|(\S+) visible=\S+ text=(\S*) -> visible=(\S+) text=(\S*) at=(\S+)", event)
        # Only a change of the text counts: the display also shows and hides as the player enters and leaves a habitat.
        if ui and ui.group(1) in (BAR, LEVEL) and ui.group(2) != ui.group(4):
            value = ui.group(4).rstrip("%")
            if value.isdigit():
                bar = int(value) if ui.group(1) == BAR else None
                level = int(value) if ui.group(1) == LEVEL else None
                depletion.append((index, bar, level, ui.group(5)))
        var = re.match(r"(?:ANY)?VAR\|(\S+) (\S+) id=(-?\d+) (\S*)->(\S*)", event)
        if var:
            changes[f"{var.group(1)} {var.group(3)} {var.group(2)}"].append((index, var.group(4), var.group(5)))

    if not depletion:
        sys.exit("No depletion display changes recorded in a game yet.")
    print(f"{len(depletion)} depletion display changes, {len(changes)} variables changed in games")
    scored = []
    for variable, list_of_changes in changes.items():
        positions = [change[0] for change in list_of_changes]
        near_depletion = sum(1 for change in depletion
                             if any(abs(change[0] - position) <= arguments.window for position in positions))
        near_variable = sum(1 for position in positions
                            if any(abs(change[0] - position) <= arguments.window for change in depletion))
        scored.append((near_depletion / len(depletion) * near_variable / len(positions), near_depletion,
                       near_variable, len(positions), variable))
    scored.sort(reverse=True)
    for score, near_depletion, near_variable, total, variable in scored[:arguments.top]:
        print(f"\n{variable}: with {near_depletion}/{len(depletion)} depletion changes, "
              f"{near_variable}/{total} of its changes near one")
        pairs = []
        for change in depletion[:15]:
            before = [entry for entry in changes[variable] if entry[0] <= change[0] + arguments.window]
            value = before[-1][2] if before else "?"
            shown = f"{change[1]}%" if change[1] is not None else f"level {change[2]}"
            pairs.append(f"{shown}={value}")
        print("   display = value:", ", ".join(pairs))


if __name__ == "__main__":
    main()
