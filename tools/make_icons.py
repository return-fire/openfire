"""Builds the Godot version's icons from the jeep renders (tools/render_icon.gd). The web remake keeps its own
favicon; nothing here writes to public/.

  python3 godot/tools/make_icons.py

Writes:
  godot/icon.png            512, the jeep on the badge (project, window and web-export icon)
  godot/assets/favicon.ico  16/32/48, the jeep alone, for a Godot web export's page
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

GODOT = Path(__file__).resolve().parent.parent


def jeep_square(pad: float, name: str = "icon_jeep.png") -> Image.Image:
    im = Image.open(GODOT / "assets" / name).convert("RGBA")
    im = im.crop(im.getbbox())
    side = int(max(im.size) * (1 + pad))
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.alpha_composite(im, ((side - im.width) // 2, (side - im.height) // 2))
    return sq


def badge(size: int) -> Image.Image:
    """Dark rounded square with a warm glow behind the jeep and a thin team-split rim (brown | green)."""
    s = 1024
    out = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, s - 1, s - 1), radius=200, fill=255)
    bg = Image.new("RGBA", (s, s), (24, 26, 22, 255))
    glow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((170, 210, 854, 894), fill=(240, 138, 60, 120))
    bg.alpha_composite(glow.filter(ImageFilter.GaussianBlur(120)))
    rim = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(rim)
    d.rounded_rectangle((14, 14, s - 15, s - 15), radius=188, outline=(107, 74, 43, 255), width=22)
    right = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(right).rounded_rectangle((14, 14, s - 15, s - 15), radius=188, outline=(102, 117, 61, 255), width=22)
    half = Image.new("L", (s, s), 0)
    ImageDraw.Draw(half).rectangle((s // 2, 0, s, s), fill=255)
    rim.paste(right, (0, 0), half)
    bg.alpha_composite(rim)
    jeep = jeep_square(0.12).resize((820, 820), Image.LANCZOS)
    bg.alpha_composite(jeep, ((s - 820) // 2, (s - 820) // 2 + 10))
    out.paste(bg, (0, 0), mask)
    return out.resize((size, size), Image.LANCZOS)


def main() -> None:
    fav = jeep_square(0.0, "icon_jeep_small.png")
    fav.resize((256, 256), Image.LANCZOS).save(GODOT / "assets/favicon.ico", sizes=[(16, 16), (32, 32), (48, 48)])
    badge(512).save(GODOT / "icon.png")
    print("icons written")


if __name__ == "__main__":
    sys.exit(main())
