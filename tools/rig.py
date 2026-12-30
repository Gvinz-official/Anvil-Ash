"""Скелет людей и правила, по которым вершины следуют за костями.

Имена и порядок костей общие для всех моделей людей: игра надевает шляпу, лицо или плащ
на скелет тела (scripts/people/person_rig.gd). Все кости в покое без поворота.
"""
import numpy as np

# Имя, родитель, положение сустава. L — сторона +X (левая рука человека, глядящего на +Z).
BONES = [
    ("Hips", None, (0, 0.96, 0)),
    ("Spine", "Hips", (0, 1.06, 0)),
    ("Chest", "Spine", (0, 1.2, 0)),
    ("Neck", "Chest", (0, 1.44, 0)),
    ("Head", "Neck", (0, 1.52, 0)),
    ("Jaw", "Head", (0, 1.58, 0.02)),
    ("Mouth", "Head", (0, 1.5533, 0.1095)),
    ("Lids", "Head", (0, 1.6385, 0.0835)),
    ("Gaze", "Head", (0, 1.639, 0.099)),
    ("Brows", "Head", (0, 1.674, 0.1)),
    ("Cape1", "Chest", (0, 1.38, -0.17)),
    ("Cape2", "Cape1", (0, 1.05, -0.23)),
    ("Cape3", "Cape2", (0, 0.72, -0.29)),
]
for _name, _s in (("L", 1), ("R", -1)):
    BONES += [
        ("Pauldron_" + _name, "Chest", (_s * 0.2, 1.36, 0)),
        ("UpperArm_" + _name, "Chest", (_s * 0.27, 1.355, 0)),
        ("Forearm_" + _name, "UpperArm_" + _name, (_s * 0.306, 1.12, 0)),
        ("Hand_" + _name, "Forearm_" + _name, (_s * 0.306, 0.885, 0)),
        ("Fingers_" + _name, "Hand_" + _name, (_s * 0.306, 0.8, 0)),
        ("Thigh_" + _name, "Hips", (_s * 0.1, 0.93, 0)),
        ("Shin_" + _name, "Thigh_" + _name, (_s * 0.1, 0.5, 0.01)),
        ("Foot_" + _name, "Shin_" + _name, (_s * 0.1, 0.09, -0.01)),
    ]
INDEX = {name: i for i, (name, _, _) in enumerate(BONES)}


def ramp(a, b, x):
    """0 при x = a, 1 при x = b, плавно между ними."""
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _mix(p, parts):
    w = np.zeros((len(p), len(BONES)))
    for name, value in parts:
        w[:, INDEX[name]] += value
    return w


def rigid(name):
    return lambda p: _mix(p, [(name, 1.0)])


def torso(p):
    y = p[:, 1]
    spine, chest, neck = ramp(0.97, 1.07, y), ramp(1.1, 1.22, y), ramp(1.42, 1.5, y)
    return _mix(p, [("Hips", 1 - spine), ("Spine", spine * (1 - chest)), ("Chest", chest * (1 - neck)), ("Neck", neck)])


def arm(side):
    """Рукав и рука: плечо сгибается через Pauldron, чтобы ткань не складывалась."""
    def weigh(p):
        x, y = p[:, 0] * (1 if side == "L" else -1), p[:, 1]
        half, upper = ramp(0.15, 0.22, x), ramp(1.37, 1.27, y) * ramp(0.2, 0.25, x)
        fore, hand = ramp(1.165, 1.075, y), ramp(0.915, 0.88, y)
        return _mix(p, [("Chest", (1 - half) * (1 - upper)), ("Pauldron_" + side, half * (1 - upper)), ("UpperArm_" + side, upper * (1 - fore)),
                        ("Forearm_" + side, upper * fore * (1 - hand)), ("Hand_" + side, upper * fore * hand)])
    return weigh


def hand(side):
    def weigh(p):
        fingers = ramp(0.812, 0.788, p[:, 1])
        return _mix(p, [("Hand_" + side, 1 - fingers), ("Fingers_" + side, fingers)])
    return weigh


def leg(side):
    def weigh(p):
        y = p[:, 1]
        thigh, shin, foot = ramp(0.95, 0.85, y), ramp(0.56, 0.45, y), ramp(0.13, 0.08, y)
        return _mix(p, [("Hips", 1 - thigh), ("Thigh_" + side, thigh * (1 - shin)), ("Shin_" + side, thigh * shin * (1 - foot)), ("Foot_" + side, thigh * shin * foot)])
    return weigh


def skirt(p):
    """Подол идёт за ближней ногой, посередине — за обеими."""
    x, y = p[:, 0], p[:, 1]
    legs, shin, left = ramp(0.96, 0.62, y) * 0.9, ramp(0.5, 0.15, y) * 0.6, ramp(-0.1, 0.1, x)
    parts = [("Hips", 1 - legs)]
    for side, k in (("L", left), ("R", 1 - left)):
        parts += [("Thigh_" + side, legs * k * (1 - shin)), ("Shin_" + side, legs * k * shin)]
    return _mix(p, parts)


def head(p):
    """Голова с шеей; подбородок и нижняя часть бороды ходят с челюстью."""
    y, z = p[:, 1], p[:, 2]
    up = ramp(1.42, 1.5, y)
    jaw = ramp(1.562, 1.535, y) * ramp(0.0, 0.05, z) * ramp(1.43, 1.47, y)
    return _mix(p, [("Neck", (1 - up)), ("Head", up * (1 - jaw)), ("Jaw", up * jaw)])


def beard(p):
    jaw = ramp(1.57, 1.54, p[:, 1])
    return _mix(p, [("Head", 1 - jaw), ("Jaw", jaw)])


def drape(p):
    """Бармица, платок, капюшон: сверху голова, внизу лежит на плечах."""
    up = ramp(1.44, 1.58, p[:, 1])
    return _mix(p, [("Chest", 1 - up), ("Head", up)])


def cape(p):
    y = p[:, 1]
    a, b, c = ramp(1.41, 1.33, y), ramp(1.15, 0.95, y), ramp(0.82, 0.62, y)
    return _mix(p, [("Chest", 1 - a), ("Cape1", a * (1 - b)), ("Cape2", a * b * (1 - c)), ("Cape3", a * b * c)])
