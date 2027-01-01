class_name VillagerPoses
extends RefCounted
## Позы мирных жителей; t — время в секундах для повторяющихся движений.

enum Idle { RELAXED, HIPS, FRONT, CROSSED, CHIN }


static func rest(idle: Idle, lean := 0.014) -> PersonPose:
	var pose := PersonPose.new()
	pose.set_body(Vector3(lean, -0.008, 0.0), Vector3(0.02, 0.0, -lean))
	match idle:
		Idle.HIPS:
			for side in 2:
				var x := -1.0 if side == PersonPose.RIGHT else 1.0
				pose.set_hand(
					side, Vector3(x * 0.235, 1.03, 0.075),
					PersonPose.point(Vector3(-x * 0.55, -0.5, 0.65), Vector3(0, 1, 0.3)),
					0.3, Vector3(x, 0.0, -0.45)
				)
		Idle.FRONT:
			pose.set_hand(
				PersonPose.RIGHT, Vector3(-0.085, 1.0, 0.245),
				PersonPose.point(Vector3(0.9, -0.35, 0.25), Vector3(0, 0.6, 1)), 0.45
			)
			pose.set_hand(
				PersonPose.LEFT, Vector3(0.09, 0.985, 0.275),
				PersonPose.point(Vector3(-0.9, -0.25, 0.1), Vector3(0, 0.6, 1)), 0.45
			)
			pose.head.x = 0.04
		Idle.CROSSED:
			pose.set_hand(
				PersonPose.RIGHT, Vector3(0.05, 1.17, 0.225),
				PersonPose.point(Vector3(1.0, 0.18, -0.1), Vector3(0, 1, 0)), 0.3, Vector3(-0.8, -0.8, 0.2)
			)
			pose.set_hand(
				PersonPose.LEFT, Vector3(-0.05, 1.2, 0.28),
				PersonPose.point(Vector3(-1.0, 0.1, -0.3), Vector3(0, 1, 0)), 0.35, Vector3(0.8, -0.8, 0.2)
			)
			pose.chest.x = 0.05
		Idle.CHIN:
			pose.set_hand(
				PersonPose.RIGHT, Vector3(-0.075, 1.35, 0.215),
				PersonPose.point(Vector3(0.45, 0.85, -0.25), Vector3(-0.3, 0.3, -1)), 0.45, Vector3(-0.5, -1, 0.1)
			)
			pose.set_hand(
				PersonPose.LEFT, Vector3(-0.02, 1.08, 0.22),
				PersonPose.point(Vector3(-1.0, 0.1, 0.0), Vector3(0, 1, 0)), 0.3, Vector3(0.7, -0.8, -0.2)
			)
			pose.head = Vector3(0.05, 0.0, 0.05)
	return pose


static func talk(gesture: int, idle := Idle.RELAXED) -> PersonPose:
	var pose := rest(idle)
	match gesture:
		1:
			# Ладонь вверх: «вот так».
			pose.set_hand(
				PersonPose.RIGHT, Vector3(-0.27, 1.1, 0.29),
				PersonPose.point(Vector3(-0.15, 0.15, 1), Vector3(-1, 0.25, 0)), 0.2, Vector3(-0.5, -0.8, -0.5)
			)
			pose.chest = Vector3(0.04, 0.12, 0.0)
		2:
			# Обе руки разведены.
			for side in 2:
				var x := -1.0 if side == PersonPose.RIGHT else 1.0
				pose.set_hand(
					side, Vector3(x * 0.3, 1.13, 0.26),
					PersonPose.point(Vector3(x * 0.45, 0.2, 1), Vector3(x, 0.4, 0)), 0.2, Vector3(x * 0.5, -0.8, -0.5)
				)
			pose.head.z = 0.05
		3:
			# Указывает пальцем в такт словам.
			pose.set_hand(
				PersonPose.LEFT, Vector3(0.2, 1.22, 0.3),
				PersonPose.point(Vector3(-0.1, 0.75, 0.7), Vector3(-1, 0.2, -0.2)), 0.6, Vector3(0.6, -0.9, -0.2)
			)
			pose.chest = Vector3(0.05, -0.1, 0.0)
	return pose


static func wave(t: float) -> PersonPose:
	var pose := PersonPose.new()
	var swing := sin(t * 11.0)
	pose.set_hand(
		PersonPose.RIGHT, Vector3(-0.4 + swing * 0.035, 1.5, 0.16),
		PersonPose.point(Vector3(-0.1 + swing * 0.28, 1, 0.1), Vector3(1, 0, 0)), 0.05, Vector3(-0.8, -1, -0.2)
	)
	pose.chest.z = -0.03
	return pose


## Обе руки на черенке; top — верхняя кисть, tip — куда смотрит нижний конец.
static func hold_stick(pose: PersonPose, top: Vector3, tip: Vector3) -> PersonPose:
	var along := (tip - top).normalized()
	var side := Vector3(1, 0, 0)
	pose.set_hand(
		PersonPose.RIGHT, top, PersonPose.point(Vector3(0.75, -0.2, 0.6), -along), 0.95, Vector3(-0.9, -0.6, -0.1)
	)
	pose.set_hand(
		PersonPose.LEFT, top + along * 0.38, PersonPose.point(Vector3(-0.6, -0.35, 0.7), -along), 0.95,
		side * 0.9 + Vector3(0, -0.6, -0.1)
	)
	return pose


static func hoe(t: float) -> PersonPose:
	# Медленно вверх, быстро вниз.
	var k := fposmod(t * 0.62, 1.0)
	var lift := smoothstep(0.0, 0.62, k) * (1.0 - smoothstep(0.7, 0.8, k))
	var pose := PersonPose.new()
	pose.set_body(Vector3(0, -0.05, -0.03), Vector3(0.34 - lift * 0.3, 0.1, 0), Vector3(0.18, 0, 0))
	pose.set_feet(Vector3(-0.14, 0, -0.1), Vector3(0.13, 0, 0.14))
	return hold_stick(pose, Vector3(-0.12, 1.12 + lift * 0.1, 0.2), Vector3(0.05, 0.12 + lift * 0.95, 0.85))


static func sweep(t: float) -> PersonPose:
	var swing := sin(t * 3.0)
	var pose := PersonPose.new()
	pose.set_body(Vector3(swing * 0.02, -0.02, 0), Vector3(0.16, -swing * 0.16, 0), Vector3(0.22, 0, 0))
	return hold_stick(pose, Vector3(-0.1, 1.16, 0.27), Vector3(0.1 + swing * 0.45, 0.0, 0.95))


## Один удар молотом за столько секунд; удар приходится на FORGE_HIT периода.
const FORGE_PERIOD := 1.15
const FORGE_HIT := 0.62


## Насколько поднят молот, 0..1.
static func get_forge_lift(t: float) -> float:
	var k := fposmod(t / FORGE_PERIOD, 1.0)
	return smoothstep(0.0, 0.45, k) * (1.0 - smoothstep(0.5, FORGE_HIT, k))


## Куёт: правая рука поднимает и роняет молот, левая держит вещь на наковальне.
static func forge(t: float) -> PersonPose:
	var lift := get_forge_lift(t)
	var pose := PersonPose.new()
	pose.set_body(Vector3(0, -0.03, 0.0), Vector3(0.24 - lift * 0.16, 0.12 - lift * 0.2, 0), Vector3(0.3, 0, 0))
	pose.set_feet(Vector3(-0.13, 0, -0.1), Vector3(0.14, 0, 0.1))
	pose.set_hand(
		PersonPose.RIGHT, Vector3(-0.16 - lift * 0.12, 0.93 + lift * 0.58, 0.36 - lift * 0.14),
		PersonPose.point(Vector3(0.3, 0.1 + lift * 0.9, 0.9 - lift * 0.5), Vector3(0, 1, -0.3)), 0.95, Vector3(-0.9, -0.5, -0.3)
	)
	pose.set_hand(
		PersonPose.LEFT, Vector3(0.17, 0.86, 0.38),
		PersonPose.point(Vector3(-0.3, -0.1, 1), Vector3(0, 1, 0)), 0.95, Vector3(0.9, -0.6, 0)
	)
	return pose


## Тянет верёвку из колодца, руки по очереди.
static func draw_water(t: float) -> PersonPose:
	var pose := PersonPose.new()
	var pull := sin(t * 3.4)
	pose.set_body(Vector3(0, -0.03, -0.02), Vector3(0.24, pull * 0.08, 0), Vector3(0.2, 0, 0))
	for side in 2:
		var x := -1.0 if side == PersonPose.RIGHT else 1.0
		pose.set_hand(
			side, Vector3(x * 0.05, 1.14 + pull * x * 0.14, 0.38),
			PersonPose.point(Vector3(-x * 0.5, 0.1, 0.9), Vector3(0, 1, 0)), 0.95, Vector3(x * 0.9, -0.7, 0)
		)
	return pose


static func sit(t: float) -> PersonPose:
	var pose := PersonPose.new()
	pose.set_body(Vector3(0, -0.4, -0.04), Vector3(0.1, 0, sin(t * 0.3) * 0.03))
	pose.set_feet(Vector3(-0.13, 0, 0.42), Vector3(0.13, 0, 0.36))
	for side in 2:
		var x := -1.0 if side == PersonPose.RIGHT else 1.0
		pose.set_hand(
			side, Vector3(x * 0.13, 1.03, 0.36),
			PersonPose.point(Vector3(-x * 0.2, -0.3, 1), Vector3(-x, 0.5, 0)), 0.3, Vector3(x, -0.3, -0.5)
		)
	return pose


static func cheer(t: float, arm: int) -> PersonPose:
	var pose := PersonPose.new()
	var x := -1.0 if arm == PersonPose.RIGHT else 1.0
	var bob := absf(sin(t * 6.0))
	pose.set_body(Vector3(0, -0.03 + bob * 0.03, 0), Vector3(-0.05, 0, 0))
	pose.set_hand(
		arm, Vector3(x * 0.3, 1.66 + bob * 0.1, 0.12),
		PersonPose.point(Vector3(0, 1, 0.1), Vector3(-x, 0, 0)), 1.0, Vector3(x, -0.6, 0.2)
	)
	return pose


## Смотрит в небо из-под руки.
static func gaze_up(lean: float) -> PersonPose:
	var pose := rest(Idle.RELAXED, lean)
	pose.chest.x = -0.08
	pose.set_hand(
		PersonPose.RIGHT, Vector3(-0.13, 1.67, 0.2),
		PersonPose.point(Vector3(0.9, 0.25, 0.2), Vector3(0, 0, -1)), 0.1, Vector3(-1, -0.3, 0.3)
	)
	return pose


## Ведро или корзина в опущенной правой руке.
static func carry(pose: PersonPose) -> PersonPose:
	pose.set_hand(PersonPose.RIGHT, Vector3(-0.42, 0.93, 0.05), Quaternion(Vector3.BACK, 0.1), 0.95)
	return pose


## Черенок на плече.
static func shoulder_tool(pose: PersonPose) -> PersonPose:
	pose.set_hand(
		PersonPose.RIGHT, Vector3(-0.2, 1.16, 0.22),
		PersonPose.point(Vector3(0.2, 0.55, 0.6), Vector3(0, 1, -0.6)), 0.95, Vector3(-0.6, -1, -0.2)
	)
	return pose


## Копьё стоймя в правой руке.
static func hold_spear(pose: PersonPose) -> PersonPose:
	pose.set_hand(
		PersonPose.RIGHT, Vector3(-0.32, 1.1, 0.2),
		PersonPose.point(Vector3(0.1, 0.0, 1), Vector3(0, 1, 0)), 0.95, Vector3(-0.6, -0.7, -0.4)
	)
	return pose


## Фонарь в левой руке, чуть впереди.
static func hold_lantern(pose: PersonPose) -> PersonPose:
	pose.set_hand(
		PersonPose.LEFT, Vector3(0.36, 1.17, 0.26),
		PersonPose.point(Vector3(0.1, 0.1, 1), Vector3(0, 1, 0)), 0.95, Vector3(0.6, -0.8, -0.3)
	)
	return pose
