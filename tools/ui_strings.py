"""Collects the interface's English text for translation.

Reads every script under scripts/ and writes the strings a player can see to
ui-text.json in the data repo. The data service translates that file like any
other game data, and the client loads the result into TranslationServer
(UiTranslations), so a new or changed string is translated without a client
release once ui-text.json is pushed with the rest of the data.

    python tools/ui_strings.py                  # writes ../gravebound-data/.../ui-text.json
    python tools/ui_strings.py --output FILE
    python tools/ui_strings.py --list           # print the strings instead

A string counts as interface text when it reads like words: two letters in a
row, and not an identifier (playerId, SOME_KEY, GraveBoundClient), a path or a
URL. Lines that only log or look things up (print, push_error, get_node, ...)
are skipped. A sentence with values in it must go through tr() before it is
formatted, or the formatted text will not match its translation.

What tr() or translate() is given directly, a panel's TITLE, a status
chip and the quest categories in quests.json always count, even as one lowercase or capital word.
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
CLIENT = HERE.parent
DEFAULT_OUTPUT = CLIENT.parent / "gravebound-data" / "src" / "main" / "resources" / "data" / "ui-text.json"
SCRIPTS = CLIENT / "scripts"
HASH_LENGTH = 10

LITERAL = re.compile(r'"((?:[^"\\]|\\.)*)"')
NOT_TEXT_LINE = re.compile(
    r"^\s*#|\bclass_name\b|\bextends\b|@export|"
    r"\b(print|printerr|print_debug|push_error|push_warning|assert|preload|load|get_node|has_node|"
    r"find_child|has_method|has_signal|connect|emit_signal|is_action_pressed|is_action_just_pressed|"
    r"has_feature|set_meta|get_meta|has_meta|get_setting|ProjectSettings\.\w+|Input\.\w+|"
    r"OS\.\w+|JavaScriptBridge\.\w+|StartupTrace|_startup\.mark|mark)\(")
IDENTIFIER = re.compile(
    r"^[a-z][A-Za-z0-9_]*$"          # camelCase / snake_case keys
    r"|^[A-Z0-9_]+$"                 # CONSTANT keys
    r"|^[A-Z][a-z0-9]+(?:[A-Z][a-z0-9]*)+$"  # TypeNames
    r"|^[a-z0-9_./:#@ -]*[/._:][a-z0-9_./:#@-]*$"  # paths, file names, keys with separators
    r"|^#?[0-9A-Fa-f]{6,8}$"         # colours
    r"|^[a-z0-9]+(?:-[a-z0-9]+)+$"   # kebab-case ids and flags
    r"|^[/-]"                        # URL paths and command-line flags
    r"|^(res|user|https?)://")
# A row of pixel art drawn as text ("K#W#ooooK").
PIXEL_ROW = re.compile(r"^(?=\S*(?:\w#|([A-Za-z])\1\1))[\w#.]+$")
PLACEHOLDER = re.compile(r"%[-0-9.]*[sdf]")
# A key built from values (Item_%d, canopy:%s:%d, guest_%s@...), a file name or an address.
MACHINE_KEY = re.compile(r"^\S*(?:[_@]|://|:.|\.[a-z]{2,4}$)\S*$")
# A chat command and its arguments (buyaura %d).
COMMAND = re.compile(r"^[a-z]+(?: %[-0-9.]*[sdf])+$")
# Developer diagnostics: reports for us, not text a player reads.
DIAGNOSTIC_SCRIPTS = {"hitch_recorder", "motion_trace", "pacing_probe"}
# Text whatever it looks like: a literal handed to tr() or translate(), a panel's title or a status chip.
TRANSLATED = re.compile(r'(?:\b(?:tr|translate)\(|\bconst TITLE := |^\t\[\d+, )"((?:[^"\\]|\\.)*)"')
ESCAPES = {"n": "\n", "t": "\t", '"': '"', "\\": "\\"}


def unescape(raw):
    return re.sub(r"\\(.)", lambda m: ESCAPES.get(m.group(1), "\\" + m.group(1)), raw)


def is_text(text):
    if not re.search(r"[A-Za-z]{2}", text) or IDENTIFIER.match(text) or COMMAND.match(text) or PIXEL_ROW.match(text):
        return False
    if MACHINE_KEY.match(PLACEHOLDER.sub("0", text)):
        return False
    # Only formatting around one value ("%s:", "[%s]") is not something to translate.
    return bool(re.search(r"[A-Za-z]{2}", re.sub(r"%[-0-9.]*[sdf]|\[/?[^\]]*\]", "", text)))


def collect(scripts=SCRIPTS):
    """English text -> the script names it appears in, sorted."""
    found = {}
    for path in sorted(scripts.rglob("*.gd")):
        if path.stem in DIAGNOSTIC_SCRIPTS:
            continue
        for line in path.read_text(encoding="utf-8").splitlines():
            if not line.lstrip().startswith("#"):
                for match in TRANSLATED.finditer(line):
                    found.setdefault(unescape(match.group(1)), set()).add(path.stem)
            if NOT_TEXT_LINE.search(line):
                continue
            for match in LITERAL.finditer(line):
                text = unescape(match.group(1))
                if is_text(text):
                    found.setdefault(text, set()).add(path.stem)
    return {text: sorted(found[text]) for text in sorted(found)}


def quest_categories(data):
    """The categories the quest log shows, which reach the client as bare words."""
    quests = json.loads((data / "quests.json").read_text(encoding="utf-8"))
    return {quest["category"] for quest in quests if quest.get("category")}


def source_hash(text):
    return hashlib.sha1(text.encode("utf-8")).hexdigest()[:HASH_LENGTH]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--list", action="store_true")
    args = parser.parse_args()
    texts = collect()
    for category in quest_categories(DEFAULT_OUTPUT.parent):
        texts.setdefault(category, ["quests.json"])
    texts = dict(sorted(texts.items()))
    if args.list:
        for text in texts:
            print(repr(text))
        print(f"{len(texts)} strings", file=sys.stderr)
        return
    entries = [{"id": source_hash(text), "text": text, "where": ", ".join(where[:3])}
               for text, where in texts.items()]
    args.output.write_text(json.dumps({"texts": entries}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"wrote {args.output}: {len(entries)} strings")


if __name__ == "__main__":
    main()
