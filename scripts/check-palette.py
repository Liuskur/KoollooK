#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""KoollooK palette consistency + contrast checker (stdlib only).

Single source: shared/appearance/palette.json. Enforces that color
schemes, Plasma Style variants (desktoptheme colors + FallbackTheme),
look-and-feel defaults (scheme/accent/style/decoration together) and
Aurorae decoration geometry match the tokens, and that every
ForegroundNormal/BackgroundNormal pair meets WCAG AA contrast 4.5.
Usage: check-palette.py [repo-root]
"""
import configparser
import json
import sys
from pathlib import Path


def parse_ini(path):
    c = configparser.ConfigParser()
    c.optionxform = str
    c.read(path)
    return c


def rgb(value):
    return tuple(int(x) for x in value.split(",")[:3])


def hexs(value):
    return "#%02x%02x%02x" % rgb(value)


def luminance(color):
    def f(c):
        c /= 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (f(x) for x in color)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = luminance(a), luminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def check(root):
    errors = []
    palette = json.loads((root / "shared/appearance/palette.json").read_text())
    token_map = {
        "windowBackground": ("Colors:Window", "BackgroundNormal"),
        "windowForeground": ("Colors:Window", "ForegroundNormal"),
        "buttonBackground": ("Colors:Button", "BackgroundNormal"),
        "buttonForeground": ("Colors:Button", "ForegroundNormal"),
        "tooltipForeground": ("Colors:Tooltip", "ForegroundNormal"),
        "tooltipBackground": ("Colors:Tooltip", "BackgroundNormal"),
        "viewForeground": ("Colors:View", "ForegroundNormal"),
        "complementaryBackground": ("Colors:Complementary", "BackgroundNormal"),
        "complementaryForeground": ("Colors:Complementary", "ForegroundNormal"),
        "selectionBackground": ("Colors:Selection", "BackgroundNormal"),
        "selectionForeground": ("Colors:Selection", "ForegroundNormal"),
        "wmActiveBackground": ("WM", "activeBackground"),
        "wmActiveForeground": ("WM", "activeForeground"),
        "wmInactiveBackground": ("WM", "inactiveBackground"),
        "wmInactiveForeground": ("WM", "inactiveForeground"),
    }
    for name, tokens in palette["variants"].items():
        scheme = root / "theme/color-schemes" / (name + ".colors")
        if not scheme.exists():
            errors.append("missing color scheme %s" % scheme)
            continue
        c = parse_ini(scheme)
        for token, (section, key) in token_map.items():
            if token not in tokens:
                continue
            actual = hexs(c[section][key])
            if actual != tokens[token]:
                errors.append("%s %s: palette %s != scheme %s"
                              % (name, token, tokens[token], actual))
        for section in c.sections():
            if section.startswith("Colors:") and \
                    c.has_option(section, "ForegroundNormal") and \
                    c.has_option(section, "BackgroundNormal"):
                ratio = contrast(rgb(c[section]["ForegroundNormal"]),
                                 rgb(c[section]["BackgroundNormal"]))
                if ratio < 4.5:
                    errors.append("%s %s contrast %.2f < 4.5"
                                  % (name, section, ratio))
    # Color roles (Rait 2026-12-24/25): elephant yellow is the
    # dark-theme white substitute (symbolic icons, trash, tooltip
    # text); window #fffad4, button #fcfcbe, view #efebe3 in dark;
    # griffin-teal is hover/accent (light selection too); dark
    # window background #1d1d27, button background #16162e;
    # selection is gold #e8be74 / dark-teal text #154640 /
    # elephant inactive text; light tooltip text
    # stays darker yellow.
    for scheme_name in ("Koollook", "KoollookLight"):
        c = parse_ini(root / "theme/color-schemes" / (scheme_name + ".colors"))
        if hexs(c["Colors:Complementary"]["ForegroundNormal"]) != palette["elephantYellow"]:
            errors.append("%s complementary foreground must be elephant yellow" % scheme_name)
        want_sel = (palette["selectionBackground"]
                    if scheme_name == "Koollook" else palette["griffinTeal"])
        if hexs(c["Colors:Selection"]["BackgroundNormal"]) != want_sel:
            errors.append("%s selection background must be %s"
                          % (scheme_name, want_sel))
        want_tooltip = (palette["tooltipText"] if scheme_name == "Koollook"
                        else palette["tooltipYellow"])
        if hexs(c["Colors:Tooltip"]["ForegroundNormal"]) != want_tooltip:
            errors.append("%s tooltip foreground must be %s"
                          % (scheme_name, want_tooltip))
    dark = parse_ini(root / "theme/color-schemes/Koollook.colors")
    for section in ("Colors:Header",):
        if hexs(dark[section]["ForegroundNormal"]) != palette["elephantYellow"]:
            errors.append("Koollook %s foreground must be elephant yellow" % section)
    if hexs(dark["Colors:Window"]["ForegroundNormal"]) != palette["windowText"]:
        errors.append("Koollook window text must be #fffad4")
    if hexs(dark["Colors:Window"]["BackgroundNormal"]) != palette["windowBackground"]:
        errors.append("Koollook window background must be #1d1d27")
    if hexs(dark["Colors:Button"]["BackgroundNormal"]) != palette["buttonBackground"]:
        errors.append("Koollook button background must be #16162e")
    if hexs(dark["Colors:Button"]["ForegroundNormal"]) != palette["buttonText"]:
        errors.append("Koollook button text must be #fcfcbe")
    if hexs(dark["Colors:View"]["ForegroundNormal"]) != palette["viewText"]:
        errors.append("Koollook view text must be #efebe3")
    if hexs(dark["Colors:Selection"]["ForegroundNormal"]) != palette["selectionText"]:
        errors.append("Koollook selection text must be #154640")
    if hexs(dark["Colors:Selection"]["ForegroundInactive"]) != palette["selectionInactiveText"]:
        errors.append("Koollook selection inactive text must be elephant yellow")
    if hexs(dark["Colors:Tooltip"]["BackgroundNormal"]) != palette["tooltipBackground"]:
        errors.append("Koollook tooltip background must be #353945")
    if hexs(dark["Colors:Tooltip"]["ForegroundNormal"]) != palette["tooltipText"]:
        errors.append("Koollook tooltip text must be elephant yellow")
    for section in dark.sections():
        if section != "Colors:Selection" and dark.has_option(
                section, "ForegroundInactive") and \
                hexs(dark[section]["ForegroundInactive"]) != palette["inactiveText"]:
            errors.append("Koollook %s inactive text must be #808590" % section)
    if hexs(dark["WM"]["activeForeground"]) != palette["elephantYellow"]:
        errors.append("Koollook WM activeForeground must be elephant yellow")
    # Plasma Style variants inherit assets, pin matching colors.
    for name in ("KoollookEesti", "KoollookLiwi"):
        base = root / "theme/plasma/desktoptheme" / name
        meta = json.loads((base / "metadata.json").read_text())
        if meta["KPlugin"]["Id"] != name:
            errors.append("%s metadata Id mismatch" % name)
        plasmarc = parse_ini(base / "plasmarc")
        if plasmarc["Settings"]["FallbackTheme"] != "Koollook":
            errors.append("%s must FallbackTheme=Koollook" % name)
        colors = parse_ini(base / "colors")
        tokens = palette["variants"][name]
        if hexs(colors["Colors:Window"]["BackgroundNormal"]) != \
                tokens["windowBackground"]:
            errors.append("%s desktoptheme colors drift from palette" % name)
    main_plasmarc = parse_ini(
        root / "theme/plasma/desktoptheme/Koollook/plasmarc")
    if main_plasmarc["Settings"]["FallbackTheme"] != "default":
        errors.append("Koollook style must FallbackTheme=default")
    # Look-and-feel binds scheme + accent + style + decoration together.
    for lnf, scheme_name in (("org.koollook.desktop", "Koollook"),
                             ("org.koollook.light.desktop", "KoollookLight")):
        defaults = (root / "theme/look-and-feel" / lnf /
                    "contents/defaults").read_text()
        accent = palette["variants"][scheme_name]["accent"]
        accent_rgb = ",".join(str(int(accent[i:i + 2], 16))
                              for i in (1, 3, 5))
        for needle in ("ColorScheme=" + scheme_name,
                       "AccentColor=" + accent_rgb,
                       "[plasmarc][Theme]\nname=Koollook",
                       "theme=" + palette["decoration"]["theme"]):
            if needle not in defaults:
                errors.append("%s defaults missing %r" % (lnf, needle))
    # Decoration geometry tokens.
    rc = parse_ini(root / "theme/window-decoration/Koollook/Koollookrc")
    deco = palette["decoration"]
    for key, token in (("TitleHeight", "titleHeight"),
                       ("BorderLeft", "borderLeft"),
                       ("BorderRight", "borderRight"),
                       ("BorderBottom", "borderBottom")):
        if int(rc["Layout"][key]) != deco[token]:
            errors.append("decoration %s drift from palette" % key)
    return errors


def main(argv):
    root = Path(argv[0]) if argv else Path(__file__).resolve().parent.parent
    errors = check(root)
    for e in errors:
        print(e)
    if errors:
        print("%d palette error(s)" % len(errors), file=sys.stderr)
        return 1
    print("KoollooK palette OK (schemes, Plasma Style variants, "
          "look-and-feel, decoration, contrast >= 4.5)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
