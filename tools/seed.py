"""Generate Data/Seed.lua from Blizzard's data tables for one game build.

Inputs: a folder of CSV exports from wago.tools for the build, not committed:
  for t in ItemSparse Item Lock ItemEffect ItemXItemEffect SpellEffect ItemDisenchantLoot; do
    curl -fsS "https://wago.tools/db2/$t/csv?build=<build>" -o "<folder>/$t.csv"; done

Usage: python3 -I tools/seed.py <folder> <build> [--allow-changes]
Refuses to drop or change an entry already in Data/Seed.lua unless --allow-changes is given, so an
export cut short cannot ship.
"""
import csv
import os
import re
import sys

LOCKPICKING_LOCK_TYPE = "1"  # LockType: Lockpicking
LOCK_TYPE_SKILL = "2"  # Lock.Type_n: the index names a lock type, Skill_n its skill
OPEN_LOCK_EFFECT = "33"  # SpellEffect.Effect: OPEN_LOCK
ON_USE_TRIGGER = "0"  # ItemEffect.TriggerType: on use (6 teaches the spell)
COMPREHENSION_SKILL = "3012"
DISENCHANT_CLASSES = ("2", "4")  # weapon, armor
DISENCHANT_QUALITIES = range(2, 5)  # uncommon to epic
# The value each key requirement Actions.lua does not check must have: no requirement.
KEY_UNCHECKED = {"RequiredAbility": "0", "RequiredPVPRank": "0", "RequiredPVPMedal": "0", "RequiredHoliday": "0",
                 "MinFactionID": "0", "AllowableRace_0": "-1", "AllowableRace_1": "-1", "ZoneBound_0": "0",
                 "ZoneBound_1": "0"}
NO_DISENCHANT_FLAG = 0x8000  # ItemSparse.Flags_0

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Data", "Seed.lua")


def rows(folder, table):
    with open(os.path.join(folder, table + ".csv"), newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def build(folder):
    sparse = {r["ID"]: r for r in rows(folder, "ItemSparse")}
    item_class = {r["ID"]: r["ClassID"] for r in rows(folder, "Item")}
    locks = {r["ID"]: r for r in rows(folder, "Lock")}

    lockboxes = {}
    for item_id, r in sparse.items():
        lock = locks.get(r["LockID"])
        for n in range(8):
            if lock and lock["Type_%d" % n] == LOCK_TYPE_SKILL and lock["_Index_%d" % n] == LOCKPICKING_LOCK_TYPE:
                lockboxes[int(item_id)] = int(lock["Skill_%d" % n])

    open_lock = {}
    for r in rows(folder, "SpellEffect"):
        if r["Effect"] == OPEN_LOCK_EFFECT and r["EffectMiscValue_0"] == LOCKPICKING_LOCK_TYPE:
            open_lock[r["SpellID"]] = int(float(r["EffectBasePointsF"]))
    effect_spell = {r["ID"]: r["SpellID"] for r in rows(folder, "ItemEffect") if r["TriggerType"] == ON_USE_TRIGGER}
    keys = {}
    for r in rows(folder, "ItemXItemEffect"):
        spell = effect_spell.get(r["ItemEffectID"])
        if spell in open_lock and r["ItemID"] in sparse:
            keys[int(r["ItemID"])] = key_entry(sparse[r["ItemID"]], open_lock[spell])

    scrolls = {int(i): int(r["RequiredSkillRank"]) for i, r in sparse.items()
               if r["RequiredSkill"] == COMPREHENSION_SKILL}

    no_disenchant = {int(i): True for i, r in sparse.items()
                     if item_class.get(i) in DISENCHANT_CLASSES
                     and int(r["OverallQualityID"] or 0) in DISENCHANT_QUALITIES
                     and int(r["Flags_0"] or 0) & NO_DISENCHANT_FLAG}
    return {"LOCKBOXES": lockboxes, "KEYS": keys, "SCROLLS": scrolls, "NO_DISENCHANT": no_disenchant,
            "DISENCHANT_LEVELS": disenchant_levels(folder)}


def key_entry(item, lock):
    """A key's lock and what its user needs. Refuses a requirement Actions.lua does not check."""
    for field, free in KEY_UNCHECKED.items():
        if item[field] != free:
            sys.exit("Key %s has %s %s: Actions.lua does not check it" % (item["ID"], field, item[field]))
    entry = [("lock", lock)]
    if item["RequiredSkill"] != "0":
        entry += [("skill", item["RequiredSkill"]), ("rank", item["RequiredSkillRank"])]
    if item["RequiredLevel"] != "0":
        entry.append(("level", item["RequiredLevel"]))
    if item["AllowableClass"] != "-1":
        entry.append(("classes", item["AllowableClass"]))
    return "{ %s }" % ", ".join("%s = %s" % pair for pair in entry)


def disenchant_levels(folder):
    """Class -> its Lua row, quality -> { lowest, highest } item level the game disenchants, from its loot table.

    Refuses a table the addon can't express: a skill requirement, a subclass row or a gap between ranges.
    """
    ranges = {}
    for r in rows(folder, "ItemDisenchantLoot"):
        if r["Class"] not in DISENCHANT_CLASSES or int(r["Quality"]) not in DISENCHANT_QUALITIES:
            continue
        if r["SkillRequired"] != "0" or r["Subclass"] != "-1":
            sys.exit("ItemDisenchantLoot %s needs a skill or a subclass: Actions.lua checks neither" % r["ID"])
        ranges.setdefault((int(r["Class"]), int(r["Quality"])), []).append((int(r["MinLevel"]), int(r["MaxLevel"])))
    levels = {}
    for (class_id, quality), spans in ranges.items():
        spans.sort()
        for (_, high), (low, _) in zip(spans, spans[1:]):
            if low > high + 1:
                sys.exit("ItemDisenchantLoot class %d quality %d has a gap after level %d" % (class_id, quality, high))
        levels.setdefault(class_id, {})[quality] = (spans[0][0], max(h for _, h in spans))
    return {class_id: "{ %s }" % ", ".join("[%d] = { %d, %d }" % (q, low, high) for q, (low, high) in sorted(qs.items()))
            for class_id, qs in levels.items()}


def existing():
    if not os.path.exists(OUT):
        return {}
    tables, current = {}, None
    with open(OUT, encoding="utf-8") as f:
        lines = f.readlines()
    for line in lines:
        m = re.match(r"ns\.(\w+) = \{", line)
        if m:
            current = tables.setdefault(m.group(1), {})
            continue
        m = re.match(r"\s*\[(\d+)\] = (\S+|\{ .* \}),$", line)
        if m and current is not None:
            current[int(m.group(1))] = m.group(2)
        m = re.match(r"\s*(\d+), (\d+),$", line)
        if m and current is not None:
            current.update(dict.fromkeys(range(int(m.group(1)), int(m.group(2)) + 1), "true"))
    return tables


def runs(ids):
    """Sorted IDs as [first, last] runs. Most IDs here are neighbours, so the table is a tenth the size."""
    out = []
    for item_id in sorted(ids):
        if out and out[-1][1] == item_id - 1:
            out[-1][1] = item_id
        else:
            out.append([item_id, item_id])
    return out


def render(value):
    return "true" if value is True else str(value)


def main(argv):
    if len(argv) < 3:
        sys.exit(__doc__)
    folder, build_id, allow = argv[1], argv[2], "--allow-changes" in argv
    tables = build(folder)
    old = existing()
    problems = []
    for name, entries in old.items():
        new = {k: render(v) for k, v in tables.get(name, {}).items()}
        for item_id, value in entries.items():
            if new.get(item_id) != value:
                problems.append("%s[%d]: %s -> %s" % (name, item_id, value, new.get(item_id)))
    if problems and not allow:
        sys.exit("Refusing to drop or change entries (pass --allow-changes):\n" + "\n".join(problems))
    lines = [
        "-- Generated by tools/seed.py from Blizzard's data tables, build %s. Do not edit by hand." % build_id,
        "local _, ns = ...",
        "",
    ]
    notes = {
        "LOCKBOXES": "Item ID -> Lockpicking skill the lock needs.",
        "KEYS": "Item ID -> highest Lockpicking lock the key opens, and the skill rank, level or classes (bits) its user needs.",
        "SCROLLS": "Item ID -> Comprehension rank the scroll needs.",
        "NO_DISENCHANT": "Uncommon to epic weapons and armor the game marks as not disenchantable: first and last item ID of each run, rising.",
        "DISENCHANT_LEVELS": "Item class -> quality -> lowest and highest item level the game disenchants (ItemDisenchantLoot).",
    }
    for name in ("LOCKBOXES", "KEYS", "SCROLLS", "NO_DISENCHANT", "DISENCHANT_LEVELS"):
        lines.append("-- " + notes[name])
        lines.append("ns.%s = {" % name)
        if name == "NO_DISENCHANT":
            lines += ["\t%d, %d," % tuple(run) for run in runs(tables[name])]
        else:
            lines += ["\t[%d] = %s," % (item_id, render(tables[name][item_id])) for item_id in sorted(tables[name])]
        lines.append("}")
        lines.append("")
    with open(OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print("wrote %s: %s" % (OUT, ", ".join("%s %d" % (n, len(t)) for n, t in tables.items())))


if __name__ == "__main__":
    main(sys.argv)
