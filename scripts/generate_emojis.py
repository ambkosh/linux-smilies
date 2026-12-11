#!/usr/bin/env python3
"""Generate data/emojis.json from local GTK4 CLDR GResource data (English + German)."""

from __future__ import annotations

import json
from pathlib import Path
import gi

gi.require_version("Gtk", "4.0")
from gi.repository import Gio, GLib, Gtk  # noqa: E402

CATEGORIES = [
    {"id": 0, "name": "Smileys", "icon": "mood"},
    {"id": 1, "name": "People", "icon": "emoji_people"},
    {"id": 3, "name": "Nature", "icon": "pets"},
    {"id": 4, "name": "Food", "icon": "lunch_dining"},
    {"id": 5, "name": "Travel", "icon": "flight"},
    {"id": 6, "name": "Activities", "icon": "sports_esports"},
    {"id": 7, "name": "Objects", "icon": "lightbulb"},
    {"id": 8, "name": "Symbols", "icon": "tag"},
    {"id": 9, "name": "Flags", "icon": "flag"},
]

VALID_GROUPS = {c["id"] for c in CATEGORIES}

# Popular Discord / GitHub / Slack shortcode aliases for muscle-memory search
EXTRA_ALIASES: dict[str, list[str]] = {
    "👍": ["+1", "thumbsup", "yes", "ok", "like", "approve", "daumen"],
    "👎": ["-1", "thumbsdown", "no", "dislike"],
    "😂": ["joy", "lol", "lmao", "tears"],
    "🤣": ["rofl", "lmao", "lol"],
    "😭": ["sob", "crying", "sad", "weinen"],
    "😊": ["blush", "warm", "happy"],
    "🙂": ["slight_smile", ":)"],
    "😉": ["wink", ";)"],
    "😍": ["heart_eyes", "love"],
    "🥰": ["smiling_face_with_3_hearts", "adore", "love"],
    "😘": ["kissing_heart", "kiss"],
    "😎": ["sunglasses", "cool"],
    "🤔": ["thinking", "hmm", "think"],
    "🫡": ["salute", "aye", "yes_sir"],
    "🫠": ["melting", "melt"],
    "🙃": ["upside_down"],
    "🙄": ["eyeroll", "rolling_eyes"],
    "😬": ["grimacing", "awkward", "yikes"],
    "😅": ["sweat_smile", "phew", "nervous"],
    "🥳": ["partying", "party", "celebrate", "birthday"],
    "🤯": ["exploding_head", "mindblown"],
    "💀": ["skull", "dead", "rip"],
    "🔥": ["fire", "lit", "hot", "flame", "feuer"],
    "✨": ["sparkles", "magic", "shiny", "clean"],
    "🎉": ["tada", "party", "congrats", "hooray"],
    "🚀": ["rocket", "launch", "ship", "fast"],
    "💯": ["100", "hundred", "perfect"],
    "❤️": ["heart", "love", "<3", "herz"],
    "💔": ["broken_heart", "</3"],
    "🙏": ["pray", "thanks", "please", "thank_you", "danke", "bitte"],
    "👏": ["clap", "applause", "bravo"],
    "🙌": ["raised_hands", "hooray", "yay"],
    "👋": ["wave", "hello", "hi", "bye", "hallo"],
    "🤝": ["handshake", "deal", "agree"],
    "👀": ["eyes", "look", "watching", "peek"],
    "✅": ["white_check_mark", "check", "done", "yes"],
    "❌": ["x", "cross", "no", "error", "fail"],
    "⚠️": ["warning", "warn", "alert"],
    "💡": ["bulb", "idea", "tip"],
    "⭐": ["star", "favorite"],
    "⚡": ["zap", "lightning", "fast"],
    "🐧": ["penguin", "linux", "tux"],
    "🦀": ["crab", "rust"],
    "🐍": ["snake", "python"],
    "🤷": ["shrug", "idk", "whatever"],
    "🤦": ["facepalm", "ugh"],
}


def to_neutral_emoji(codepoints: list[int]) -> str:
    out: list[int] = []
    for cp in codepoints:
        if cp == 0:
            out.append(0xFE0F)
        elif 0x1F3FB <= cp <= 0x1F3FF:
            continue
        else:
            out.append(cp)
    return "".join(chr(c) for c in out)


def load_variant(resource_path: str) -> GLib.Variant:
    data = Gio.resources_lookup_data(resource_path, 0)
    return GLib.Variant.new_from_bytes(GLib.VariantType("a(aussasasu)"), data, True)


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    out_path = root / "data" / "emojis.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)

    de_gresource = Path("/usr/share/gtk-4.0/emoji/de.gresource")
    has_de = de_gresource.exists()
    if has_de:
        res_de = Gio.Resource.load(str(de_gresource))
        Gio.resources_register(res_de)
        variant = load_variant("/org/gtk/libgtk/emoji/de.data")
    else:
        variant = load_variant("/org/gtk/libgtk/emoji/en.data")

    seen: set[str] = set()
    emojis: list[dict[str, object]] = []

    for i in range(variant.n_children()):
        cp, en_name, loc_name, en_kw, loc_kw, group_id = variant.get_child_value(i).unpack()
        if group_id not in VALID_GROUPS:
            continue

        ch = to_neutral_emoji(cp)
        if not ch or ch in seen:
            continue
        seen.add(ch)

        tokens: list[str] = []
        seen_tokens: set[str] = set()

        def add_terms(items: list[str]) -> None:
            for raw in items:
                term = raw.strip().lower()
                if term and term not in seen_tokens:
                    seen_tokens.add(term)
                    tokens.append(term)

        add_terms([en_name])
        if has_de and loc_name and loc_name != en_name:
            add_terms([loc_name])
        add_terms(EXTRA_ALIASES.get(ch, []))
        add_terms(list(en_kw))
        if has_de:
            add_terms(list(loc_kw))

        entry: dict[str, object] = {
            "e": ch,
            "n": en_name,
            "c": int(group_id),
            "s": " ".join(tokens),
        }
        if has_de and loc_name and loc_name != en_name:
            entry["d"] = loc_name

        emojis.append(entry)

    payload = {
        "categories": CATEGORIES,
        "emojis": emojis,
    }

    out_path.write_text(
        json.dumps(payload, ensure_ascii=False, separators=(",", ":")) + "\n",
        encoding="utf-8",
    )
    print(f"Wrote {len(emojis)} emojis across {len(CATEGORIES)} categories to {out_path} ({out_path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
