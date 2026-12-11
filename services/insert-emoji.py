#!/usr/bin/env python3
"""Wayland / Hyprland emoji insertion helper for Linux-Smilies.

Inserts an emoji (or multi-emoji string) into the currently focused Wayland/XWayland
window via temporary sensitive clipboard + virtual-keyboard paste (`wtype`), then
restores the user's previous clipboard contents.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import time

MODERN_TERMINAL_CLASSES = {
    "kitty",
    "alacritty",
    "foot",
    "footclient",
    "wezterm",
    "org.wezfurlong.wezterm",
    "ghostty",
    "com.mitchellh.ghostty",
    "konsole",
    "org.kde.konsole",
    "gnome-terminal",
    "gnome-terminal-server",
    "org.gnome.terminal",
    "kgx",
    "org.gnome.console",
    "tilix",
    "terminator",
    "rio",
    "tabby",
    "warp",
    "dev.warp.warp",
    "contour",
    "com.system76.cosmicterm",
    "cosmic-term",
    "blackbox",
    "hyper",
}

LEGACY_SHIFT_INSERT_CLASSES = {
    "xterm",
    "uxterm",
    "urxvt",
    "rxvt",
    "st",
    "st-256color",
}

IGNORED_MIMES = {
    "TARGETS",
    "TIMESTAMP",
    "MULTIPLE",
    "SAVE_TARGETS",
    "DELETE",
    "x-kde-passwordManagerHint",
}

MAX_SNAPSHOT_BYTES = 15 * 1024 * 1024  # 15 MiB


def get_active_window() -> tuple[str, str]:
    """Return (address, lowercased_class) of the active Hyprland window."""
    try:
        proc = subprocess.run(
            ["hyprctl", "activewindow", "-j"],
            capture_output=True,
            text=True,
            timeout=0.5,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return ("", "")
        data = json.loads(proc.stdout)
        if not isinstance(data, dict):
            return ("", "")
        addr = str(data.get("address") or "").strip()
        cls = str(data.get("class") or "").strip().lower()
        if addr in ("", "0x0"):
            return ("", "")
        return (addr, cls)
    except Exception:
        return ("", "")


def classify_paste_shortcut(window_class: str) -> str:
    """Return 'ctrl_shift_v', 'shift_insert', or 'ctrl_v'."""
    if not window_class:
        return "ctrl_v"
    if window_class in LEGACY_SHIFT_INSERT_CLASSES:
        return "shift_insert"
    if (
        window_class in MODERN_TERMINAL_CLASSES
        or window_class.endswith("term")
        or "terminal" in window_class
    ):
        return "ctrl_shift_v"
    return "ctrl_v"


def snapshot_clipboard() -> tuple[str | None, bytes | None]:
    """Capture current Wayland clipboard (mime_type, raw_bytes), or (None, None) if empty."""
    try:
        proc = subprocess.run(
            ["wl-paste", "--list-types"],
            capture_output=True,
            text=True,
            timeout=0.4,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return (None, None)

        mimes = [
            line.strip()
            for line in proc.stdout.splitlines()
            if line.strip() and line.strip() not in IGNORED_MIMES
        ]
        if not mimes or "x-kde-passwordManagerHint" in proc.stdout.splitlines():
            # Do not snapshot/re-copy a secret manager buffer without its secret flag;
            # if a password manager currently owns clipboard, skip snapshot restoration.
            if "x-kde-passwordManagerHint" in [l.strip() for l in proc.stdout.splitlines()]:
                return ("__KEEP_SECRET__", None)
            return (None, None)

        chosen_read_mime: str | None = None
        chosen_write_mime: str | None = None

        text_mimes = [
            "text/plain;charset=utf-8",
            "text/plain; charset=utf-8",
            "text/plain",
            "UTF8_STRING",
            "STRING",
            "TEXT",
        ]
        image_mimes = ["image/png", "image/webp", "image/jpeg", "image/bmp"]

        has_text = any(m in mimes for m in text_mimes)
        if not has_text:
            for im in image_mimes:
                if im in mimes:
                    chosen_read_mime = im
                    chosen_write_mime = im
                    break

        if chosen_read_mime is None:
            for tm in text_mimes:
                if tm in mimes:
                    chosen_read_mime = tm
                    chosen_write_mime = "text/plain;charset=utf-8"
                    break

        if chosen_read_mime is None:
            chosen_read_mime = mimes[0]
            chosen_write_mime = mimes[0]

        data_proc = subprocess.run(
            ["wl-paste", "--no-newline", "--type", chosen_read_mime],
            capture_output=True,
            timeout=0.5,
            check=False,
        )
        if data_proc.returncode != 0 or len(data_proc.stdout) > MAX_SNAPSHOT_BYTES:
            return (None, None)
        return (chosen_write_mime, data_proc.stdout)
    except Exception:
        return (None, None)


def wl_copy(data: bytes, mime: str = "text/plain;charset=utf-8", sensitive: bool = False) -> bool:
    cmd = ["wl-copy", "--type", mime]
    if sensitive:
        cmd.append("--sensitive")
    try:
        proc = subprocess.run(
            cmd,
            input=data,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=0.6,
            check=False,
        )
        return proc.returncode == 0
    except Exception:
        return False


def wl_clear() -> None:
    try:
        subprocess.run(
            ["wl-copy", "--clear"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=0.4,
            check=False,
        )
    except Exception:
        pass


def send_paste_keystroke(shortcut: str) -> bool:
    if shortcut == "ctrl_shift_v":
        cmd = ["wtype", "-M", "ctrl", "-M", "shift", "-k", "v", "-m", "shift", "-m", "ctrl"]
    elif shortcut == "shift_insert":
        cmd = ["wtype", "-M", "shift", "-k", "Insert", "-m", "shift"]
    else:
        cmd = ["wtype", "-M", "ctrl", "-k", "v", "-m", "ctrl"]

    try:
        proc = subprocess.run(
            cmd,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=0.8,
            check=False,
        )
        return proc.returncode == 0
    except Exception:
        return False


def type_directly(text: str) -> bool:
    try:
        proc = subprocess.run(
            ["wtype", "--", text],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=0.8,
            check=False,
        )
        return proc.returncode == 0
    except Exception:
        return False


def main() -> int:
    parser = argparse.ArgumentParser(description="Insert emoji into focused Wayland app.")
    parser.add_argument("emoji", help="Emoji text to insert")
    parser.add_argument(
        "--copy-only",
        action="store_true",
        help="Only copy emoji to clipboard without pasting",
    )
    parser.add_argument(
        "--no-restore",
        action="store_true",
        help="Leave emoji on clipboard after pasting instead of restoring previous clipboard",
    )
    parser.add_argument(
        "--delay-ms",
        type=int,
        default=65,
        help="Initial delay (ms) before pasting so Wayland focus returns to target window",
    )
    args = parser.parse_args()

    text = args.emoji
    if not text:
        return 1

    payload = text.encode("utf-8")

    if args.copy_only:
        ok = wl_copy(payload, sensitive=False)
        print("copied" if ok else "error")
        return 0 if ok else 1

    # Snapshot existing clipboard while waiting for focus transition
    t0 = time.monotonic()
    prev_mime: str | None = None
    prev_bytes: bytes | None = None
    if not args.no_restore:
        prev_mime, prev_bytes = snapshot_clipboard()

    elapsed_ms = (time.monotonic() - t0) * 1000.0
    remaining_ms = args.delay_ms - elapsed_ms
    if remaining_ms > 0:
        time.sleep(remaining_ms / 1000.0)

    addr, win_class = get_active_window()
    if not addr:
        # Empty workspace / no focused window: fall back to persistent clipboard copy
        ok = wl_copy(payload, sensitive=False)
        print("copied" if ok else "error")
        return 0 if ok else 1

    # If a password manager currently owns a secret on the clipboard and restore is requested,
    # avoid clobbering the secret buffer by trying direct wtype first.
    if prev_mime == "__KEEP_SECRET__" and not args.no_restore:
        if type_directly(text):
            print("typed")
            return 0

    use_sensitive = not args.no_restore
    if not wl_copy(payload, sensitive=use_sensitive):
        if type_directly(text):
            print("typed")
            return 0
        print("error")
        return 1

    # Let focused Wayland client receive wl_data_device.selection offer
    time.sleep(0.035)

    shortcut = classify_paste_shortcut(win_class)
    pasted = send_paste_keystroke(shortcut)
    if not pasted:
        pasted = type_directly(text)

    if not args.no_restore and prev_mime != "__KEEP_SECRET__":
        time.sleep(0.170)
        if prev_mime is not None and prev_bytes is not None:
            wl_copy(prev_bytes, mime=prev_mime, sensitive=False)
        else:
            wl_clear()

    print("inserted" if pasted else "copied")
    return 0


if __name__ == "__main__":
    sys.exit(main())
