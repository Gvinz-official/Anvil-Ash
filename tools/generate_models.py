"""Собирает модели игры в assets/models/*.glb: python3 tools/generate_models.py [имя ...]

Любую модель можно заменить своей, сохранив имя файла и имена узлов внутри.
"""
import sys

import numpy as np

import models_craft
import models_forge
import models_house
import models_people
import models_village
import models_world

BUILDERS = {**models_forge.BUILDERS, **models_people.BUILDERS, **models_world.BUILDERS, **models_village.BUILDERS, **models_house.BUILDERS, **models_craft.BUILDERS}


# Тени в щелях: размер ячейки, дальность, сила; у больших сцен — границы, где они нужны.
OCCLUSION = {
    "building": dict(cell=0.045, radius=0.75, strength=0.8),
    "yard": dict(cell=0.11, radius=1.1, strength=0.8, bounds=((-15, -0.3, -8), (15, 7, 30))),
    "village": dict(cell=0.11, radius=1.1, strength=0.8, bounds=((-22, -0.3, 17), (26, 6, 30))),
    "field": dict(cell=0.11, radius=1.1, strength=0.8, bounds=((-14, -0.3, -4), (14, 7, 62))),
    "bout_ring": dict(cell=0.04, radius=0.4),
    "wagon": dict(cell=0.03, radius=0.5),
}


def finish(model):
    """Общая отделка: дробление больших граней и запечённые тени."""
    if model.name == "building":
        model.tessellate(0.55, ("plaster",))
    size = max(np.ptp(np.concatenate([t.reshape(-1, 3) for f in model.parts.values() for c in f.values() for t, _, _ in c]), axis=0))
    small = dict(cell=float(np.clip(size / 90, 0.006, 0.03)), radius=float(np.clip(size / 7, 0.04, 0.4)))
    model.occlude(**OCCLUSION.get(model.name, small))


def main():
    names = sys.argv[1:] or BUILDERS
    total = 0
    for name in names:
        model = BUILDERS[name](name)
        finish(model)
        count = model.save()
        total += count
        print(f"{name:18} {count:6} треугольников")
    print(f"{'всего':18} {total:6}")


if __name__ == "__main__":
    main()
