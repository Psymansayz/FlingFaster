"""Writes docs/fishcomp_variables.html: a table for each FISHCOMP varp with its varbits (field, length, description),
from the variable scan the dev build saved in PersistentDB ("fishcompvars" list) and the descriptions below, which come
from the dev data of 2026-12-15 (270 catches, one big fish hooked), those of the big fish and the assists from all of
dev/records.db (five big fish hooked and two of them caught, and two assists).

Usage: python -I dev/tools/fishcomp_variables_page.py [--db PATH]
"""
import argparse
import html
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from read_dev_data import DEFAULT_DB, read_entries  # noqa: E402

OUTPUT = Path(__file__).resolve().parents[2] / "docs" / "fishcomp_variables.html"
USED = "Used by the plugin."
NAME_ONLY = "Only the name says so: it never changed in a game."

# Varbit or VarClient name (without FISHCOMP_) -> description. "used" marks what the plugin reads.
DESCRIPTIONS = {
    # p475
    "POH_COSTUME_FISHCOMP_FISHING_OUTFIT": "The fishing outfit is stored in the player-owned house costume room. "
    + NAME_ONLY,
    # p1521 PERM1
    "HEAVIEST": "This game's heaviest catch, in kg. Set to the catch's weight at each of its 27 rises; 0 after a game.",
    "TOTAL_FISH": USED + " This game's catch count. +1 at all 270 catches; 0 after a game.",
    "HEAVY_FISH_CAUGHT": USED + " This game's catches of the heaviest species. In each of the three games where it "
    "rose, it rose on every catch of one species and of no other; in the one game with Ratings classes recorded, that "
    "species was the one fish without a lighter class. A rise at a catch marks that fish as the heaviest.",
    "CAME_FROM_UPDATE": "Where the player came from before the game, being updated. " + NAME_ONLY,
    "CAME_FROM_UPDATED": "Where the player came from before the game has been updated. " + NAME_ONLY,
    "INTRO_CHAT": "The introduction chat has been seen (1). " + NAME_ONLY,
    "FISHING_GUILD_2_RUNONCE": "Not Fish Flingers: a one-off flag of the Fishing Guild (1), by its name. It sits in "
    "this varp's bit 18 and has the one id missing from the FISHCOMP varbits' run (4628 to 4704).",
    # p1522 PERM2
    "RATING": "Never changed (0 throughout): not understood.",
    "CAREER_HEAVIEST_FISH": "The heaviest fish ever caught, in kg (199).",
    "CAREER_TOTAL_FISH": "Named a career total, but it stayed 156 over 8 games, so it is likely the best number of "
    "fish in one game.",
    "CAREER_RATING": "A career rating, changed after some games (59 to 61).",
    # p1523 PERM3
    "CAREER_TOTAL_ASSISTS": "Named the big fish assisted over all games, but it stayed 6 through two games "
    "with an assist each. Not understood.",
    "COMPETITIONS_PLAYED": "Games played: +1 after each game (53 to 60).",
    "TICKETS_LEFT": "Tickets left (15). " + NAME_ONLY,
    # p1524 PERM4
    "CAREER_MEDALS": "Medals won over all games: rises after a game (114 to 119).",
    "CAREER_AWARDS": "Awards won over all games: rises after a game (72 to 85).",
    # p1525 PERM5
    "NEXT_CLAIM_DAY": "The day (a day count, 5549) a reward can next be claimed. " + NAME_ONLY,
    "HINT_FISH": "Named the clue's fish, but it stayed 5 (pike) through every recorded game, while the fisherman's "
    "clues were about herring, trout, cod, salmon and bass: not the current clue. No variable changed as a clue was "
    "given (every change was recorded around six clues), so the clue reaches the client only as dialogue text.",
    "HINT_TYPE": "Named the clue's kind, but it stayed 2 through every recorded game, whichever part the clue was "
    "about. Not the current clue (see HINT_FISH).",
    "LAST_GAME_WORLD": "Named the last game's world. 205 at every load, but every load was on the same world, so "
    "whether it is the last game's world or the current one is untested (the WORLD event of each load records it "
    "beside the variables named WORLD).",
    "CAME_FROM": "Where the player came from before the game. " + NAME_ONLY,
    # p1526 PERM6
    "HAD_REWARDS_INTRO": "The rewards introduction has been seen (1). " + NAME_ONLY,
    "FISH_TOKENS": "Reward tokens held: rises after a game (379 to 458).",
    "REWARD_GLOVES_1": "A rewards shop choice (gloves). " + NAME_ONLY,
    "REWARD_GLOVES_2": "A rewards shop choice (gloves). " + NAME_ONLY,
    "REWARD_BAIT_1": "A rewards shop choice (bait, 1). " + NAME_ONLY,
    "TOP_RATING_FISH_1": USED + " 1 once fish 1's (herring's) tackle is found this game; 0 after the game.",
    "TOP_RATING_FISH_2": USED + " 1 once fish 2's (cod's) tackle is found this game; 0 after the game.",
    "TOP_RATING_FISH_3": USED + " 1 once fish 3's (bass's) tackle is found this game; 0 after the game.",
    "TOTAL_BIG_FISH": USED + " This game's own big fish caught: +1 at both that were caught, and not at the two "
    "assists; 0 after the game.",
    "BIGFISH_CHANCE": USED + " Rises by one on some perfect catches, never on others: 22 rises in 80 perfect catches "
    "in one game, 9 in 34 in another, none in 11 in a solo game (the wiki: big fish need other players), and "
    "it stayed 4 through 35 perfect catches in a game reloaded part-way. It is 10 while a big fish is hooked: it "
    "jumped to 10 five times, from 4, 5, 6 and 9, "
    "and fell to 0 after. The one hook with chat recorded matched \"You have hooked a big fish!\" and \"You unhook the "
    "big fish...\". Like this game's other values it is reset to 0 when the game ends (the two drops from 3 and 4 "
    "without a hook were both in the end-of-game batch, with the results screen opening).",
    # p1527 PERM7
    "REWARD_BAIT_3": "A rewards shop choice (bait). " + NAME_ONLY,
    "REWARD_EQUIP_1": "A rewards shop choice (equipment). " + NAME_ONLY,
    "REWARD_EQUIP_2": "A rewards shop choice (equipment). " + NAME_ONLY,
    "REWARD_EQUIP_3": "A rewards shop choice (equipment). " + NAME_ONLY,
    "REWARD_EQUIP_4": "A rewards shop choice (equipment). " + NAME_ONLY,
    "REWARD_EQUIP_5": "A rewards shop choice (equipment). " + NAME_ONLY,
    "REWARD_TACKLE_BOX_LEVEL": "The tackle box's level (5). " + NAME_ONLY,
    # p1528 PERM8
    "REWARD_BAIT_AMOUNT_1": "Reward bait held (150). " + NAME_ONLY,
    "REWARD_BAIT_AMOUNT_2": "Reward bait held. " + NAME_ONLY,
    "REWARD_BAIT_AMOUNT_3": "Reward bait held. " + NAME_ONLY,
    "TOP_RATING_FISH_4": USED + " 1 once fish 4's (trout's) tackle is found this game; 0 after the game.",
    "TOP_RATING_FISH_5": USED + " 1 once fish 5's (pike's) tackle is found this game; 0 after the game.",
    # p1529 PERM9
    "REWARD_GLOVES_AMOUNT_1": "Reward gloves held. " + NAME_ONLY,
    "REWARD_GLOVES_AMOUNT_2": "Reward gloves held. " + NAME_ONLY,
    "UNLOCKED_OUTFIT_HAT": "The fishing outfit's hat is unlocked (1). " + NAME_ONLY,
    "UNLOCKED_OUTFIT_BODY": "The fishing outfit's body is unlocked (1). " + NAME_ONLY,
    "UNLOCKED_OUTFIT_LEGS": "The fishing outfit's legs are unlocked (1). " + NAME_ONLY,
    "UNLOCKED_OUTFIT_BOOTS": "The fishing outfit's boots are unlocked (1). " + NAME_ONLY,
    "REWARD_OUTFIT_HAT_1": "An outfit reward (hat, 1). " + NAME_ONLY,
    "REWARD_OUTFIT_BODY_1": "An outfit reward (body, 1). " + NAME_ONLY,
    "REWARD_OUTFIT_LEGS_1": "An outfit reward (legs, 1). " + NAME_ONLY,
    "REWARD_OUTFIT_BOOTS_1": "An outfit reward (boots, 1). " + NAME_ONLY,
    "DEPOSIT_BOX": "The deposit box is unlocked. " + NAME_ONLY,
    # p1530 PERM10
    "REWARD_BAIT_2": "A rewards shop choice (bait). " + NAME_ONLY,
    "REWARD_EQUIP_AMOUNT": "Reward equipment held. " + NAME_ONLY,
    "TOP_RATING_FISH_6": USED + " 1 once fish 6's (salmon's) tackle is found this game; 0 after the game.",
    "AVERAGE_RATING_PERCENT": "This game's average catch rating: after each catch, average += floor((rating - "
    "average) / catches so far). Exact for all 210 catches in games recorded from their start.",
    # p1531 PERM11
    "TOTAL_WEIGHT": USED + " This game's total weight caught, in kg: + the catch's weight at all 270 catches.",
    "CAREER_TOTAL_WEIGHT": "Named a career total weight, but it stayed 15349 over 8 games. Not understood.",
    # p1532 PERM12
    "REWARD_FISH_1": "A rewards shop choice (fish, 16). " + NAME_ONLY,
    "REWARD_FISH_AMOUNT_1": "Reward fish held (6). " + NAME_ONLY,
    "TELEBANKS": "Telebank charges held. " + NAME_ONLY,
    "HISTORY_CLOSED": "The catch history is closed. " + NAME_ONLY,
    "RELAUNCH_2012_HAD_TICKETS": "The player had tickets when the game was relaunched in 2012 (1). " + NAME_ONLY,
    # p1533
    "CAREER_RATING_DECIMAL": "A career rating's decimal part. " + NAME_ONLY,
    "TOTAL_ASSISTS": "Named this game's big fish assisted, but it stays 0 when the player assists. The plugin reads the "
    "count from the status overlay's text.",
    "CAME_FROM_ID": "Where the player came from before the game. " + NAME_ONLY,
    # p1535 TEMP1
    "DISTANCE": USED + " The distance (total weight) of the tackle on the line: equal to the catch's after all 270 "
    "catches. Changed only by a catch or a recast.",
    "BAIT": USED + " The bait on the line, in the game's value order: equal to the catch's after all 270 catches.",
    "HOOK": USED + " The hook on the line, in the game's value order: equal to the catch's after all 270 catches.",
    "WEIGHT_1": "The server's copy of the small weight button: 1 while pressed. Equal to the panel's at all 270 "
    "catches.",
    "WEIGHT_2": "The server's copy of the medium weight button: 2 while pressed. Equal to the panel's at all 270 "
    "catches.",
    "WEIGHT_3": "The server's copy of the large weight button: 3 while pressed. Equal to the panel's at all 270 "
    "catches.",
    "WEIGHT_4": "A fourth weight button the panel doesn't have. Never changed.",
    "WEIGHT_5": "A fifth weight button the panel doesn't have. Never changed.",
    "NEW_BAIT": "The server's copy of the panel's bait (the next cast's): matched 231 of 231 times.",
    "NEW_HOOK": "The server's copy of the panel's hook (the next cast's): matched 231 of 231 times.",
    "REWARD_SHOP_ITEM": "The item chosen in the rewards shop. " + NAME_ONLY,
    # p7858 PERM13
    "REWARD_URN_AMOUNT_1": "Reward urns held. " + NAME_ONLY,
    "REWARD_URN_AMOUNT_2": "Reward urns held. " + NAME_ONLY,
    "REWARD_URN_AMOUNT_3": "Reward urns held. " + NAME_ONLY,
    "REWARD_URN_AMOUNT_4": "Reward urns held. " + NAME_ONLY,
    "REWARD_URN_AMOUNT_5": "Reward urns held. " + NAME_ONLY,
    # VarClients
    "CLIENT_WEIGHT_1": USED + " The small weight button: 1 while pressed, else 0.",
    "CLIENT_WEIGHT_2": USED + " The medium weight button: 2 while pressed, else 0.",
    "CLIENT_WEIGHT_3": USED + " The large weight button: 3 while pressed, else 0.",
    "CLIENT_WEIGHT_4": "A fourth weight button the panel doesn't have: always -1.",
    "CLIENT_WEIGHT_5": "A fifth weight button the panel doesn't have: always -1.",
    "CLIENT_BAIT": USED + " The control panel's bait, in the game's value order (1 worm ... 8 grey moth); 0 for none.",
    "CLIENT_HOOK": USED + " The control panel's hook, in the game's value order (1 standard ... 6 double); 0 for "
    "none.",
    "RESULT_FISH": USED + " The last catch's fish (1 herring, 2 cod, 3 bass, 4 trout, 5 pike, 6 salmon). The results "
    "are sent in the order fish, habitat, weight, bait, hook, distance, big fish, rating; -1 when cleared, and a "
    "reconnect sends the cleared values.",
    "RESULT_WEIGHT": USED + " The last catch's weight, in kg.",
    "RESULT_HABITAT": USED + " The last catch's habitat (1 lake, 2 river, 3 beach, 4 docks).",
    "RESULT_BAIT": USED + " The last catch's bait.",
    "RESULT_HOOK": USED + " The last catch's hook.",
    "RESULT_DISTANCE": USED + " The last catch's distance.",
    "RESULT_RATING": USED + " The last catch's rating, a whole percentage (0, 16, 33, 50, 66, 83 or 100), sent last: "
    "its arrival is a catch, unless it is -1.",
    "RESULT_BIG_FISH": USED + " 1 on the catch of the player's own big fish, 2 on one they assisted with, 0 on every "
    "other.",
    "REWARDS_SHOP_SPECIES_1": "A fish for sale in the rewards shop (an item). " + NAME_ONLY,
    "REWARDS_SHOP_QUANTITY_1": "How many of it. " + NAME_ONLY,
    "REWARDS_SHOP_SPECIES_2": "A second fish for sale in the rewards shop (an item). " + NAME_ONLY,
    "REWARDS_SHOP_QUANTITY_2": "How many of it. " + NAME_ONLY,
    "REWARDS_SHOP_EXTRAS_TAB": "The rewards shop's extras tab. " + NAME_ONLY,
    "REWARDS_SHOP_TACKLE_TAB": "The rewards shop's tackle tab. " + NAME_ONLY,
}

STYLE = """
body { font-family: system-ui, sans-serif; margin: 2rem auto; max-width: 70rem; padding: 0 1rem; line-height: 1.45;
  color: #1d1d1f; background: #fafafa; }
h1 { font-size: 1.6rem; } h2 { font-size: 1.15rem; margin: 2.2rem 0 0.5rem; }
h2 code { font-size: 1.05rem; } .domain { color: #6e6e73; font-weight: normal; font-size: 0.95rem; }
p { max-width: 52rem; } code { font-family: ui-monospace, Consolas, monospace; }
table { border-collapse: collapse; width: 100%; background: #fff; box-shadow: 0 1px 2px rgba(0,0,0,0.08); }
th, td { border: 1px solid #d2d2d7; padding: 0.45rem 0.65rem; text-align: left; vertical-align: top; }
th { background: #f0f0f3; font-weight: 600; } td.field { white-space: nowrap; width: 1%; }
td.length { white-space: nowrap; width: 1%; color: #3a3a3c; }
tr.used td.field { border-left: 4px solid #2f7d32; } tr.gap td { color: #8e8e93; font-style: italic; }
.tag { display: inline-block; font-size: 0.75rem; font-weight: 600; color: #fff; background: #2f7d32;
  border-radius: 0.25rem; padding: 0 0.35rem; margin-right: 0.35rem; }
.toc { columns: 3; font-size: 0.95rem; }
"""


# The scan marks what it listed besides the FISHCOMP variables: " nearby" (an id close to a FISHCOMP one), " shares"
# (another varbit on a varp holding a FISHCOMP value) or " world".
KIND = r"(?: (nearby|shares|world))?$"


def read_variables(db):
    entries = read_entries(db)
    varps, varbits, clients = {}, [], []
    for index in range(1, entries.get("dev:list:fishcompvars:count", 0) + 1):
        line = entries[f"dev:list:fishcompvars:{index}"]
        bit = re.match(r"VarPlayer b(\d+) (\S+) base p(\d+) mask (\d+) value (.*?)" + KIND, line)
        varp = re.match(r"VarPlayer (\d+) (\S+) value (.*?)" + KIND, line)
        client = re.match(r"VarClient (\d+) (\S+) value (.*?)" + KIND, line)
        if bit:
            varbits.append({"id": int(bit.group(1)), "name": bit.group(2), "base": int(bit.group(3)),
                            "mask": int(bit.group(4)) & 0xFFFFFFFF, "kind": bit.group(6) or "fishcomp"})
        elif varp:
            varps[int(varp.group(1))] = {"name": varp.group(2), "kind": varp.group(4) or "fishcomp"}
        elif client:
            clients.append({"id": int(client.group(1)), "name": client.group(2), "kind": client.group(4) or "fishcomp"})
    return varps, varbits, clients


def describe(name, kind="fishcomp"):
    short = name.replace("FISHCOMP_", "", 1) if name.startswith("FISHCOMP_") else name
    text = DESCRIPTIONS.get(short) or DESCRIPTIONS.get(name)
    what = "An unnamed variable" if name == "nil" else "Not named FISHCOMP"
    if text is None and kind == "shares":
        text = what + ": another varbit on this varp."
    if text is None and kind == "world":
        text = what + ", but named WORLD: listed to find which variable holds the current world. Not looked at yet."
    if text is None and kind == "nearby":
        text = what + " and named for another part of the game; listed because its id is within 10 of a FISHCOMP "
        "variable's. Its changes in a game haven't been looked at yet."
    text = text or "No description yet."
    used = text.startswith(USED)
    if used:
        text = text[len(USED):].strip()
    return used, text


def row(field, length, text, used=False, gap=False):
    css = ' class="used"' if used else ' class="gap"' if gap else ""
    tag = '<span class="tag">used</span>' if used else ""
    return (f"<tr{css}><td class=\"field\">{field}</td><td class=\"length\">{length}</td>"
            f"<td>{tag}{html.escape(text)}</td></tr>")


def bit_range(low, high):
    return f"{high - low + 1} bit{'s' if high > low else ''} ({low}&ndash;{high})" if high > low else f"1 bit ({low})"


def varp_table(base, name, bits, complete):
    gap_text = ("No varbit uses these bits: every varbit id up to 70,000 on this varp was checked." if complete
                else "No listed varbit uses these bits. Other varbits on this varp weren't listed by the scan, so "
                "these bits may still be used.")
    rows = []
    covered = 0
    entries = []
    for bit in bits:
        low = (bit["mask"] & -bit["mask"]).bit_length() - 1
        high = bit["mask"].bit_length() - 1
        covered |= bit["mask"]
        entries.append((low, high, bit))
    position = 0
    for low, high, bit in sorted(entries, key=lambda entry: entry[0]):
        if low > position:
            rows.append(row("<em>not in a varbit</em>", bit_range(position, low - 1), gap_text, gap=True))
        used, text = describe(bit["name"], bit["kind"])
        rows.append(row(f"<code>{html.escape(bit['name'])}</code><br><small>varbit {bit['id']}</small>",
                        bit_range(low, high), text, used=used))
        position = max(position, high + 1)
    if position < 32:
        rows.append(row("<em>not in a varbit</em>", bit_range(position, 31), gap_text, gap=True))
    title = f"<code>{html.escape(name)}</code> <span class=\"domain\">VarPlayer {base}</span>"
    return (f'<h2 id="p{base}">{title}</h2>\n<table><tr><th>Field</th><th>Length</th><th>Description</th></tr>\n'
            + "\n".join(rows) + "\n</table>")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--db", type=Path, default=DEFAULT_DB)
    arguments = parser.parse_args()
    varps, varbits, clients = read_variables(arguments.db)
    by_base = {}
    for bit in varbits:
        by_base.setdefault(bit["base"], []).append(bit)
    # A scan that lists the other varbits of these varps marks them "shares" (or "nearby", when close in id); an older
    # scan listed FISHCOMP names only. Only the varps of FISHCOMP variables had all their varbits listed, so only they
    # get a table; the other nearby variables go in one table, and those named WORLD (listed to find the current
    # world) are left out.
    complete = any(bit["kind"] != "fishcomp" for bit in varbits)
    checked = {bit["base"] for bit in varbits if bit["kind"] == "fishcomp"}
    checked |= {base for base, varp in varps.items() if varp["kind"] == "fishcomp"}
    sections, contents = [], []
    for base in sorted(checked & set(by_base)):
        name = varps[base]["name"] if base in varps else f"varp {base}"
        sections.append(varp_table(base, name, by_base[base], complete))
        contents.append(f'<li><a href="#p{base}">{html.escape(name)}</a> ({base})</li>')
    nearby_rows = []
    for base, varp in sorted(varps.items()):
        if varp["kind"] == "nearby":
            nearby_rows.append(row(f"<code>{html.escape(varp['name'])}</code><br><small>VarPlayer {base}</small>",
                                   "whole variable", describe(varp["name"], "nearby")[1]))
    for bit in sorted(varbits, key=lambda entry: entry["id"]):
        if bit["kind"] == "nearby" and bit["base"] not in checked:
            low = (bit["mask"] & -bit["mask"]).bit_length() - 1
            nearby_rows.append(row(f"<code>{html.escape(bit['name'])}</code><br><small>varbit {bit['id']} of "
                                   f"VarPlayer {bit['base']}</small>", bit_range(low, bit["mask"].bit_length() - 1),
                                   describe(bit["name"], "nearby")[1]))
    for client in sorted(clients, key=lambda entry: entry["id"]):
        if client["kind"] == "nearby":
            nearby_rows.append(row(f"<code>{html.escape(client['name'])}</code><br><small>VarClient {client['id']}"
                                   "</small>", "whole variable", describe(client["name"], "nearby")[1]))
    if nearby_rows:
        sections.append('<h2 id="nearby">Nearby variables <span class="domain">ids within 10 of a FISHCOMP one, '
                        'unrelated by name</span></h2>\n'
                        '<table><tr><th>Field</th><th>Length</th><th>Description</th></tr>\n'
                        + "\n".join(nearby_rows) + "\n</table>")
        contents.append('<li><a href="#nearby">Nearby variables</a></li>')
    client_rows = []
    for client in sorted(clients, key=lambda entry: entry["id"]):
        if client["kind"] != "fishcomp":
            continue
        used, text = describe(client["name"], client["kind"])
        client_rows.append(row(f"<code>{html.escape(client['name'])}</code><br><small>VarClient {client['id']}</small>",
                               "whole variable", text, used=used))
    sections.append('<h2 id="varclients">VarClients <span class="domain">each a variable of its own</span></h2>\n'
                    '<table><tr><th>Field</th><th>Length</th><th>Description</th></tr>\n'
                    + "\n".join(client_rows) + "\n</table>")
    contents.append('<li><a href="#varclients">VarClients</a></li>')
    scan_note = ("The scan walked every varbit id up to 70,000 and listed every varbit on the varps holding a FISHCOMP "
                 "value, so greyed bits are used by none of them. Variables whose ids are within 10 of a FISHCOMP one "
                 "were listed too, as they might be related: the ones on these varps are in their tables, the rest, "
                 "all named for other parts of the game, are in the last table." if complete else
                 "This scan kept only varbits named FISHCOMP, so greyed bits are only known to be outside those: "
                 "other varbits on the same varp may use them.")
    page = f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Fish Flingers variables</title><style>{STYLE}</style></head>
<body>
<h1>The FISHCOMP variables</h1>
<p>Every Fish Flingers variable the client knows, from its variable scan (names, varps, bit masks), described from the
dev data of 2026-12-15: 19 plugin loads, 270 catches and one big fish hooked. What it says of big fish and assists also
comes from later games, with two big fish caught and two assists. Each varp's table lists its varbits from
the lowest bit up. {scan_note} The game sends a varp's changes, never a varbit's, so a varbit
is read when its varp changes. <span class="tag">used</span> marks what the plugin reads. Depletion, the
assists, the Ratings window's contents and the fisherman's clue aren't in any variable: the plugin reads them from the
interfaces.</p>
<ul class="toc">{''.join(contents)}</ul>
{chr(10).join(sections)}
<p><small>Generated by dev/tools/fishcomp_variables_page.py.</small></p>
</body></html>
"""
    OUTPUT.write_text(page, encoding="utf-8")
    missing = [bit["name"] for bit in varbits if describe(bit["name"], bit["kind"])[1] == "No description yet."]
    missing += [client["name"] for client in clients
                if describe(client["name"], client["kind"])[1] == "No description yet."]
    print(f"wrote {OUTPUT}: {len(by_base)} varps, {len(varbits)} varbits, {len(clients)} VarClients;"
          f" missing descriptions: {missing or 'none'}")


if __name__ == "__main__":
    main()
