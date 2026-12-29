"""Собирает модели игры в assets/models/*.glb: python3 tools/generate_models.py [имя ...]

Любую модель можно заменить своей, сохранив имя файла и имена узлов внутри.
"""
import sys

import models_forge
import models_people
import models_world

BUILDERS = {**models_forge.BUILDERS, **models_people.BUILDERS, **models_world.BUILDERS}


def main():
    names = sys.argv[1:] or BUILDERS
    total = 0
    for name in names:
        model = BUILDERS[name](name)
        count = model.save()
        total += count
        print(f"{name:18} {count:6} треугольников")
    print(f"{'всего':18} {total:6}")


if __name__ == "__main__":
    main()
