"""Builds GraveBound Pixel, the game's pixel font, from the glyph drawings below.

    python tools/pixel_font.py [--preview preview.png]

Writes assets/fonts/gravebound-pixel.ttf. Each glyph is drawn as rows of '#'
(ink) and '.' (blank), top row first, with the row number of its bottom row:
0 sits on the baseline, -1 and -2 are descenders. Capitals are 5 pixels tall,
lowercase 4 (ascenders 5), and accented letters are built from a base letter
plus a mark, so adding a language is mostly adding marks or a few letters.

The metrics match the font it replaces (4096 units, 585 per pixel, the same
ascent and descent), so text keeps its size and line height in every panel.
"""

import argparse
import os
import sys
import unicodedata

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

UNITS_PER_EM = 4096
PIXEL = 585
# Extra advance after every glyph, as the old font had: keeps text widths the same.
TRACKING = 170
ASCENT = 4681
DESCENT = -1170
SPACE_ADVANCE = 3095
FAMILY = "GraveBound Pixel"
OUTPUT = os.path.join(os.path.dirname(__file__), "..", "assets", "fonts", "gravebound-pixel.ttf")


def g(bottom, *rows):
    return (bottom, list(rows))


# ---------------------------------------------------------------- drawn glyphs
GLYPHS = {
    # Capitals: 5 tall.
    "A": g(0, ".###.", "#...#", "#####", "#...#", "#...#"),
    "B": g(0, "####.", "#...#", "####.", "#...#", "####."),
    "C": g(0, ".####", "#....", "#....", "#....", ".####"),
    "D": g(0, "####.", "#...#", "#...#", "#...#", "####."),
    "E": g(0, "#####", "#....", "####.", "#....", "#####"),
    "F": g(0, "#####", "#....", "####.", "#....", "#...."),
    "G": g(0, ".####", "#....", "#..##", "#...#", ".####"),
    "H": g(0, "#...#", "#...#", "#####", "#...#", "#...#"),
    "I": g(0, "###", ".#.", ".#.", ".#.", "###"),
    "J": g(0, "...#", "...#", "...#", "#..#", ".##."),
    "K": g(0, "#...#", "#..#.", "###..", "#..#.", "#...#"),
    "L": g(0, "#...", "#...", "#...", "#...", "####"),
    "M": g(0, "#...#", "##.##", "#.#.#", "#...#", "#...#"),
    "N": g(0, "#...#", "##..#", "#.#.#", "#..##", "#...#"),
    "O": g(0, ".###.", "#...#", "#...#", "#...#", ".###."),
    "P": g(0, "####.", "#...#", "####.", "#....", "#...."),
    "Q": g(-1, ".###.", "#...#", "#...#", "#..#.", ".##.#", "....#"),
    "R": g(0, "####.", "#...#", "####.", "#..#.", "#...#"),
    "S": g(0, ".####", "#....", ".###.", "....#", "####."),
    "T": g(0, "#####", "..#..", "..#..", "..#..", "..#.."),
    "U": g(0, "#...#", "#...#", "#...#", "#...#", ".###."),
    "V": g(0, "#...#", "#...#", "#...#", ".#.#.", "..#.."),
    "W": g(0, "#...#", "#...#", "#.#.#", "##.##", "#...#"),
    "X": g(0, "#...#", ".#.#.", "..#..", ".#.#.", "#...#"),
    "Y": g(0, "#...#", ".#.#.", "..#..", "..#..", "..#.."),
    "Z": g(0, "#####", "...#.", "..#..", ".#...", "#####"),
    # Lowercase: x-height 4, ascenders 5, descenders 2.
    "a": g(0, ".###", "#..#", "#..#", ".###"),
    "b": g(0, "#...", "###.", "#..#", "#..#", "###."),
    "c": g(0, ".###", "#...", "#...", ".###"),
    "d": g(0, "...#", ".###", "#..#", "#..#", ".###"),
    "e": g(0, ".##.", "####", "#...", ".###"),
    "f": g(0, ".##", "#..", "###", "#..", "#.."),
    "g": g(-2, ".###", "#..#", "#..#", ".###", "...#", "###."),
    "h": g(0, "#...", "###.", "#..#", "#..#", "#..#"),
    "i": g(0, "#", ".", "#", "#", "#", "#"),
    "j": g(-2, ".#", "..", ".#", ".#", ".#", ".#", ".#", "#."),
    "k": g(0, "#...", "#..#", "#.#.", "###.", "#..#"),
    "l": g(0, "#", "#", "#", "#", "#"),
    "m": g(0, "####.", "#.#.#", "#.#.#", "#.#.#"),
    "n": g(0, "###.", "#..#", "#..#", "#..#"),
    "o": g(0, ".##.", "#..#", "#..#", ".##."),
    "p": g(-2, "###.", "#..#", "#..#", "###.", "#...", "#..."),
    "q": g(-2, ".###", "#..#", "#..#", ".###", "...#", "...#"),
    "r": g(0, "#.##", "##..", "#...", "#..."),
    "s": g(0, ".###", "##..", "..##", "###."),
    "t": g(0, ".#.", "###", ".#.", ".#.", "..#"),
    "u": g(0, "#..#", "#..#", "#..#", ".###"),
    "v": g(0, "#.#", "#.#", "#.#", ".#."),
    "w": g(0, "#...#", "#.#.#", "#.#.#", ".#.#."),
    "x": g(0, "#..#", ".##.", ".##.", "#..#"),
    "y": g(-2, "#..#", "#..#", "#..#", ".###", "...#", ".##."),
    "z": g(0, "####", "..#.", ".#..", "####"),
    # Digits.
    "0": g(0, ".##.", "#..#", "#..#", "#..#", ".##."),
    "1": g(0, ".#.", "##.", ".#.", ".#.", "###"),
    "2": g(0, ".##.", "#..#", "..#.", ".#..", "####"),
    "3": g(0, "###.", "...#", ".##.", "...#", "###."),
    "4": g(0, "#..#", "#..#", "####", "...#", "...#"),
    "5": g(0, "####", "#...", "###.", "...#", "###."),
    "6": g(0, ".##.", "#...", "###.", "#..#", ".##."),
    "7": g(0, "####", "...#", "..#.", ".#..", ".#.."),
    "8": g(0, ".##.", "#..#", ".##.", "#..#", ".##."),
    "9": g(0, ".##.", "#..#", ".###", "...#", ".##."),
    # ASCII punctuation.
    "!": g(0, "#", "#", "#", ".", "#"),
    '"': g(3, "#.#", "#.#"),
    "#": g(0, ".#.#.", "#####", ".#.#.", "#####", ".#.#."),
    "$": g(-1, "..#..", ".####", "#.#..", ".###.", "..#.#", "####.", "..#.."),
    "%": g(0, "#...#", "...#.", "..#..", ".#...", "#...#"),
    "&": g(0, ".##..", "#..#.", ".##.#", "#..#.", ".##.#"),
    "'": g(3, "#", "#"),
    "(": g(0, ".#", "#.", "#.", "#.", ".#"),
    ")": g(0, "#.", ".#", ".#", ".#", "#."),
    "*": g(2, "#.#", ".#.", "#.#"),
    "+": g(1, ".#.", "###", ".#."),
    ",": g(-1, "#", "#"),
    "-": g(2, "###"),
    ".": g(0, "#"),
    "/": g(0, "..#", "..#", ".#.", "#..", "#.."),
    ":": g(0, "#", ".", ".", "#"),
    ";": g(-1, "#", ".", ".", "#", "#"),
    "<": g(0, "..#", ".#.", "#..", ".#.", "..#"),
    "=": g(1, "###", "...", "###"),
    ">": g(0, "#..", ".#.", "..#", ".#.", "#.."),
    "?": g(0, ".##.", "#..#", "..#.", "....", "..#."),
    "@": g(0, ".###.", "#...#", "#.###", "#.##.", ".####"),
    "[": g(0, "##", "#.", "#.", "#.", "##"),
    "\\": g(0, "#..", "#..", ".#.", "..#", "..#"),
    "]": g(0, "##", ".#", ".#", ".#", "##"),
    "^": g(3, ".#.", "#.#"),
    "_": g(-1, "####"),
    "`": g(3, "#.", ".#"),
    "{": g(0, ".##", ".#.", "#..", ".#.", ".##"),
    "|": g(-1, "#", "#", "#", "#", "#", "#"),
    "}": g(0, "##.", ".#.", "..#", ".#.", "##."),
    "~": g(2, ".#.#", "#.#."),
    # Latin-1 symbols.
    "¡": g(-1, "#", ".", "#", "#", "#"),
    "¢": g(0, "..#.", ".###", "#.#.", ".###", "..#."),
    "£": g(0, ".##.", "#...", "###.", "#...", "####"),
    "¤": g(0, "#...#", ".###.", ".#.#.", ".###.", "#...#"),
    "¥": g(0, "#...#", ".#.#.", "#####", "..#..", "..#.."),
    "¦": g(0, "#", "#", ".", "#", "#"),
    "§": g(-1, ".###", "#...", ".##.", "#..#", ".##.", "...#", "###."),
    "¨": g(4, "#.#"),
    "©": g(-1, ".####.", "#....#", "#.##.#", "#.#..#", "#.##.#", "#....#", ".####."),
    "ª": g(1, ".##", "#.#", ".##", "###"),
    "«": g(1, ".#.#", "#.#.", ".#.#"),
    "¬": g(1, "###", "..#"),
    "®": g(-1, ".####.", "#....#", "#.##.#", "#.##.#", "#.#.##", "#....#", ".####."),
    "¯": g(4, "###"),
    "°": g(2, ".#.", "#.#", ".#."),
    "±": g(0, ".#.", "###", ".#.", "...", "###"),
    "²": g(2, "##.", "..#", ".#.", "###"),
    "³": g(2, "###", ".##", "..#", "###"),
    "´": g(3, ".#", "#."),
    "µ": g(-1, "#..#", "#..#", "#..#", "###.", "#..."),
    "¶": g(0, ".####", "###.#", ".##.#", "..#.#", "..#.#"),
    "·": g(2, "#"),
    "¸": g(-2, ".#", "#."),
    "¹": g(2, ".#", "##", ".#", ".#"),
    "º": g(1, ".#.", "#.#", ".#.", "###"),
    "»": g(1, "#.#.", ".#.#", "#.#."),
    "¼": g(0, "#...#..", "#..#...", "#.#.#.#", "..#.###", ".#....#"),
    "½": g(0, "#...#..", "#..#...", "#.#.##.", "..#...#", ".#...##"),
    "¾": g(0, "##..#..", ".#.#...", "##.#..#", "..#.###", ".#....#"),
    "¿": g(-1, "..#.", "....", "..#.", ".#..", "#..#", ".##."),
    "Æ": g(0, ".####", "#.#..", "#####", "#.#..", "#.###"),
    "Ð": g(0, "####.", "#...#", "###.#", "#...#", "####."),
    "×": g(1, "#.#", ".#.", "#.#"),
    "Ø": g(0, ".###.", "#..##", "#.#.#", "##..#", ".###."),
    "Þ": g(0, "#....", "####.", "#...#", "####.", "#...."),
    "ß": g(0, ".##.", "#..#", "#.##", "#..#", "#.#."),
    "æ": g(0, ".##.#.", "..####", "#.#...", ".#.###"),
    "ð": g(0, ".#.#", "..#.", ".###", "#..#", ".##."),
    "÷": g(0, ".#.", "...", "###", "...", ".#."),
    "ø": g(0, ".##.", "#.##", "##.#", ".##."),
    "þ": g(-2, "#...", "###.", "#..#", "#..#", "###.", "#...", "#..."),
    # Latin Extended-A letters that are not a base plus a mark.
    "Đ": g(0, "####.", "#...#", "###.#", "#...#", "####."),
    "đ": g(0, "..##", ".###", "#..#", "#..#", ".###"),
    "Ħ": g(0, "#...#", "#####", "#...#", "#####", "#...#"),
    "ħ": g(0, "#...", "###.", "###.", "#..#", "#..#"),
    "ı": g(0, "#", "#", "#", "#"),
    "Ĳ": g(0, "#...#", "#...#", "#...#", "#.#.#", "#..#."),
    "ĳ": g(-2, "#.#", "...", "#.#", "#.#", "#.#", "#.#", "..#", "##."),
    "ĸ": g(0, "#..#", "###.", "#.#.", "#..#"),
    "Ŀ": g(0, "#...", "#...", "#.#.", "#...", "####"),
    "ŀ": g(0, "#..", "#..", "#.#", "#..", "#.."),
    "Ł": g(0, ".#..", ".#..", ".##.", "##..", ".###"),
    "ł": g(0, ".#.", ".##", "##.", ".#.", ".#."),
    "ŉ": g(0, "#....", "#.##.", ".#..#", ".#..#", ".#..#"),
    "Ŋ": g(-2, "#...#", "##..#", "#.#.#", "#..##", "#...#", "....#", "..##."),
    "ŋ": g(-2, "###.", "#..#", "#..#", "#..#", "...#", ".##."),
    "Œ": g(0, ".####", "#.#..", "#.###", "#.#..", ".####"),
    "œ": g(0, ".#.#.", "#.###", "#.#..", ".#.##"),
    "Ŧ": g(0, "#####", "..#..", ".###.", "..#..", "..#.."),
    "ŧ": g(0, ".#.", "###", ".#.", "###", "..#"),
    "ſ": g(0, ".##", "#..", "#..", "#..", "#.."),
    # Cyrillic letters with no Latin twin.
    "Б": g(0, "#####", "#....", "####.", "#...#", "####."),
    "Г": g(0, "####", "#...", "#...", "#...", "#..."),
    "Д": g(-1, ".###.", ".#.#.", ".#.#.", ".#.#.", "#####", "#...#"),
    "Ж": g(0, "#.#.#", "#.#.#", ".###.", "#.#.#", "#.#.#"),
    "З": g(0, "####.", "....#", ".###.", "....#", "####."),
    "И": g(0, "#...#", "#..##", "#.#.#", "##..#", "#...#"),
    "Л": g(0, ".####", ".#..#", ".#..#", ".#..#", "##..#"),
    "П": g(0, "#####", "#...#", "#...#", "#...#", "#...#"),
    "У": g(0, "#...#", "#...#", ".####", "....#", "####."),
    "Ф": g(0, ".###.", "#.#.#", "#.#.#", ".###.", "..#.."),
    "Ц": g(-1, "#..#.", "#..#.", "#..#.", "#..#.", "#####", "....#"),
    "Ч": g(0, "#...#", "#...#", ".####", "....#", "....#"),
    "Ш": g(0, "#.#.#", "#.#.#", "#.#.#", "#.#.#", "#####"),
    "Щ": g(-1, "#.#.#.", "#.#.#.", "#.#.#.", "#.#.#.", "######", ".....#"),
    "Ъ": g(0, "##...", ".#...", ".###.", ".#..#", ".###."),
    "Ы": g(0, "#...#", "#...#", "###.#", "#.#.#", "###.#"),
    "Ь": g(0, "#...", "#...", "###.", "#..#", "###."),
    "Э": g(0, "####.", "....#", "..###", "....#", "####."),
    "Ю": g(0, "#..#.", "#.#.#", "###.#", "#.#.#", "#..#."),
    "Я": g(0, ".####", "#...#", ".####", ".#..#", "#...#"),
    "Ђ": g(0, "####.", ".#...", ".###.", ".#..#", ".#.#."),
    "Є": g(0, ".####", "#....", "####.", "#....", ".####"),
    "Љ": g(0, ".###..", ".#.#..", ".#.###", ".#.#.#", "##.###"),
    "Њ": g(0, "#..#..", "#..#..", "#####.", "#..#.#", "#..##."),
    "Ћ": g(0, "####.", ".#...", ".###.", ".#..#", ".#..#"),
    "Џ": g(-1, "#...#", "#...#", "#...#", "#...#", "#####", "..#.."),
    "Ґ": g(0, "...#", "####", "#...", "#...", "#...", "#..."),
    "б": g(0, ".###", "#...", "###.", "#..#", ".##."),
    "в": g(0, "###.", "###.", "#..#", "###."),
    "г": g(0, "###", "#..", "#..", "#.."),
    "д": g(-1, ".###.", ".#.#.", ".#.#.", "#####", "#...#"),
    "ж": g(0, "#.#.#", ".###.", ".###.", "#.#.#"),
    "з": g(0, "###.", ".##.", "...#", "###."),
    "и": g(0, "#..#", "#.##", "##.#", "#..#"),
    "к": g(0, "#..#", "#.#.", "###.", "#..#"),
    "л": g(0, ".###", ".#.#", ".#.#", "##.#"),
    "м": g(0, "#...#", "##.##", "#.#.#", "#...#"),
    "н": g(0, "#..#", "####", "#..#", "#..#"),
    "п": g(0, "####", "#..#", "#..#", "#..#"),
    "т": g(0, "###", ".#.", ".#.", ".#."),
    "ф": g(-1, "..#..", ".###.", "#.#.#", "#.#.#", ".###.", "..#.."),
    "ц": g(-1, "#..#.", "#..#.", "#..#.", "#####", "....#"),
    "ч": g(0, "#..#", "#..#", ".###", "...#"),
    "ш": g(0, "#.#.#", "#.#.#", "#.#.#", "#####"),
    "щ": g(-1, "#.#.#.", "#.#.#.", "#.#.#.", "######", ".....#"),
    "ъ": g(0, "##..", ".##.", ".#.#", ".##."),
    "ы": g(0, "#...#", "###.#", "#.#.#", "###.#"),
    "ь": g(0, "#...", "###.", "#..#", "###."),
    "э": g(0, "###.", ".###", "...#", "###."),
    "ю": g(0, "#.##.", "###.#", "#.#.#", "#.##."),
    "я": g(0, ".###", "#..#", ".###", "#..#"),
    "ђ": g(-1, "#...", "###.", "#...", "###.", "#..#", "..#."),
    "є": g(0, ".###", "###.", "#...", ".###"),
    "љ": g(0, ".##...", ".#.##.", ".#.#.#", "##.##."),
    "њ": g(0, "#..#..", "#####.", "#..#.#", "#..##."),
    "ћ": g(0, "#...", "###.", "#...", "###.", "#..#"),
    "џ": g(-1, "#..#", "#..#", "#..#", "####", ".#.."),
    "ґ": g(0, "..#", "###", "#..", "#..", "#.."),
    # General punctuation and the symbols game text reaches for.
    "‒": g(2, "####"),
    "–": g(2, "####"),
    "—": g(2, "######"),
    "―": g(2, "######"),
    "‘": g(2, ".#", "#.", "#."),
    "’": g(2, ".#", ".#", "#."),
    "‚": g(-2, ".#", ".#", "#."),
    "“": g(2, ".#.#", "#.#.", "#.#."),
    "”": g(2, ".#.#", ".#.#", "#.#."),
    "„": g(-2, ".#.#", ".#.#", "#.#."),
    "†": g(0, ".#.", "###", ".#.", ".#.", ".#."),
    "‡": g(0, ".#.", "###", ".#.", "###", ".#."),
    "•": g(1, "##", "##"),
    "‣": g(1, "#.", "##", "#."),
    "…": g(0, "#.#.#"),
    "‰": g(0, "#...#...", "...#....", "..#.....", ".#......", "#...#.#."),
    "′": g(3, ".#", "#."),
    "″": g(3, ".#.#", "#.#."),
    "‹": g(1, ".#", "#.", ".#"),
    "›": g(1, "#.", ".#", "#."),
    "‼": g(0, "#.#", "#.#", "#.#", "...", "#.#"),
    "€": g(0, ".###", "###.", "#...", "###.", ".###"),
    "₽": g(0, "###.", "#..#", "###.", "###.", "#..."),
    "™": g(2, "###.#...#", ".#..##.##", ".#..#.#.#"),
    "←": g(1, ".#...", "#####", ".#..."),
    "↑": g(0, ".#.", "###", ".#.", ".#.", ".#."),
    "→": g(1, "...#.", "#####", "...#."),
    "↓": g(0, ".#.", ".#.", ".#.", "###", ".#."),
    "↔": g(1, ".#...#.", "#######", ".#...#."),
    "−": g(2, "###"),
    "∞": g(1, ".#.#.", "#.#.#", ".#.#."),
    "≈": g(0, ".#.#", "#.#.", ".#.#", "#.#."),
    "≠": g(0, "..#", "###", ".#.", "###", "#.."),
    "≤": g(-1, "..#", ".#.", "#..", ".#.", "..#", "...", "###"),
    "≥": g(-1, "#..", ".#.", "..#", ".#.", "#..", "...", "###"),
    "■": g(1, "###", "###", "###"),
    "□": g(1, "###", "#.#", "###"),
    "▲": g(1, "..#..", ".###.", "#####"),
    "►": g(0, "#..", "##.", "###", "##.", "#.."),
    "▼": g(1, "#####", ".###.", "..#.."),
    "◄": g(0, "..#", ".##", "###", ".##", "..#"),
    "◆": g(1, ".#.", "###", ".#."),
    "○": g(0, ".##.", "#..#", "#..#", ".##."),
    "●": g(0, ".##.", "####", "####", ".##."),
    "★": g(0, "..#..", "..#..", "#####", ".###.", ".#.#."),
    "☆": g(0, "..#..", ".#.#.", "##.##", ".#.#.", ".#.#."),
    "♠": g(0, "..#..", ".###.", "#####", "#####", "..#.."),
    "♣": g(0, "..#..", ".###.", "#####", "#.#.#", "..#.."),
    "♥": g(0, ".#.#.", "#####", "#####", ".###.", "..#.."),
    "♦": g(0, "..#..", ".###.", "#####", ".###.", "..#.."),
    "✓": g(0, "....#", "...#.", "#.#..", ".#..."),
    "✗": g(0, "#...#", ".#.#.", "..#..", ".#.#.", "#...#"),
}

# Letters drawn the same as another; Cyrillic shares many with Latin.
ALIASES = {
    "­": "-", "‐": "-", "‑": "-", "⁄": "/",
    "А": "A", "В": "B", "Е": "E", "К": "K", "М": "M", "Н": "H",
    "О": "O", "Р": "P", "С": "C", "Т": "T", "Х": "X",
    "Ѕ": "S", "І": "I", "Ј": "J",
    "а": "a", "е": "e", "о": "o", "р": "p", "с": "c", "у": "y",
    "х": "x", "ѕ": "s", "і": "i", "ј": "j",
}

# Widths in pixels of the spaces, ink-free.
SPACES = {" ": None, " ": None, " ": 4, " ": 6, " ": 5, " ": 2, " ": 2}

# Marks: drawings for odd-width bases, and for even-width ones where centring differs.
MARKS = {
    "grave": (["#.", ".#"], None),
    "acute": ([".#", "#."], None),
    "circumflex": ([".#.", "#.#"], [".##.", "#..#"]),
    "tilde": ([".#.#", "#.#."], None),
    "macron": (["###"], ["####"]),
    "breve": (["#.#", "###"], ["#..#", ".##."]),
    "dot": (["#"], None),
    "diaeresis": (["#.#"], ["#..#"]),
    "ring": ([".#.", "#.#", ".#."], [".##.", "#..#", ".##."]),
    "double_acute": (["#.#", "#.#"], None),
    "caron": (["#.#", ".#."], None),
    "comma_above": (["#", "#"], None),
}
COMBINING = {
    0x300: "grave", 0x301: "acute", 0x302: "circumflex", 0x303: "tilde", 0x304: "macron",
    0x306: "breve", 0x307: "dot", 0x308: "diaeresis", 0x30A: "ring", 0x30B: "double_acute",
    0x30C: "caron", 0x327: "cedilla", 0x328: "ogonek",
}
# Bases that lose their dot under a mark above.
DOTLESS = {"i": "ı", "і": "ı", "j": "dotless_j", "ј": "dotless_j"}
# Tall letters whose caron is written as an apostrophe beside them (d', l', t').
APOSTROPHE_CARON = set("dlLt")

TARGETS = (
    list(range(0x20, 0x7F)) + list(range(0xA0, 0x100)) + list(range(0x100, 0x180))
    + list(range(0x400, 0x460)) + [0x490, 0x491, 0x2116]
    + [ord(c) for c in GLYPHS if ord(c) >= 0x2000]
    + [0x2002, 0x2003, 0x2007, 0x2009, 0x2010, 0x2011, 0x202F, 0x2044]
)


class Bitmap:
    """A glyph as a set of inked pixels, x from the left edge, y up from the baseline."""

    def __init__(self, width, pixels):
        self.width = width
        self.pixels = set(pixels)

    @staticmethod
    def draw(bottom, rows):
        width = max(len(row) for row in rows)
        top = bottom + len(rows) - 1
        pixels = [(x, top - i) for i, row in enumerate(rows) for x, cell in enumerate(row) if cell == "#"]
        return Bitmap(width, pixels)

    def top(self):
        return max(y for _, y in self.pixels)

    def shifted(self, dx, width=None):
        return Bitmap(width if width is not None else self.width + dx, [(x + dx, y) for x, y in self.pixels])

    def add(self, other, dx, dy):
        self.pixels |= {(x + dx, y + dy) for x, y in other.pixels}
        self.width = max(self.width, other.width + dx)


def mark_bitmap(name, base_width):
    odd, even = MARKS[name]
    rows = even if even is not None and base_width % 2 == 0 else odd
    return Bitmap.draw(0, rows), len(rows)


def base_bitmap(char):
    if char in ALIASES:
        char = ALIASES[char]
    if char == "dotless_j":
        return Bitmap.draw(-2, [".#", ".#", ".#", ".#", "#."])
    if char not in GLYPHS:
        return None
    bottom, rows = GLYPHS[char]
    return Bitmap.draw(bottom, rows)


def with_mark_above(base, name):
    mark, height = mark_bitmap(name, base.width)
    if mark.width > base.width:
        pad = (mark.width - base.width) // 2
        base = base.shifted(pad, mark.width)
        offset = 0
    else:
        offset = (base.width - mark.width) // 2
    gap = 0 if height >= 3 else 1
    base.add(mark, offset, base.top() + 1 + gap)
    return base


def with_mark_below(base, name):
    if name == "cedilla":
        hook = Bitmap.draw(-2, [".#", "#."])
        centre = base.width // 2
        base.add(hook, max(centre - 1, 0), 0)
    else:
        hook = Bitmap.draw(-2, ["#.", ".#"])
        base.add(hook, max(base.width - 2, 0), 0)
    return base


def compose(char):
    decomposition = unicodedata.decomposition(char)
    if not decomposition or decomposition.startswith("<"):
        return None
    parts = [int(part, 16) for part in decomposition.split()]
    base_char, marks = chr(parts[0]), parts[1:]
    if len(marks) != 1 or marks[0] not in COMBINING:
        return None
    name = COMBINING[marks[0]]
    above = name not in ("cedilla", "ogonek")
    if name == "caron" and base_char in APOSTROPHE_CARON:
        base = build(base_char)
        tick = Bitmap.draw(3, ["#", "#"])
        base.add(tick, base.width + 1, 0)
        return base
    if name == "cedilla" and base_char == "g":
        name, above = "comma_above", True
    if above and base_char in DOTLESS:
        base_char = DOTLESS[base_char]
    base = build(base_char)
    if base is None:
        return None
    return with_mark_above(base, name) if above else with_mark_below(base, name)


def numero():
    sign = Bitmap.draw(0, ["#..#", "##.#", "#.##", "#..#", "#..#"])
    sign.add(Bitmap.draw(0, [".#.", "#.#", ".#.", "...", "###"]), 5, 0)
    return sign


def build(char):
    if char == "№":
        return numero()
    drawn = base_bitmap(char)
    if drawn is not None:
        return drawn
    return compose(char)


def contours(bitmap):
    """Outlines of the inked pixels, clockwise outside and counter-clockwise around holes."""
    edges = set()
    for x, y in bitmap.pixels:
        square = [(x, y), (x, y + 1), (x + 1, y + 1), (x + 1, y)]
        for i in range(4):
            edge = (square[i], square[(i + 1) % 4])
            reverse = (edge[1], edge[0])
            if reverse in edges:
                edges.remove(reverse)
            else:
                edges.add(edge)
    outgoing = {}
    for start, end in edges:
        outgoing.setdefault(start, []).append(end)
    loops = []
    while outgoing:
        start = next(iter(outgoing))
        loop, point = [start], start
        while True:
            ends = outgoing[point]
            following = ends.pop()
            if not ends:
                del outgoing[point]
            if following == start:
                break
            loop.append(following)
            point = following
        loops.append(simplified(loop))
    return loops


def simplified(loop):
    kept = []
    for i, point in enumerate(loop):
        before, after = loop[i - 1], loop[(i + 1) % len(loop)]
        straight = (before[0] == point[0] == after[0]) or (before[1] == point[1] == after[1])
        if not straight:
            kept.append(point)
    return kept


def glyph_name(code):
    return "uni%04X" % code


def make_font(path):
    order = [".notdef"]
    cmap, glyphs, metrics = {}, {}, {}

    notdef = Bitmap.draw(0, ["####", "#..#", "#..#", "#..#", "####"])
    glyphs[".notdef"], metrics[".notdef"] = outline(notdef), (advance(notdef.width), 0)

    missing = []
    for code in sorted(set(TARGETS)):
        char = chr(code)
        name = glyph_name(code)
        if char in SPACES:
            width = SPACES[char]
            pen = TTGlyphPen(None)
            glyphs[name] = pen.glyph()
            metrics[name] = (SPACE_ADVANCE if width is None else advance(width - 1), 0)
        else:
            bitmap = build(char)
            if bitmap is None or not bitmap.pixels:
                missing.append(char)
                continue
            glyphs[name], metrics[name] = outline(bitmap), (advance(bitmap.width), 0)
        order.append(name)
        cmap[code] = name

    builder = FontBuilder(UNITS_PER_EM, isTTF=True)
    builder.setupGlyphOrder(order)
    builder.setupCharacterMap(cmap)
    builder.setupGlyf(glyphs)
    builder.setupHorizontalMetrics(metrics)
    builder.setupHorizontalHeader(ascent=ASCENT, descent=DESCENT)
    builder.setupNameTable({
        "familyName": FAMILY,
        "styleName": "Regular",
        "uniqueFontIdentifier": FAMILY + " Regular",
        "fullName": FAMILY,
        "psName": "GraveBoundPixel-Regular",
        "version": "Version 1.0",
        "copyright": "Copyright 2026 GraveBound",
    })
    builder.setupOS2(sTypoAscender=5 * PIXEL, sTypoDescender=DESCENT, sTypoLineGap=0,
                     usWinAscent=ASCENT, usWinDescent=-DESCENT, fsSelection=0x40, achVendID="GRVB")
    builder.setupPost()
    builder.save(path)
    return cmap, missing


def outline(bitmap):
    pen = TTGlyphPen(None)
    for loop in contours(bitmap):
        pen.moveTo((loop[0][0] * PIXEL, loop[0][1] * PIXEL))
        for x, y in loop[1:]:
            pen.lineTo((x * PIXEL, y * PIXEL))
        pen.closePath()
    return pen.glyph()


def advance(width):
    return (width + 1) * PIXEL + TRACKING


def preview(font_path, out_path, cmap):
    from PIL import Image, ImageDraw, ImageFont

    scale = 4
    size = UNITS_PER_EM / PIXEL * scale
    font = ImageFont.truetype(font_path, size=round(size))
    label_font = ImageFont.load_default()
    samples = [
        ("English", "The quick brown fox jumps over the lazy dog. 0123456789"),
        ("Spanish", "¡Hola! ¿Qué tal? El niño comió piñata. Ñandú, acción"),
        ("Portuguese", "Ação, coração, pão, avô, você, à toa, órgão"),
        ("German", "Größe, Äpfel, Übermut, schön, Straße, Bär"),
        ("French", "Ça, élève, fenêtre, naïf, cœur, Noël, garçon"),
        ("Russian", "Съешь же ещё этих мягких французских булок, да выпей чаю."),
        ("Russian caps", "ЁЖИК ЩУКА ЮЛА ЯЩИК ЭХО ФЕНИКС ЦАРЬ ШЛЕМ ЗОЛОТО"),
        ("Polish/Czech", "Zażółć gęślą jaźń. Příliš žluťoučký kůň úpěl ďábelské ódy."),
        ("Punctuation", "“Quotes” ‘single’ – en — em … • bullet № 5 € 10 ₽ 50 ™ ©"),
        ("Symbols", "← ↑ → ↓ ★ ☆ ♥ ♦ ♠ ♣ ✓ ✗ ■ □ ● ○ ▲ ▼ ► ◄ ± × ÷ ≤ ≥ ≠ ≈ ∞ ° ½"),
    ]
    all_chars = "".join(chr(code) for code in sorted(cmap) if code > 0x7F and code not in (0xA0, 0xAD))
    chunks = [all_chars[i:i + 48] for i in range(0, len(all_chars), 48)]
    line_height = 12 * scale
    height = (len(samples) + len(chunks) + 2) * line_height + 20
    image = Image.new("RGB", (1500, height), (20, 22, 30))
    draw = ImageDraw.Draw(image)
    y = 10
    for label, text in samples:
        draw.text((10, y + 14), label, fill=(150, 140, 110), font=label_font)
        draw.text((130, y), text, fill=(240, 230, 200), font=font)
        y += line_height
    y += line_height
    draw.text((10, y + 14), "Every glyph", fill=(150, 140, 110), font=label_font)
    for chunk in chunks:
        draw.text((130, y), " ".join(chunk), fill=(240, 230, 200), font=font)
        y += line_height
    image.save(out_path)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--output", default=OUTPUT)
    parser.add_argument("--preview", help="also render a sample sheet to this PNG")
    args = parser.parse_args()
    cmap, missing = make_font(args.output)
    print("wrote %s: %d characters" % (os.path.normpath(args.output), len(cmap)))
    if missing:
        print("no glyph for: %s" % " ".join("U+%04X" % ord(c) for c in missing), file=sys.stderr)
    if args.preview:
        preview(args.output, args.preview, cmap)
        print("preview: %s" % args.preview)
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
