"""Genera las imágenes del asistente de Inno Setup a partir de recursos/png.

Uso: python installer/make_images.py   (requiere Pillow)
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "recursos" / "png"
OUT = Path(__file__).resolve().parent / "images"
NAVY = (0x14, 0x23, 0x4B)
WHITE = (255, 255, 255)

icon = Image.open(SRC / "atenea-icono-1024.png").convert("RGBA")


def compose(size, bg, icon_px, top=None):
    """Fondo liso con el icono centrado (o a la altura `top`)."""
    canvas = Image.new("RGB", size, bg)
    mark = icon.resize((icon_px, icon_px), Image.LANCZOS)
    x = (size[0] - icon_px) // 2
    y = (size[1] - icon_px) // 2 if top is None else top
    canvas.paste(mark, (x, y), mark)
    return canvas


OUT.mkdir(exist_ok=True)
# Panel izquierdo (bienvenida / final): 164x314 a 100 %, y 200 % para HiDPI.
for scale in (1, 2):
    w, h = 164 * scale, 314 * scale
    compose((w, h), NAVY, 112 * scale, top=70 * scale).save(
        OUT / f"wizard-{scale * 100}.bmp"
    )
# Esquina superior derecha de las demás páginas: 55x55 y 110x110.
for scale in (1, 2):
    s = 55 * scale
    compose((s, s), WHITE, s).save(OUT / f"wizard-small-{scale * 100}.bmp")
print("Imágenes en", OUT)
