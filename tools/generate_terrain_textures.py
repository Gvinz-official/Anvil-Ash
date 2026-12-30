"""Текстуры рельефа для Terrain3D: цвет с высотой и нормаль с шероховатостью в одном файле."""
import numpy as np
from PIL import Image

TEXTURES = "assets/textures/"
OUTPUT = "landscape/textures/"


def linear(a):
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def encoded(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - 0.055)


def read(name):
    return np.asarray(Image.open(TEXTURES + name + ".png").convert("RGB"), float) / 255


def pack(name, source, color, roughness):
    tone, orm = read(source), read(source + "_orm")
    albedo = encoded(linear(tone) * linear(np.array(color)) * 0.72)
    height = orm[..., 2:3]
    image = np.concatenate([albedo, np.clip(height, 0.02, 1)], 2)
    Image.fromarray((image * 255).round().astype("uint8"), "RGBA").save(OUTPUT + f"{name}_alb.png")
    rough = np.clip(roughness * (0.8 + 0.25 * orm[..., 1:2]), 0, 1)
    normal = np.concatenate([read(source + "_n"), rough], 2)
    Image.fromarray((normal * 255).round().astype("uint8"), "RGBA").save(OUTPUT + f"{name}_nrm.png")


pack("grass", "ground", (0.35, 0.50, 0.27), 0.95)
pack("rock", "stone", (0.50, 0.49, 0.47), 0.9)
