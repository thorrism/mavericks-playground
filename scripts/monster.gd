extends CharacterBody3D
## The things that live in the school. Every kind is built from shapes in code:
##   TALL_ONE  Banbo    a tall orange grinning thing, half his face a bloody skull, four arms,
##                      a red bow tie. A real model (models/banbo.glb, made in Meshy, animated in
##                      Mixamo) - the old teal one built from shapes is the fallback   (map letter M)
##   GIANT     Jumbo    a huge green brute with tiny eyes and fists like rocks     (map letter J)
##                      (a real model too once models/jumbo.glb exists)
##   BIRD      Opi      a bloody bird monster (models/opi.glb) - back from retirement in
##                      chapter 1; the old lanky yellow shape-bird is the fallback (map letter O)
##   PLANT     Natchee  a flower with ONE big eye, petals like wings, leaf arms and
##                      five roots it crawls on - it stands rooted, then scuttles   (map letter N, chapter 3+)
##   HOUND     Howler   a low, fast, four-legged thing with ears and a lot of teeth (map letter D, chapter 4+)
##                      (a real model once models/howler.glb exists: made, rigged and animated in Meshy)
##   SPIDER    Skitter  a wide black thing on six legs with a face full of eyes     (map letter K, chapter 6+)
##   BLOB      Gloop    a glowing green heap from the lab tanks that slides after you (map letter G, chapter 8)
## A chapter never has two of the same kind: each one is a character, and you meet more of them
## as the chapters go on (see chapters.gd).
## They wander their room. If one SEES you (in front of it, nothing in the way) or HEARS you
## walking close by, it hunts you: it knows the way around walls, goes to where it last saw
## you, searches around there, and only gives up after a while. But each one is tied to the
## room it was born in - it can't follow you through a doorway, so a door is always an escape.
## If it loses you right next to a cupboard, it walks over and looks inside before it gives up -
## so hide somewhere it DIDN'T see you go.
## Touching one doesn't hurt. When it gets close it WINDS UP (arms go high, it roars), turning
## to face you - then it COMMITS: the last moment of the wind-up it stops turning and SLAMS down
## along a straight lane in front of it. Get out of that lane before the arms land and it misses
## (and is stuck for a moment); stand there, or step in late, and it lands.

enum Kind { TALL_ONE, GIANT, BIRD, PLANT, HOUND, SPIDER, BLOB }
enum Attack { NONE, WINDUP, STRIKE, RECOVER }
## How it gets about - drives the walk animation (see _animate).
##   LEGS       two legs with knees (Banbo, Jumbo, Opi)
##   ROOTS      no legs: it drags itself along on its roots, heaving with every pull (Natchee)
##   QUAD       four legs, the front pair are its "arms" (Howler)
##   MANY_LEGS  six legs that skitter in two sets of three (Skitter)
##   SLIDE      no legs at all: it squashes and stretches its way along (Gloop)
enum Gait { LEGS, ROOTS, QUAD, MANY_LEGS, SLIDE }

@export var kind := Kind.TALL_ONE

@export_group("Behaviour (set per kind in _apply_kind, tweak here to override)")
@export var wander_speed := 1.8
@export var chase_speed := 4.6         # the robot runs at 7, so you can outrun it
@export var accel := 14.0              # how fast it gets up to speed / stops (heavier = smaller)
@export var turn_rate := 5.0           # radians per second it can turn while walking
@export var see_distance := 9.0        # how far it can spot you
@export var see_angle := 100.0         # degrees: how wide its eyes look (360 = all round)
@export var hear_distance := 3.0       # you walking this close = it comes to look
@export var wander_radius := 8.0       # how far it strolls from home
@export var lose_after := 2.0          # seconds it keeps going for your last spot after losing you
@export var search_time := 4.0         # ...then how long it searches around there
@export var spawn_grace := 4.0         # seconds after the level starts before it will notice you
@export var hide_catch_range := 4.0    # if it's already hunting you and this close, a cupboard won't save you
@export var check_cupboard_range := 3.5 # lost you this close to a cupboard? it goes and looks inside (0 = never)
@export var peek_time := 1.6           # seconds it stands at the doors, looking in
@export var gravity := 22.0

@export_group("Attack")
@export var strike_range := 2.8        # it starts its swing when you're this close, in front of it
@export var windup_time := 0.5         # seconds of arms-up warning before the swing (your time to move)
@export var strike_time := 0.18        # how long the swing itself takes
@export var recover_time := 0.8        # seconds it is stuck after a swing
@export var lunge := 1.5               # metres it throws itself forward during the swing (backing off alone won't save you)
@export var track_rate := 4.0          # radians/s it turns to face you while winding up - until it commits
@export var commit_before := 0.12      # seconds before the swing when it stops tracking you (+ strike_time = your real dodge window)
@export var swing_width := 1.1         # metres either side of the lane the arms cover - get further than this to dodge

## Nothing may poke through the ceiling (walls are 3 m).
const MAX_TOP := 2.8

## How big this one is compared to normal (later chapters: 1.05 ... 1.6). Indoors it still has
## to fit under the ceiling; out on the playground there's no ceiling to stop it.
@export var size := 1.0

## True while it is hunting you (audio + screen effects listen to this).
var chasing := false
var kind_name := "the tall one"
var color := Color("2a9aa8")

var _level: Node3D
var _room := -1        # the room it lives in (-1 = free to roam anywhere)
var _home: Vector3
var _target: Vector3
var _path := PackedVector3Array()
var _path_index := 0
var _repath_in := 0.0
var _retarget_in := 0.0
var _idle_for := 0.0        # standing still, having a look around, between wanders
var _was_seeing := false
var _was_hidden := false
var _busted := false        # it watched you climb into the cupboard: hiding won't work this time
var _last_seen: Vector3     # where you were the last time it had eyes on you
var _check: Dictionary = {} # the cupboard it's on its way to look into (see Kinder.nearest_cupboard)
var _checked := Vector2i(-1, -1)   # the one it already looked in this hunt - it won't check it twice
var _peek_timer := 0.0
var _hunt_timer := 0.0
var _search_timer := 0.0
var _cooldown := 0.0
var _grace := 0.0
var _time := 0.0
var _voice_in := 4.0
var _stride_phase := 0.0
var _last_step := 0
var _arm_pose := 0.0     # 0 = arms swinging normally .. 1 = fully in the attack pose
var _arm_target := 0.0   # where the arms are heading (radians on x) while attacking
var _lean := 0.0

## Attack state: what it's doing with its arms right now, and for how much longer.
var attack := Attack.NONE
var _attack_timer := 0.0
var _strike_dir := Vector3.FORWARD
var _strike_from := Vector3.ZERO   # where it stood when the swing started (the lane begins here)

var _visual: Node3D
var _head: Node3D
var _left_leg: Node3D          # null for kinds without legs (roots / a blob)
var _right_leg: Node3D
var _left_knee: Node3D
var _right_knee: Node3D
var _left_arm: Node3D          # arms, leaf arms, front legs, pedipalps, tendrils: whatever it raises to strike
var _right_arm: Node3D
var _fore_knees: Array[Node3D] = []   # the front legs' knees (four-legged kinds)
var _limbs: Array[Node3D] = []        # roots / the six legs: pivots animated in _animate_limbs
var _limb_phase: Array[float] = []    # ...each one a different way along the stride
var _petals: Array[Node3D] = []       # Natchee's petals: they flare when it strikes
var _eye: Node3D                      # a single big eye (Natchee): it widens when it sees you
var _body: Node3D                     # the blob: squashes and stretches as it moves
var _jaw: Node3D

## Kinds with a real animated model: an AnimationPlayer instead of shape-limbs. Made in Meshy,
## rigged + animated in Mixamo, packed by tools/build_monster_model.py. If a file is missing,
## that kind falls back to its old shape-built body.
const MODELS := {
	Kind.TALL_ONE: "res://models/banbo.glb",
	Kind.GIANT: "res://models/jumbo.glb",
	Kind.HOUND: "res://models/howler.glb",
	Kind.BIRD: "res://models/opi.glb",
}
## A move a model doesn't have is played with one it does (Howler came from Meshy with no bite
## or howl): [stand-in, playback speed].
const CLIP_STAND_INS := {
	"idle": ["walk", 0.15],
	"attack": ["run", 1.6],
	"scream": ["idle", 1.0],
	"bite": ["attack", 1.0],
}
## How fast the walk / run cycles cover ground at speed 1, in body-heights per second
## (measured from the planted foot) - the game's speed divided by this sets the playback speed.
const MODEL_WALK_PACE := 0.61
const MODEL_RUN_PACE := 1.05
## Kinds whose clips cover ground at another pace (Howler's long dog legs): [walk, run].
const MODEL_PACES := {
	Kind.HOUND: [0.82, 1.9],
}
## The attack clip: the arms start going up at _attack_raise and slam down at _attack_slam (seconds
## into the clip). Measured from the hands when the model loads, so any Mixamo attack works.
var _attack_raise := 0.6
var _attack_slam := 1.65
var _model: Node3D
var _model_anim: AnimationPlayer
var _model_face: Node3D          # follows the head bone (the jump scare camera looks at it)
var _anim_now := ""
var _model_runs := true          # false if its run clip leaps about (then it chases with a fast walk)
var _last_attack := Attack.NONE
var _scaring := 0.0              # seconds left of the jump scare: it holds still and performs
var _scare_cam := Vector3.ZERO   # where the camera sits for the jump scare
var _audio: AudioStreamPlayer3D

# per-kind looks/sounds
var _gait := Gait.LEGS
var _height := 3.3
var _leg_h := 1.3
var _step_len := 1.4       # metres one foot travels per step (sets how fast the legs go)
var _swing_amp := 0.55     # radians the hips swing at full speed
var _knee_amp := 0.9       # how much the knee bends when a leg swings forward
var _arm_swing := 0.6      # arms swing this much of the leg swing
var _arm_hang := 0.1       # where the arms rest (radians on x) when it's just wandering
var _arm_reach := -0.5     # ...and when it's hunting you (arms reach forward)
var _arm_splay := 0.0      # arms held out to the sides this much (leaf arms, tendrils)
var _idle_range := Vector2(1.5, 4.5)   # seconds it stands still between wanders (a plant: much longer)
var _step_sound := "thud"
var _voice_sound := "giggle"
var _attack_sound := "snarl"
var _step_db := 0.0

# the NORMAL numbers from _apply_kind, so difficulty changes scale from here and never compound
var _base_wander_speed := 0.0
var _base_chase_speed := 0.0
var _base_see_distance := 0.0
var _base_hear_distance := 0.0
var _base_windup_time := 0.0
var _base_commit_before := 0.0
var _base_recover_time := 0.0
var _base_lose_after := 0.0
var _base_search_time := 0.0
var _base_spawn_grace := 0.0
var _base_hide_catch_range := 0.0
var _base_check_cupboard_range := 0.0
var _fit_scale := 1.0   # _visual.scale after fitting the normal-size model under a 2.8 m ceiling


func _ready() -> void:
	add_to_group("monster")
	_apply_kind()
	_base_wander_speed = wander_speed
	_base_chase_speed = chase_speed
	_base_see_distance = see_distance
	_base_hear_distance = hear_distance
	_base_windup_time = windup_time
	_base_commit_before = commit_before
	_base_recover_time = recover_time
	_base_lose_after = lose_after
	_base_search_time = search_time
	_base_spawn_grace = spawn_grace
	_base_hide_catch_range = hide_catch_range
	_base_check_cupboard_range = check_cupboard_range
	_level = get_parent()
	while _level and not _level.has_method("find_path"):
		_level = _level.get_parent()
	_apply_difficulty()
	Settings.changed.connect(_apply_difficulty)
	_grace = spawn_grace
	_home = global_position
	_target = _home
	if _level and _level.has_method("room_at"):
		_room = _level.room_at(_home)
	_build()
	_add_collision()
	# a bigger creature reaches further
	var reach := 1.0 + (_visual.scale.y / _fit_scale - 1.0) * 0.6
	strike_range *= reach
	lunge *= reach
	swing_width *= reach
	_audio = AudioStreamPlayer3D.new()
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 4
	_audio.stream = poly
	_audio.unit_size = 5.0
	_audio.max_distance = 45.0
	_audio.autoplay = true
	_audio.position.y = 1.0
	add_child(_audio)


## The difficulty picked on the title screen scales the numbers from _apply_kind (see Settings.TUNING).
func _apply_difficulty() -> void:
	var t: Dictionary = Settings.monster_tuning()
	var hunt: float = _level.hunt if _level and "hunt" in _level else 1.0   # later chapters hunt harder
	var old_grace := spawn_grace
	wander_speed = _base_wander_speed * t["speed"]
	chase_speed = _base_chase_speed * t["speed"] * (1.0 + (hunt - 1.0) * 0.25)
	see_distance = _base_see_distance * t["sight"] * hunt
	hear_distance = _base_hear_distance * t["sight"] * hunt
	windup_time = _base_windup_time * t["windup"]
	commit_before = _base_commit_before * t["windup"]
	recover_time = _base_recover_time * t["recover"]
	lose_after = _base_lose_after * t["persist"] * hunt
	search_time = _base_search_time * t["persist"] * hunt
	spawn_grace = _base_spawn_grace * t["grace"]
	hide_catch_range = _base_hide_catch_range * t["sight"]
	check_cupboard_range = _base_check_cupboard_range * t["peek"]
	if _grace > 0.0 and old_grace > 0.0:
		_grace = _grace / old_grace * spawn_grace


func _apply_kind() -> void:
	match kind:
		Kind.TALL_ONE:
			kind_name = "Banbo"
			color = Color("2a9aa8")
			_height = 3.4
			wander_speed = 2.0
			chase_speed = 4.8
			see_distance = 9.0
			_step_len = 1.5
			_swing_amp = 0.55
			_knee_amp = 0.9
			_arm_swing = 0.6
			_step_sound = "thud"
			_voice_sound = "giggle"
			_attack_sound = "snarl"
		Kind.GIANT:
			kind_name = "Jumbo"
			color = Color("3aa040")
			_height = 2.9
			wander_speed = 1.4
			chase_speed = 4.0
			accel = 9.0
			turn_rate = 3.5
			see_distance = 8.0
			see_angle = 110.0
			hear_distance = 4.0
			lose_after = 2.5
			search_time = 5.0
			strike_range = 3.6
			windup_time = 0.7
			strike_time = 0.22
			recover_time = 1.2
			lunge = 2.2
			track_rate = 3.0
			commit_before = 0.15
			swing_width = 1.5
			_step_len = 1.3
			_swing_amp = 0.5
			_knee_amp = 0.7
			_arm_swing = 0.5
			_step_sound = "stomp"
			_voice_sound = "growl"
			_attack_sound = "growl"
			_step_db = 4.0
		Kind.BIRD:
			kind_name = "Opi"
			color = Color("e8c53a")
			_height = 3.2
			wander_speed = 2.4
			chase_speed = 5.2
			turn_rate = 6.0
			see_distance = 9.0
			see_angle = 120.0
			hear_distance = 2.5
			lose_after = 1.5
			search_time = 3.0
			strike_range = 2.4
			windup_time = 0.4
			strike_time = 0.14
			recover_time = 0.7
			lunge = 1.2
			track_rate = 5.0
			commit_before = 0.1
			swing_width = 0.9
			_step_len = 1.3
			_swing_amp = 0.5
			_knee_amp = 0.0
			_arm_swing = 0.2
			_step_sound = "clack"
			_voice_sound = "caw"
			_attack_sound = "caw"
			_step_db = -3.0
			_arm_hang = 0.6   # folded wings
			_arm_reach = 0.6
		Kind.PLANT:
			# Natchee. A flower shouldn't be able to walk - so it doesn't: it sits rooted for a long
			# time, swaying, and its one eye sees very wide and very far. Then it drags itself at
			# you on its roots, faster than looks possible, and whips you with its leaves.
			kind_name = "Natchee"
			color = Color("e8c31c")
			_gait = Gait.ROOTS
			_height = 3.2
			wander_speed = 1.1
			chase_speed = 4.5
			accel = 8.0          # heavy, drags
			turn_rate = 3.0
			see_distance = 10.0  # one enormous eye
			see_angle = 150.0
			hear_distance = 4.0  # its roots feel you walking
			lose_after = 2.0
			search_time = 5.0
			strike_range = 3.0
			windup_time = 0.55
			strike_time = 0.2
			recover_time = 1.0
			lunge = 1.6
			track_rate = 3.5
			commit_before = 0.12
			swing_width = 1.3    # two big leaves
			_step_len = 0.8      # lots of little root-pulls
			_idle_range = Vector2(4.0, 9.0)   # rooted: it stands still a long time, swaying
			_arm_hang = 0.2
			_arm_reach = -0.6
			_arm_splay = 0.9
			_step_sound = "rustle"
			_voice_sound = "hiss"
			_attack_sound = "hiss"
			_step_db = -3.0
		Kind.HOUND:
			# Howler. Low and quick on four legs, the best ears in the school. Rears up on its
			# hind legs before it pounces.
			kind_name = "Howler"
			color = Color("4a3a30")
			_gait = Gait.QUAD
			_height = 1.7
			wander_speed = 2.2
			chase_speed = 5.4    # the fastest of them (you run at 7)
			accel = 18.0
			turn_rate = 6.5
			see_distance = 8.0
			see_angle = 90.0     # eyes point forward...
			hear_distance = 6.0  # ...but those ears
			lose_after = 2.5
			search_time = 5.0    # sniffs about
			strike_range = 2.6
			windup_time = 0.45
			strike_time = 0.16
			recover_time = 0.9
			lunge = 2.0          # the pounce
			track_rate = 5.0
			commit_before = 0.1
			swing_width = 0.9
			_step_len = 1.1
			_swing_amp = 0.6
			_knee_amp = 0.6
			_arm_swing = 1.0     # front legs swing as far as the back ones (a trot)
			_arm_hang = 0.0
			_arm_reach = 0.0
			_step_sound = "pad"
			_voice_sound = "howl"
			_attack_sound = "snarl"
			_step_db = -2.0
		Kind.SPIDER:
			# Skitter. Wide and low, six legs, eyes all round its head so there's almost no
			# sneaking past. Darts. Rears up on its back legs to strike.
			kind_name = "Skitter"
			color = Color("2a2230")
			_gait = Gait.MANY_LEGS
			_height = 1.5
			wander_speed = 1.6
			chase_speed = 5.0
			accel = 20.0
			turn_rate = 7.0
			see_distance = 7.0
			see_angle = 200.0
			hear_distance = 5.0
			lose_after = 1.5
			search_time = 4.0
			strike_range = 2.6
			windup_time = 0.45
			strike_time = 0.15
			recover_time = 0.8
			lunge = 1.8
			track_rate = 5.0
			commit_before = 0.1
			swing_width = 1.2
			_step_len = 0.7
			_arm_hang = 0.3
			_arm_reach = -0.3
			_arm_splay = 0.5
			_step_sound = "clack"
			_voice_sound = "chitter"
			_attack_sound = "chitter"
			_step_db = -4.0
		Kind.BLOB:
			# Gloop. What was left in the tanks. Slow, but it sees out of every side of itself
			# and it does not give up. Its tendrils come down like wet ropes.
			kind_name = "Gloop"
			color = Color("5ad040")
			_gait = Gait.SLIDE
			_height = 1.9
			wander_speed = 1.0
			chase_speed = 3.8    # the slowest...
			accel = 6.0
			turn_rate = 3.0
			see_distance = 8.0
			see_angle = 360.0    # ...but eyes all over
			hear_distance = 3.0
			lose_after = 3.0     # and it keeps coming
			search_time = 6.0
			strike_range = 3.2
			windup_time = 0.7
			strike_time = 0.22
			recover_time = 1.3
			lunge = 2.4
			track_rate = 3.0
			commit_before = 0.15
			swing_width = 1.6
			_step_len = 1.6
			_arm_hang = 0.1
			_arm_reach = -0.7
			_arm_splay = 0.6
			_step_sound = "squelch"
			_voice_sound = "gurgle"
			_attack_sound = "gurgle"
			_step_db = 2.0


func _add_collision() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	var s := _visual.scale.y / _fit_scale   # how much bigger than the normal, ceiling-fitted model
	var radius := 0.45
	if kind == Kind.GIANT or kind == Kind.BLOB or kind == Kind.SPIDER:
		radius = 0.8
	capsule.radius = radius * s
	capsule.height = 2.2 * s
	shape.shape = capsule
	shape.position.y = 1.1 * s
	add_child(shape)


# ---------------------------------------------------------------------------
# Brain
# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_time += delta
	if _scaring > 0.0:
		_scaring -= delta
		velocity = Vector3.ZERO
		return
	_cooldown = max(_cooldown - delta, 0.0)
	_grace = max(_grace - delta, 0.0)
	_repath_in -= delta
	if not is_on_floor():
		velocity.y -= gravity * delta

	var player := _find_player()
	var hidden := player != null and _is_hidden(player)
	# climbing in while it's mid-swing at you counts as being watched, however far the lunge carries
	if hidden and not _was_hidden and (_was_seeing or attack != Attack.NONE) and _flat_distance(player.global_position) < hide_catch_range:
		_busted = true
	if not hidden:
		_busted = false
	_was_hidden = hidden
	if attack != Attack.NONE:
		_attack_step(delta, player)
		move_and_slide()
		_animate(delta)
		return

	var awake := _grace <= 0.0
	var sees := awake and player != null and _can_see(player)
	_was_seeing = sees
	var hears := awake and player != null and not sees and _can_hear(player)

	if not _in_my_room(global_position) and _in_my_room(_home):
		# somehow shoved out of its room: forget you and go home
		sees = false
		hears = false
		_hunt_timer = 0.0
		_search_timer = 0.0
		_check = {}
		_peek_timer = 0.0
		_target = _home
		_repath_in = minf(_repath_in, 0.0)

	if sees:
		_idle_for = 0.0
		_target = player.global_position
		_last_seen = _target
		_check = {}
		_checked = Vector2i(-1, -1)
		_peek_timer = 0.0
		_hunt_timer = lose_after
		_search_timer = search_time
		if not chasing:
			Game.player_spotted(self)
			_say(6.0)
			_repath_in = 0.0
		chasing = true
	elif hears and not chasing:
		# something moved over there... go and look
		_idle_for = 0.0
		_target = player.global_position
		_retarget_in = 3.0
		_repath_in = 0.0
	elif _hunt_timer > 0.0:
		# lost you - run to where you were
		_hunt_timer -= delta
		if _flat_distance(_target) < 1.0:
			_hunt_timer = 0.0
		if _hunt_timer <= 0.0:
			_consider_cupboard()
	elif chasing and _peek_timer > 0.0:
		# standing at the cupboard doors, looking in...
		_peek_timer -= delta
		_target = global_position
		var inside: Vector3 = _check["inside"]
		var to_doors := inside - global_position
		_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(to_doors.x, to_doors.z), turn_rate * delta)
		if _peek_timer <= 0.0:
			if player and _level.cupboard_at(player.global_position) == _check["cell"]:
				_busted = true
				_target = player.global_position
				_last_seen = _target
				_hunt_timer = lose_after
				_search_timer = search_time
				_say(6.0)
				Game.player_found(self)
			else:
				_say(-2.0)
				_retarget_in = 0.0
			_check = {}
	elif chasing and not _check.is_empty():
		# on its way to a cupboard you might have slipped into
		_retarget_in -= delta
		_target = _check["front"]
		if _flat_distance(_target) < 0.9:
			_peek_timer = maxf(peek_time, 0.05)
			_play(_step_sound, _step_db + 2.0, 0.7)
			if _level.has_method("fling_cupboard"):
				_level.fling_cupboard(_check["cell"])
		elif _retarget_in <= 0.0:
			_check = {}   # couldn't get there: never mind
	elif chasing and _search_timer > 0.0:
		# ...and poke around nearby for a while
		_search_timer -= delta
		if _flat_distance(_target) < 1.0 or _retarget_in <= 0.0:
			_pick_search_target()
		_retarget_in -= delta
	else:
		if chasing:
			Game.say("...%s lost you.  It won't leave its room." % kind_name, 2.0)
		chasing = false
		_retarget_in -= delta
		if _idle_for > 0.0:
			# got where it was going: stand a while and look slowly left and right
			_idle_for -= delta
			_visual.rotation.y += sin(_time * 0.9) * delta * 0.7
			if _idle_for <= 0.0:
				_pick_wander_target()
		elif _retarget_in <= 0.0:
			_pick_wander_target()
		elif _flat_distance(_target) < 0.6:
			_idle_for = randf_range(_idle_range.x, _idle_range.y)
			_target = global_position

	var speed := chase_speed if chasing else wander_speed
	var direct := sees or _flat_distance(_target) < 2.5
	var step := _next_waypoint(direct)
	var to_step := step - global_position
	to_step.y = 0.0
	var moving := to_step.length() > 0.25
	var facing := _facing()
	if moving:
		var dir := to_step.normalized()
		_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(dir.x, dir.z), turn_rate * delta)
		# it has to turn its body before it can get going: no sprinting sideways
		var aligned := clampf(facing.dot(dir), 0.0, 1.0)
		var want := dir * speed * lerpf(0.3, 1.0, aligned)
		velocity.x = move_toward(velocity.x, want.x, accel * delta)
		velocity.z = move_toward(velocity.z, want.z, accel * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, accel * delta)
		velocity.z = move_toward(velocity.z, 0.0, accel * delta)

	move_and_slide()
	_animate(delta)

	if moving and is_on_wall() and _repath_in > 0.1:
		_repath_in = 0.1   # bumped into something: think again

	# voice: mutters now and then, more when hunting
	_voice_in -= delta * (2.5 if chasing else 1.0)
	if _voice_in <= 0.0:
		_say(0.0)

	# close enough and in front of it: wind up for a swing
	if player and chasing and _cooldown <= 0.0 and _in_my_room(player.global_position) and (not hidden or _busted):
		var to_player := player.global_position - global_position
		to_player.y = 0.0
		if to_player.length() < strike_range and facing.dot(to_player.normalized()) > 0.3:
			_start_attack()


# ---------------------------------------------------------------------------
# The swing: WINDUP (arms up, roar - your warning) -> STRIKE (slams down + lunges) -> RECOVER (stuck)
# ---------------------------------------------------------------------------
func _start_attack() -> void:
	attack = Attack.WINDUP
	_attack_timer = windup_time
	_strike_dir = _facing()
	velocity.x = 0.0
	velocity.z = 0.0
	_play(_attack_sound, 4.0, randf_range(0.8, 0.9))
	_voice_in = randf_range(4.0, 8.0)


func _attack_step(delta: float, player: Node3D) -> void:
	_attack_timer -= delta
	match attack:
		Attack.WINDUP:
			# it turns to face you right up to the commit point - after that the lane is fixed
			if player and _attack_timer > commit_before:
				var to_player := player.global_position - global_position
				to_player.y = 0.0
				if to_player.length() > 0.1:
					var want := atan2(to_player.x, to_player.z)
					var diff := wrapf(want - _visual.rotation.y, -PI, PI)
					_visual.rotation.y += clampf(diff, -track_rate * delta, track_rate * delta)
			velocity.x = move_toward(velocity.x, 0.0, accel * delta)
			velocity.z = move_toward(velocity.z, 0.0, accel * delta)
			if _attack_timer <= 0.0:
				attack = Attack.STRIKE
				_attack_timer = strike_time
				_strike_dir = _facing()
				_strike_from = global_position
				_play("whoosh", 2.0, randf_range(0.9, 1.1))
				# throw itself forward - unless that would take it out of its room
				var ahead := global_position + _strike_dir * (lunge + 0.5)
				var lunge_speed := lunge / maxf(strike_time, 0.01)
				if _in_my_room(ahead) and (_level == null or _level.is_walkable(ahead)):
					velocity.x = _strike_dir.x * lunge_speed
					velocity.z = _strike_dir.z * lunge_speed
		Attack.STRIKE:
			if _attack_timer <= 0.0:
				velocity.x = 0.0
				velocity.z = 0.0
				_land_strike(player)
		Attack.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, accel * delta)
			velocity.z = move_toward(velocity.z, 0.0, accel * delta)
			if _attack_timer <= 0.0:
				attack = Attack.NONE
				_cooldown = maxf(_cooldown, 0.3)
				_repath_in = 0.0


## The arms come down: did they land on you?
func _land_strike(player: Node3D) -> void:
	attack = Attack.RECOVER
	_attack_timer = recover_time
	var engaged := player != null and _in_my_room(player.global_position)
	if engaged and _in_strike_zone(player.global_position) and (_busted or not _is_hidden(player)):
		_play("stomp", 6.0, 0.7)
		_catch(player)
		return
	_play("stomp", 3.0, randf_range(0.8, 0.95))
	if engaged:
		Game.player_missed(self)   # no jolt if you're already out the door or off in the drone


## Is this spot under the swing? The arms sweep a straight lane: from where it stood when the
## swing began, `lunge + strike_range` metres along `_strike_dir`, `swing_width` to either side.
func _in_strike_zone(pos: Vector3) -> bool:
	var to_pos := pos - _strike_from
	to_pos.y = 0.0
	if to_pos.length() < 0.8:
		return true   # right under it: no dodging that
	var along := to_pos.dot(_strike_dir)
	if along < 0.0 or along > lunge + strike_range:
		return false
	var side := (to_pos - _strike_dir * along).length()
	return side <= swing_width


## Which way its body is pointing (flat).
func _facing() -> Vector3:
	return Vector3(sin(_visual.rotation.y), 0.0, cos(_visual.rotation.y))


## Where to walk right now: straight at the target, or along the grid path around the walls.
func _next_waypoint(direct: bool) -> Vector3:
	if direct or _level == null:
		_path = PackedVector3Array()
		return _target
	if _repath_in <= 0.0 or _path.is_empty():
		_repath_in = 0.35
		_path = _level.find_path(global_position, _target)
		_path_index = 0
		# skip the tile we're standing on
		if _path.size() > 1 and _flat_distance(_path[0]) < 1.2:
			_path_index = 1
	while _path_index < _path.size() - 1 and _flat_distance(_path[_path_index]) < 0.8:
		_path_index += 1
	if _path.is_empty():
		return _target
	if _path_index >= _path.size() - 1:
		return _target
	return _path[_path_index]


## Walk cycle driven by how fast it is REALLY moving (after bumping into things), so the feet
## never slide: one step every _step_len metres. Hips swing, the knee bends as a leg comes
## forward, the body sinks as the legs spread (so the standing foot stays planted), sways to
## the standing side, and leans into a run. Attacks take the arms (and the legs) over.
func _animate(delta: float) -> void:
	if _model_anim:
		_animate_model(delta)
		return
	var v := get_real_velocity()
	var ground_speed := Vector2(v.x, v.z).length()
	var walking := ground_speed > 0.3 and attack == Attack.NONE
	var swing := 0.0
	var l_knee := 0.0
	var r_knee := 0.0
	if walking:
		_stride_phase += delta * ground_speed / _step_len * PI
		var amp := _swing_amp * lerpf(0.7, 1.1, clampf(ground_speed / chase_speed, 0.0, 1.0))
		swing = sin(_stride_phase) * amp
		l_knee = maxf(0.0, -cos(_stride_phase)) * _knee_amp
		r_knee = maxf(0.0, cos(_stride_phase)) * _knee_amp
		var step_index := int(floor(_stride_phase / PI))
		if step_index != _last_step:
			_last_step = step_index
			_footstep()

	# where the arms/legs/body want to be while attacking
	var pose_target := 0.0
	var lean_target := (0.22 if chasing else 0.06) if walking else 0.0
	var pose_rate := 4.0
	match attack:
		Attack.WINDUP:
			pose_target = 1.0
			_arm_target = -2.8      # both arms high over its head, leaning back
			lean_target = -0.3
			pose_rate = 3.0 / maxf(windup_time, 0.05)
		Attack.STRIKE:
			pose_target = 1.0
			_arm_target = -1.05     # slammed down and forward
			lean_target = 0.5
			pose_rate = 40.0
		Attack.RECOVER:
			pose_target = 1.0
			_arm_target = -0.35     # hanging, spent
			lean_target = 0.4
			pose_rate = 3.0
	_arm_pose = move_toward(_arm_pose, pose_target, pose_rate * delta)
	_lean = lerpf(_lean, lean_target, minf(1.0, (25.0 if attack == Attack.STRIKE else 6.0) * delta))

	var settle := 1.0 if walking else minf(1.0, 8.0 * delta)
	var stride_on := 1.0 if walking else 0.0

	# legs (kinds that have them)
	if _left_leg:
		var l_leg := lerpf(swing, -0.35, _arm_pose)          # braced stance while attacking
		var r_leg := lerpf(-swing, 0.25, _arm_pose)
		_left_leg.rotation.x = lerpf(_left_leg.rotation.x, l_leg, settle)
		_right_leg.rotation.x = lerpf(_right_leg.rotation.x, r_leg, settle)
		if _left_knee:
			_left_knee.rotation.x = lerpf(_left_knee.rotation.x, lerpf(l_knee, 0.35, _arm_pose), settle)
			_right_knee.rotation.x = lerpf(_right_knee.rotation.x, lerpf(r_knee, 0.35, _arm_pose), settle)
		if _fore_knees.size() == 2:   # front legs: the opposite knee bends (diagonal pairs move together)
			_fore_knees[0].rotation.x = lerpf(_fore_knees[0].rotation.x, lerpf(r_knee, 0.35, _arm_pose), settle)
			_fore_knees[1].rotation.x = lerpf(_fore_knees[1].rotation.x, lerpf(l_knee, 0.35, _arm_pose), settle)

	# body: lean into the run / the swing, and move the way its gait moves
	var sink := -0.12 * _arm_pose
	var sway := sin(_stride_phase) * 0.06 * stride_on
	match _gait:
		Gait.LEGS, Gait.QUAD:
			# sink with the stride so the standing foot stays planted, sway to the standing leg
			sink -= _leg_h * (1.0 - cos(swing))
		Gait.ROOTS:
			# heaves up as the roots pull, rolls heavily side to side, sways in the breeze when still
			sink += absf(sin(_stride_phase)) * 0.12 * stride_on
			sway = sin(_stride_phase) * 0.12 * stride_on + sin(_time * 1.3) * 0.04 * (1.0 - stride_on)
		Gait.MANY_LEGS:
			sink += absf(sin(_stride_phase * 2.0)) * 0.04 * stride_on
			sway = sin(_stride_phase) * 0.03 * stride_on
		Gait.SLIDE:
			# a heap that flows: it squashes as it lands and stretches as it reaches
			var squash := sin(_stride_phase * 2.0) * 0.1 * stride_on + sin(_time * 2.1) * 0.03
			if _body:
				_body.scale = Vector3(1.0 + squash * 0.6, 1.0 - squash, 1.0 + squash * 0.6)
			sway = sin(_stride_phase) * 0.04 * stride_on
	_visual.position.y = lerpf(_visual.position.y, sink, settle)
	_visual.rotation.z = lerpf(_visual.rotation.z, sway, settle)
	_visual.rotation.x = _lean + sin(_stride_phase * 2.0) * 0.02 * stride_on
	_animate_limbs(delta, walking, settle)

	# arms: counter-swing the legs, reach forward when hunting; the attack pose overrides
	var hang := _arm_reach if chasing else _arm_hang
	var l_arm := lerpf(-swing * _arm_swing + hang, _arm_target, _arm_pose)
	var r_arm := lerpf(swing * _arm_swing + hang, _arm_target, _arm_pose)
	var arm_settle := 1.0 if (walking or attack != Attack.NONE) else minf(1.0, 8.0 * delta)
	_left_arm.rotation.x = lerpf(_left_arm.rotation.x, l_arm, arm_settle)
	_right_arm.rotation.x = lerpf(_right_arm.rotation.x, r_arm, arm_settle)
	_left_arm.rotation.z = -_arm_splay + 0.35 * _arm_pose     # hands apart when raised
	_right_arm.rotation.z = _arm_splay - 0.35 * _arm_pose

	# petals flare and the eye goes wide as it winds up (Natchee)
	var flare := 1.0 + 0.35 * _arm_pose + (0.06 * sin(_time * 9.0) if chasing else 0.03 * sin(_time * 1.1))
	for petal in _petals:
		petal.scale = petal.get_meta("rest", Vector3.ONE) * flare
	if _eye:
		var wide := 1.0 + (0.3 if chasing else 0.0) + 0.25 * _arm_pose
		_eye.scale = Vector3(wide, wide * (0.55 if not chasing and sin(_time * 0.6) > 0.97 else 1.0), 1.0)   # ...and blinks now and then

	# breathing, twitching head, working jaw; it looks up as it winds up and down as it slams
	_head.rotation.z = sin(_time * 1.7) * 0.08 + (sin(_time * 23.0) * 0.06 if chasing else 0.0)
	_head.rotation.x = -0.1 + sin(_time * 0.9) * 0.05 + (0.15 if chasing else 0.0) + _lean * 0.6
	if _jaw:
		var open := (0.25 + sin(_time * 14.0) * 0.2) if chasing else absf(sin(_time * 0.7)) * 0.08
		_jaw.rotation.x = maxf(open, 0.5 * _arm_pose)


## Roots and the six legs: every limb goes round the same stride, each a different way along it.
##   ROOTS      a root lifts (rotation.x back towards the trunk), reaches, plants, and drags -
##              like a hand crawling. When it's rooted they only twitch.
##   MANY_LEGS  legs swing forward and back (around y) and lift (around z) in two sets of three.
func _animate_limbs(delta: float, walking: bool, settle: float) -> void:
	if _limbs.is_empty():
		return
	var stride_on := 1.0 if walking else 0.0
	for i in _limbs.size():
		var limb := _limbs[i]
		var ph := _stride_phase + _limb_phase[i]
		var rest_x: float = limb.get_meta("rest_x", 0.0)
		var side: float = limb.get_meta("side", 1.0)
		match _gait:
			Gait.ROOTS:
				var lift := maxf(0.0, sin(ph)) * 0.45 * stride_on
				var reach := cos(ph) * 0.25 * stride_on
				var twitch := sin(_time * 2.3 + i * 1.7) * 0.04 * (1.0 - stride_on)
				# raising a leaf arm to strike: the roots dig in and spread
				var dig := 0.25 * _arm_pose
				limb.rotation.x = lerpf(limb.rotation.x, rest_x - lift + reach + twitch + dig, settle)
			Gait.MANY_LEGS:
				var swing_y := sin(ph) * 0.35 * stride_on * side
				var lift := maxf(0.0, cos(ph)) * 0.35 * stride_on * side
				limb.rotation.y = lerpf(limb.rotation.y, swing_y, settle)
				limb.rotation.z = lerpf(limb.rotation.z, rest_x + lift - 0.3 * _arm_pose * side, settle)
			_:
				pass


func _footstep() -> void:
	var db := _step_db + (3.0 if chasing else -4.0)
	_play(_step_sound, db, randf_range(0.92, 1.08))


func _say(extra_db: float) -> void:
	_voice_in = randf_range(7.0, 16.0)
	_play(_voice_sound, extra_db - 2.0, randf_range(0.9, 1.1))


func _play(sound: String, db: float, pitch: float) -> void:
	if _audio == null:
		return
	var pb := _audio.get_stream_playback() as AudioStreamPlaybackPolyphonic
	if pb:
		pb.play_stream(Sfx.get_sound(sound), 0.0, db, pitch)


func _catch(_player: Node3D) -> void:
	_cooldown = 6.0
	chasing = false
	_hunt_timer = 0.0
	_search_timer = 0.0
	_check = {}
	_peek_timer = 0.0
	_say(8.0)
	Game.player_caught(self)
	_target = _home
	_retarget_in = 3.0


func _find_player() -> Node3D:
	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return null
	var p: Node3D = players[0]
	# don't chase the robot while it's parked and you're flying the drone
	if "active" in p and not p.active:
		return null
	return p


## Is this spot inside the room it belongs to? (Doorways count as outside.)
func _in_my_room(pos: Vector3) -> bool:
	if _room < 0 or _level == null:
		return true
	return _level.room_at(pos) == _room


func _can_see(player: Node3D) -> bool:
	if not _in_my_room(player.global_position):
		return false
	var to_player := player.global_position - global_position
	var dist := to_player.length()
	if dist > see_distance:
		return false
	# tucked in a cupboard: invisible, unless it watched you climb in
	if _is_hidden(player) and not _busted:
		return false
	# only in front of it (unless it's already hunting you - then it keeps you in the corner of its eye)
	if not chasing and dist > 2.0:
		var forward := Vector3(sin(_visual.rotation.y), 0.0, cos(_visual.rotation.y))
		var flat := Vector3(to_player.x, 0.0, to_player.z).normalized()
		if forward.dot(flat) < cos(deg_to_rad(see_angle / 2.0)):
			return false
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 1.0
	var to := player.global_position + Vector3.UP * 0.8
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid(), player.get_rid()]
	var hit := space.intersect_ray(query)
	return hit.is_empty()


func _can_hear(player: Node3D) -> bool:
	if not _in_my_room(player.global_position) or _is_hidden(player):
		return false
	if global_position.distance_to(player.global_position) > hear_distance:
		return false
	var v: Vector3 = player.velocity if "velocity" in player else Vector3.ZERO
	return Vector2(v.x, v.z).length() > 2.0


func _is_hidden(player: Node3D) -> bool:
	return _level != null and _level.has_method("is_hidden") and _level.is_hidden(player.global_position)


func _flat_distance(to: Vector3) -> float:
	return Vector2(to.x - global_position.x, to.z - global_position.z).length()


func _pick_wander_target() -> void:
	for _try in 8:
		var angle := randf() * TAU
		var dist := randf_range(2.0, wander_radius)
		var candidate := _home + Vector3(cos(angle), 0.0, sin(angle)) * dist
		if _level == null or (_level.is_walkable(candidate) and _in_my_room(candidate)):
			_target = candidate
			break
	_retarget_in = randf_range(2.0, 5.0)
	_repath_in = 0.0


## Lost you close to a cupboard (and didn't already watch you climb in)? Go and have a look.
func _consider_cupboard() -> void:
	if _busted or _level == null or not _level.has_method("nearest_cupboard") or check_cupboard_range <= 0.0:
		return
	var c: Dictionary = _level.nearest_cupboard(_last_seen, check_cupboard_range, _in_my_room)
	if c.is_empty() or c["cell"] == _checked:
		return
	_check = c
	_checked = c["cell"]
	_retarget_in = 8.0   # how long it will spend trying to get to the doors
	_repath_in = 0.0


func _pick_search_target() -> void:
	for _try in 8:
		var candidate := _target + Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(-5.0, 5.0))
		if _level == null or (_level.is_walkable(candidate) and _in_my_room(candidate)):
			_target = candidate
			break
	_retarget_in = randf_range(1.5, 3.0)
	_repath_in = 0.0


# ---------------------------------------------------------------------------
# Building the monsters
# ---------------------------------------------------------------------------
func _build() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	if MODELS.has(kind) and ResourceLoader.exists(MODELS[kind]):
		_build_model(MODELS[kind])
		_fit_under_ceiling()
		_grow()
		return
	match kind:
		Kind.GIANT:
			_build_giant()
		Kind.BIRD:
			_build_bird()
		Kind.PLANT:
			_build_plant()
		Kind.HOUND:
			_build_hound()
		Kind.SPIDER:
			_build_spider()
		Kind.BLOB:
			_build_blob()
		_:
			_build_tall_one()
	_fit_under_ceiling()
	_grow()


## Shrink the whole model (keeping its proportions) so its highest point stays below the ceiling.
func _fit_under_ceiling() -> void:
	var top := model_top()
	if top > MAX_TOP:
		_visual.scale = Vector3.ONE * (MAX_TOP / top)
	_fit_scale = _visual.scale.y


## Later chapters: bigger. Indoors the room's ceiling (wall_height) is still the limit;
## outdoors (the playground) it isn't.
func _grow() -> void:
	if is_equal_approx(size, 1.0):
		return
	var scale_factor := size
	if _level and "outdoors" in _level and not _level.outdoors:
		var ceiling: float = _level.wall_height - 0.3 if "wall_height" in _level else MAX_TOP
		var top := model_top()
		if top * size > ceiling:
			scale_factor = maxf(ceiling / top, 1.0)
	_visual.scale *= scale_factor


## Highest point of the model, in metres above its feet.
func model_top() -> float:
	if _model:
		return _height * _visual.scale.y   # a skinned mesh's box is the rest pose, so trust the fitted height
	var top := 0.0
	var to_visual := _visual.global_transform.affine_inverse()
	for node in _visual.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var xform := to_visual * mesh.global_transform
		var aabb := mesh.get_aabb()
		for i in 8:
			top = maxf(top, (xform * aabb.get_endpoint(i)).y * _visual.scale.y)
	return top


## Tall, thin, teal. Huge oval head, enormous white eyes, a grin too wide for its face,
## a red bow tie. Long arms, four-fingered hands.
func _build_tall_one() -> void:
	var leg_h := _height * 0.40
	var head_h := 1.15
	var body_h := _height - leg_h - head_h * 0.7
	var belly := color.lightened(0.25)

	var body := _capsule(0.36, body_h, color)
	body.position.y = leg_h + body_h / 2.0
	body.scale = Vector3(1.0, 1.0, 0.8)
	_visual.add_child(body)
	var tummy := _sphere(0.3, belly)
	tummy.scale = Vector3(0.9, 1.5, 0.5)
	tummy.position = Vector3(0, leg_h + body_h * 0.45, 0.22)
	_visual.add_child(tummy)
	# grime
	for i in 4:
		var spot := _sphere(0.09, color.darkened(0.45))
		spot.scale = Vector3(1.4, 0.7, 0.4)
		spot.position = Vector3(sin(i * 2.1) * 0.25, leg_h + body_h * (0.25 + i * 0.18), 0.28)
		_visual.add_child(spot)

	# red bow tie at the neck
	var neck_y := leg_h + body_h - 0.05
	var knot := _sphere(0.08, Color("c81e1e"))
	knot.position = Vector3(0, neck_y, 0.3)
	_visual.add_child(knot)
	for side in [-1.0, 1.0]:
		var wing := _box(Vector3(0.28, 0.16, 0.06), Color("c81e1e"))
		wing.position = Vector3(side * 0.18, neck_y, 0.3)
		wing.rotation.z = side * 0.25
		_visual.add_child(wing)

	# head: tall oval, leaning towards you
	_head = Node3D.new()
	_head.position.y = neck_y + 0.15
	_visual.add_child(_head)
	var skull := _sphere(0.5, color)
	skull.scale = Vector3(0.95, head_h / 1.0, 0.9)
	skull.position.y = head_h * 0.45
	_head.add_child(skull)
	var face := _sphere(0.4, belly)
	face.scale = Vector3(0.9, 1.0, 0.5)
	face.position = Vector3(0, head_h * 0.35, 0.32)
	_head.add_child(face)

	# eyes: big, white, glowing, with tiny pupils that stare
	for side in [-1.0, 1.0]:
		var eye := _sphere(0.17, Color("f4f4ff"), true, 1.6)
		eye.scale = Vector3(1.0, 1.35, 0.7)
		eye.position = Vector3(side * 0.21, head_h * 0.55, 0.42)
		_head.add_child(eye)
		var pupil := _sphere(0.055, Color("120000"))
		pupil.position = eye.position + Vector3(side * -0.02, -0.02, 0.15)
		_head.add_child(pupil)
		var brow := _box(Vector3(0.22, 0.05, 0.06), color.darkened(0.5))
		brow.position = eye.position + Vector3(0, 0.26, 0.05)
		brow.rotation.z = side * -0.35
		_head.add_child(brow)
		var light := OmniLight3D.new()
		light.light_color = Color("dfe8ff")
		light.light_energy = 0.5
		light.omni_range = 2.5
		light.position = eye.position
		_head.add_child(light)

	# the grin: a wide dark curve made of pieces, upper teeth, a moving lower jaw
	var mouth_y := head_h * 0.15
	for i in 7:
		var k := (i - 3) / 3.0
		var piece := _box(Vector3(0.14, 0.13, 0.08), Color("0a0508"))
		piece.position = Vector3(k * 0.42, mouth_y + k * k * 0.14, 0.44 - k * k * 0.08)
		piece.rotation.z = -k * 0.45
		_head.add_child(piece)
		var tooth := _box(Vector3(0.07, 0.09, 0.04), Color("e8e2d0"))
		tooth.position = piece.position + Vector3(0, 0.03, 0.03)
		_head.add_child(tooth)
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, mouth_y - 0.06, 0.3)
	_head.add_child(_jaw)
	var chin := _box(Vector3(0.7, 0.12, 0.18), color)
	chin.position = Vector3(0, -0.06, 0.1)
	_jaw.add_child(chin)
	for i in 6:
		var tooth := _box(Vector3(0.06, 0.08, 0.04), Color("e8e2d0"))
		tooth.position = Vector3((i - 2.5) * 0.11, 0.02, 0.17)
		_jaw.add_child(tooth)

	# arms with hands
	_left_arm = _make_limb(-0.46, leg_h + body_h * 0.9, body_h * 1.05, 0.08, color)
	_right_arm = _make_limb(0.46, leg_h + body_h * 0.9, body_h * 1.05, 0.08, color)
	for arm in [_left_arm, _right_arm]:
		_visual.add_child(arm)
		var side := signf(arm.position.x)
		var palm := _sphere(0.13, color.darkened(0.15))
		palm.scale = Vector3(1.0, 1.2, 0.6)
		palm.position.y = -body_h * 1.05
		arm.add_child(palm)
		for f in 4:
			var finger := _capsule(0.03, 0.26, color.darkened(0.25))
			finger.position = palm.position + Vector3(side * (f - 1.5) * 0.06, -0.2, 0.0)
			finger.rotation.x = 0.3
			arm.add_child(finger)

	# legs with knees and big flat feet
	_leg_h = leg_h
	_left_leg = _make_leg(-0.2, leg_h, 0.1, color.darkened(0.1), Vector3(0.24, 0.12, 0.45), color.darkened(0.35))
	_right_leg = _make_leg(0.2, leg_h, 0.1, color.darkened(0.1), Vector3(0.24, 0.12, 0.45), color.darkened(0.35))
	_left_knee = _left_leg.get_node("Knee")
	_right_knee = _right_leg.get_node("Knee")
	_visual.add_child(_left_leg)
	_visual.add_child(_right_leg)


## A real model (see MODELS): scaled so its head reaches _height, its own animations,
## a light on its face so you can see the skull side when it's close.
func _build_model(path: String) -> void:
	_model = (load(path) as PackedScene).instantiate()
	_visual.add_child(_model)
	_model_anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	for loop in ["idle", "walk", "run"]:
		if _model_anim.has_animation(loop):
			_model_anim.get_animation(loop).loop_mode = Animation.LOOP_LINEAR
	var skeleton: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	# skin, not plastic: the exported material comes in shiny
	for mesh_node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh_node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if mat:
				mat = mat.duplicate()
				mat.metallic = 0.0
				mat.roughness = 0.8
				mi.set_surface_override_material(i, mat)
	# measure: how high does the top of its head get in any of its moves? That height is what has
	# to fit under the ceiling (a scream or a wind-up stands up taller than the idle).
	# Mixamo skeletons have a bone at the top of the head and hands; others (Meshy's dog) don't,
	# so the top is the highest bone of all and the attack is followed by the head.
	var top_bone := skeleton.find_bone("mixamorig_HeadTop_End")
	var swing_bones: Array[int] = []
	for bone in ["mixamorig_LeftHand", "mixamorig_RightHand"]:
		if skeleton.find_bone(bone) >= 0:
			swing_bones.append(skeleton.find_bone(bone))
	var head_bone := _first_bone(skeleton, ["mixamorig_Head", "head", "Head"])
	if swing_bones.is_empty() and head_bone >= 0:
		swing_bones.append(head_bone)
	var to_model := _model.transform.affine_inverse() * _visual.global_transform.affine_inverse()
	var tops := {}
	var bottom := 0.0   # Mixamo puts the feet at 0; others are measured (lowest bone in any move)
	for clip in ["idle", "walk", "run", "attack", "scream", "bite"]:
		if not _model_anim.has_animation(clip):
			continue
		_model_anim.play(clip)
		var top := 0.0
		var t := 0.0
		var length := _model_anim.get_animation(clip).length
		var hands: Array[float] = []
		while t <= length:
			_model_anim.seek(t, true)
			if top_bone >= 0:
				top = maxf(top, (to_model * skeleton.global_transform * skeleton.get_bone_global_pose(top_bone)).origin.y)
			else:
				for b in skeleton.get_bone_count():
					var y := (to_model * skeleton.global_transform * skeleton.get_bone_global_pose(b)).origin.y
					top = maxf(top, y)
					bottom = minf(bottom, y)
			if clip == "attack":
				var hy := -INF
				for b in swing_bones:
					hy = maxf(hy, (to_model * skeleton.global_transform * skeleton.get_bone_global_pose(b)).origin.y)
				hands.append(hy)
			t += 0.05
		tops[clip] = top
		if clip == "attack":
			_measure_attack(hands, 0.05)
	for clip in tops:
		tops[clip] -= bottom
	var top_y: float = 0.0
	for clip in tops:
		if clip != "run":
			top_y = maxf(top_y, tops[clip])
	# a run that leaps well above its own standing height looks like hopping indoors: walk faster instead
	_model_runs = tops.has("run") and (tops["run"] < top_y * 1.08 or top_bone < 0)   # a dog's gallop leaps, and that's fine
	_anim_now = ""
	_play_clip("idle", 0.0, 1.0)
	_model_anim.seek(0.0, true)
	_model.scale = Vector3.ONE * (_height / maxf(top_y, 0.0001))
	_model.position.y = -bottom * _model.scale.y   # feet on the floor
	# the face: a bone attachment on the head, with a dim light so the skull shows up close
	var head := BoneAttachment3D.new()
	head.bone_name = skeleton.get_bone_name(head_bone) if head_bone >= 0 else skeleton.get_bone_name(0)
	skeleton.add_child(head)
	_model_face = head
	var light := OmniLight3D.new()
	light.light_color = Color("ffd8c0")
	light.light_energy = 0.6
	light.omni_range = 2.5
	if head.bone_name.begins_with("mixamorig"):
		light.position = Vector3(0, 0, 6.0)   # in front of the face (bone space is tiny: the model is scaled up)
		head.add_child(light)
	else:
		# other skeletons point their bones every which way: hang the light in front of the face instead
		_visual.add_child(light)
		light.position = Vector3(0, _height * 0.8, _height * 0.9)


func _first_bone(skeleton: Skeleton3D, names: Array) -> int:
	for bone_name in names:
		var i := skeleton.find_bone(bone_name)
		if i >= 0:
			return i
	return -1


## Find the swing in the attack clip from how high the hands are over time: the arms go up to a
## peak, then the slam is where they've come most of the way back down.
func _measure_attack(hands: Array[float], step: float) -> void:
	if hands.size() < 4:
		return
	var peak := 0
	for i in int(hands.size() * 0.75):
		if hands[i] > hands[peak]:
			peak = i
	var low_before: float = hands[0]
	for i in peak:
		low_before = minf(low_before, hands[i])
	var low_after: float = hands[peak]
	for i in range(peak, hands.size()):
		low_after = minf(low_after, hands[i])
	var raise := 0
	for i in peak:
		if hands[i] <= low_before + (hands[peak] - low_before) * 0.25:
			raise = i
	var slam := hands.size() - 1
	for i in range(peak, hands.size()):
		if hands[i] <= low_after + (hands[peak] - low_after) * 0.25:
			slam = i
			break
	_attack_raise = raise * step
	_attack_slam = maxf(slam * step, _attack_raise + 0.2)


## Model kinds: pick the clip from what it's doing, and pace walk/run to how fast it's really going.
func _animate_model(delta: float) -> void:
	var v := get_real_velocity()
	var ground_speed := Vector2(v.x, v.z).length()
	var walking := ground_speed > 0.3 and attack == Attack.NONE
	if walking:
		_stride_phase += delta * ground_speed / _step_len * PI
		var step_index := int(floor(_stride_phase / PI))
		if step_index != _last_step:
			_last_step = step_index
			_footstep()
	_visual.position.y = 0.0
	_visual.rotation.x = 0.0
	_visual.rotation.z = 0.0
	var height := model_top()
	if attack == Attack.WINDUP and _last_attack != Attack.WINDUP:
		# arms up now, slam exactly when the strike lands (so dodging feels the same as ever)
		var speed := (_attack_slam - _attack_raise) / maxf(windup_time + strike_time, 0.1)
		_play_clip("attack", 0.12, speed)
		_model_anim.seek(_attack_raise, true)
	elif attack == Attack.RECOVER and _last_attack != Attack.RECOVER:
		_model_anim.speed_scale = 1.0
	elif attack == Attack.NONE:
		if walking:
			var run := _model_runs and ground_speed > (wander_speed + chase_speed) * 0.5
			var paces: Array = MODEL_PACES.get(kind, [MODEL_WALK_PACE, MODEL_RUN_PACE])
			var pace: float = (paces[1] if run else paces[0]) * height
			_play_clip("run" if run else "walk", 0.25, clampf(ground_speed / pace, 0.5, 1.8 if run else 2.4))
		else:
			_play_clip("idle", 0.35, 1.0)
	_last_attack = attack


func _play_clip(clip: String, blend: float, speed: float) -> void:
	for i in 3:
		if _model_anim.has_animation(clip) or not CLIP_STAND_INS.has(clip):
			break
		speed *= CLIP_STAND_INS[clip][1]
		clip = CLIP_STAND_INS[clip][0]
	_model_anim.speed_scale = speed
	if _anim_now == clip:
		return
	_anim_now = clip
	_model_anim.play(clip, blend)


## The jump scare when it catches you (models only): it turns on you, screams, and lunges at the
## camera. The level points its camera at scare_camera_position() / face_position() meanwhile.
func has_scare_scene() -> bool:
	return _model_anim != null and (_model_anim.has_animation("bite") or _model_anim.has_animation("attack"))


func jump_scare(player_pos: Vector3) -> void:
	_scaring = 3.0
	attack = Attack.NONE
	velocity = Vector3.ZERO
	var to_player := player_pos - global_position
	_visual.rotation.y = atan2(to_player.x, to_player.z)
	var forward := _facing()
	var face := face_position()
	_scare_cam = face + forward * maxf(1.4, model_top() * 0.55) + Vector3(0, -0.25, 0)
	_scare_cam.y = maxf(_scare_cam.y, global_position.y + model_top() * 0.6)   # not from the floor when a low dog catches you
	# scream (or its stand-in), then bite - or, with no bite (Howler), its pounce, slowed down
	_play_clip("scream", 0.08, 1.4)
	_seek_clip(0.6)
	_play("snarl", 10.0, 0.6)
	var tween := create_tween()
	tween.tween_interval(0.6)
	tween.tween_callback(func():
		var has_bite := _model_anim.has_animation("bite")
		_play_clip("bite", 0.1, 1.5 if has_bite else 0.5)
		_seek_clip(0.5 if has_bite else 0.0)
		_play("growl", 12.0, 0.8))


## Jump into the playing clip, but never past its middle (some moves are very short).
func _seek_clip(t: float) -> void:
	var length := _model_anim.get_animation(_anim_now).length if _model_anim.has_animation(_anim_now) else 0.0
	_model_anim.seek(minf(t, length * 0.5), true)


func face_position() -> Vector3:
	if _model_face:
		return _model_face.global_position
	return global_position + Vector3(0, model_top() * 0.85, 0)


func scare_camera_position() -> Vector3:
	return _scare_cam


## Enormous, green, hunched. A tiny head sunk between mountainous shoulders, little far-apart
## eyes, a mouth full of teeth. Arms as thick as tree trunks that nearly drag on the floor.
func _build_giant() -> void:
	var leg_h := _height * 0.28
	var body_h := _height * 0.55
	var dark := color.darkened(0.3)

	var torso := _sphere(0.8, color)
	torso.scale = Vector3(1.35, body_h / 1.6, 1.0)
	torso.position.y = leg_h + body_h / 2.0
	_visual.add_child(torso)
	var belly := _sphere(0.55, color.lightened(0.2))
	belly.scale = Vector3(1.1, 1.0, 0.6)
	belly.position = Vector3(0, leg_h + body_h * 0.4, 0.55)
	_visual.add_child(belly)
	for side in [-1.0, 1.0]:
		var shoulder := _sphere(0.5, color)
		shoulder.position = Vector3(side * 0.85, leg_h + body_h * 0.92, 0)
		_visual.add_child(shoulder)
		# ragged torn shorts
		var shorts := _box(Vector3(0.5, 0.35, 0.55), Color("3b2a4a"))
		shorts.position = Vector3(side * 0.3, leg_h + 0.05, 0)
		_visual.add_child(shorts)
	# veins / scars
	for i in 5:
		var scar := _box(Vector3(0.05, 0.5 + i * 0.05, 0.04), dark)
		scar.position = Vector3(-0.6 + i * 0.3, leg_h + body_h * 0.65, 0.78 - absf(i - 2) * 0.08)
		scar.rotation.z = (i - 2) * 0.3
		_visual.add_child(scar)

	_head = Node3D.new()
	_head.position = Vector3(0, leg_h + body_h * 0.95, 0.25)
	_visual.add_child(_head)
	var skull := _sphere(0.36, color)
	skull.scale = Vector3(1.1, 0.85, 1.0)
	skull.position.y = 0.2
	_head.add_child(skull)
	var brow := _box(Vector3(0.7, 0.14, 0.2), dark)
	brow.position = Vector3(0, 0.36, 0.25)
	_head.add_child(brow)
	for side in [-1.0, 1.0]:
		var eye := _sphere(0.075, Color("f4f4ff"), true, 1.6)
		eye.position = Vector3(side * 0.24, 0.25, 0.33)
		_head.add_child(eye)
		var pupil := _sphere(0.03, Color("120000"))
		pupil.position = eye.position + Vector3(0, 0, 0.06)
		_head.add_child(pupil)
		var light := OmniLight3D.new()
		light.light_color = Color("dfe8ff")
		light.light_energy = 0.4
		light.omni_range = 2.0
		light.position = eye.position
		_head.add_child(light)
	# mouth: huge, wide, all teeth
	var mouth := _box(Vector3(0.7, 0.2, 0.12), Color("0a0508"))
	mouth.position = Vector3(0, -0.02, 0.32)
	_head.add_child(mouth)
	for i in 8:
		var tooth := _box(Vector3(0.06, 0.12, 0.05), Color("e8e2d0"))
		tooth.position = Vector3((i - 3.5) * 0.085, 0.06, 0.38)
		_head.add_child(tooth)
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, -0.12, 0.2)
	_head.add_child(_jaw)
	var chin := _box(Vector3(0.75, 0.16, 0.25), color)
	chin.position = Vector3(0, -0.08, 0.1)
	_jaw.add_child(chin)
	for i in 7:
		var tooth := _box(Vector3(0.06, 0.1, 0.05), Color("e8e2d0"))
		tooth.position = Vector3((i - 3.0) * 0.1, 0.03, 0.22)
		_jaw.add_child(tooth)

	# tree-trunk arms and fists
	var arm_len := leg_h + body_h * 0.85
	_left_arm = _make_limb(-1.05, leg_h + body_h * 0.9, arm_len, 0.24, color)
	_right_arm = _make_limb(1.05, leg_h + body_h * 0.9, arm_len, 0.24, color)
	for arm in [_left_arm, _right_arm]:
		_visual.add_child(arm)
		var fist := _sphere(0.36, color.darkened(0.15))
		fist.scale = Vector3(1.0, 0.9, 1.1)
		fist.position.y = -arm_len + 0.1
		arm.add_child(fist)
		for k in 4:
			var knuckle := _sphere(0.09, dark)
			knuckle.position = fist.position + Vector3((k - 1.5) * 0.17, 0.05, 0.3)
			arm.add_child(knuckle)

	_leg_h = leg_h
	_left_leg = _make_leg(-0.42, leg_h, 0.26, color.darkened(0.1), Vector3(0.5, 0.18, 0.7), dark)
	_right_leg = _make_leg(0.42, leg_h, 0.26, color.darkened(0.1), Vector3(0.5, 0.18, 0.7), dark)
	_left_knee = _left_leg.get_node("Knee")
	_right_knee = _right_leg.get_node("Knee")
	_visual.add_child(_left_leg)
	_visual.add_child(_right_leg)


## Very tall, very yellow. Stilt legs that bend backwards, a fat feathered body, a long neck,
## a small head with big staring eyes, an orange beak and a crest of feathers.
func _build_bird() -> void:
	var leg_h := _height * 0.5
	var body_r := 0.5
	var neck_h := _height * 0.28
	var orange := Color("e07a1e")
	var dark := color.darkened(0.35)

	var body := _sphere(body_r, color)
	body.scale = Vector3(1.0, 0.95, 1.35)
	body.position.y = leg_h + body_r * 0.8
	_visual.add_child(body)
	var chest := _sphere(0.32, color.lightened(0.3))
	chest.scale = Vector3(0.9, 1.0, 0.7)
	chest.position = Vector3(0, leg_h + body_r * 0.7, 0.45)
	_visual.add_child(chest)
	# tail feathers
	for i in 3:
		var feather := _box(Vector3(0.14, 0.05, 0.7), dark)
		feather.position = Vector3((i - 1) * 0.16, leg_h + body_r * 1.0, -0.8)
		feather.rotation.x = -0.5 - (i % 2) * 0.15
		feather.rotation.y = (i - 1) * 0.25
		_visual.add_child(feather)
	# stubby wings, folded
	_left_arm = _make_limb(-body_r * 0.95, leg_h + body_r * 1.0, 0.7, 0.1, dark)
	_right_arm = _make_limb(body_r * 0.95, leg_h + body_r * 1.0, 0.7, 0.1, dark)
	for wing in [_left_arm, _right_arm]:
		wing.rotation.x = 0.6
		wing.get_child(0).scale = Vector3(0.5, 1.0, 2.2)
		_visual.add_child(wing)

	# long neck, small head
	var neck := _capsule(0.11, neck_h, color)
	neck.position = Vector3(0, leg_h + body_r * 1.3 + neck_h / 2.0, 0.25)
	neck.rotation.x = -0.15
	_visual.add_child(neck)
	_head = Node3D.new()
	_head.position = Vector3(0, leg_h + body_r * 1.3 + neck_h, 0.32)
	_visual.add_child(_head)
	var skull := _sphere(0.26, color)
	skull.scale = Vector3(1.0, 1.05, 1.15)
	_head.add_child(skull)
	for i in 3:
		var crest := _box(Vector3(0.05, 0.4, 0.1), orange)
		crest.position = Vector3((i - 1) * 0.08, 0.35, -0.05 - i * 0.03)
		crest.rotation.x = -0.4 - i * 0.2
		crest.rotation.z = (i - 1) * 0.25
		_head.add_child(crest)
	for side in [-1.0, 1.0]:
		var eye := _sphere(0.11, Color("f4f4ff"), true, 1.6)
		eye.position = Vector3(side * 0.17, 0.08, 0.16)
		_head.add_child(eye)
		var pupil := _sphere(0.045, Color("120000"))
		pupil.position = eye.position + Vector3(side * 0.02, 0.0, 0.09)
		_head.add_child(pupil)
		var light := OmniLight3D.new()
		light.light_color = Color("dfe8ff")
		light.light_energy = 0.4
		light.omni_range = 2.0
		light.position = eye.position
		_head.add_child(light)
	# beak: a pointed cone on top, a jaw underneath that opens
	var beak := _cone(0.12, 0.5, orange)
	beak.position = Vector3(0, -0.02, 0.45)
	beak.rotation.x = PI / 2.0
	_head.add_child(beak)
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, -0.08, 0.2)
	_head.add_child(_jaw)
	var lower := _cone(0.09, 0.4, orange.darkened(0.2))
	lower.position = Vector3(0, -0.02, 0.2)
	lower.rotation.x = PI / 2.0
	_jaw.add_child(lower)
	for i in 5:
		var tooth := _box(Vector3(0.025, 0.06, 0.025), Color("e8e2d0"))
		tooth.position = Vector3((i - 2) * 0.035, 0.02, 0.15 + absf(i - 2) * 0.03)
		_jaw.add_child(tooth)

	# backwards-bending stilt legs with three-toed feet
	_leg_h = leg_h
	_left_leg = _make_bird_leg(-0.22, leg_h, orange)
	_right_leg = _make_bird_leg(0.22, leg_h, orange)
	_visual.add_child(_left_leg)
	_visual.add_child(_right_leg)


## NATCHEE (from a drawing): a flower on a thick stalk. One round head with a single huge eye,
## a pointed petal on top like a crown, two enormous petals sweeping out left and right like
## wings, two smaller ones drooping under them, two leaf arms on the stalk, and five long
## pointed roots at the bottom that it crawls on.
func _build_plant() -> void:
	var root_h := _height * 0.22        # the roots reach this far down from the base of the stalk
	var stalk_h := _height * 0.32
	var head_r := _height * 0.14
	var stalk_top := root_h + stalk_h
	var head_y := stalk_top + head_r * 0.9
	var stem := Color("3f7a2a")
	var stem_dark := stem.darkened(0.35)
	var petal := color
	var petal_dark := color.darkened(0.3)
	var petal_light := color.lightened(0.2)

	# the stalk: thick at the bottom, thinner at the top, a few knots
	var stalk := _capsule(0.16, stalk_h + 0.3, stem)
	stalk.position.y = root_h + stalk_h / 2.0
	stalk.scale = Vector3(1.0, 1.0, 0.85)
	_visual.add_child(stalk)
	var base := _sphere(0.28, stem_dark)
	base.scale = Vector3(1.2, 0.7, 1.2)
	base.position.y = root_h + 0.05
	_visual.add_child(base)
	for i in 3:
		var knot := _sphere(0.1, stem_dark)
		knot.scale = Vector3(1.5, 0.6, 1.0)
		knot.position = Vector3(sin(i * 2.4) * 0.1, root_h + stalk_h * (0.3 + i * 0.25), 0.1)
		_visual.add_child(knot)

	# five roots, fanning out from the base, tips on the floor: what it crawls on
	for i in 5:
		var around := -PI * 0.8 + i * (PI * 1.6 / 4.0)   # spread around the back and sides, two reaching forward
		var pivot := Node3D.new()
		pivot.position = Vector3(0, root_h + 0.05, 0)
		pivot.rotation.y = around
		var tilt := 0.75 + (i % 2) * 0.15
		pivot.set_meta("rest_x", tilt)
		_visual.add_child(pivot)
		var root_len := (root_h + 0.1) / cos(tilt) + 0.15
		var root := _cone(0.1, root_len, stem)
		root.rotation.x = PI            # point down
		root.position.y = -root_len / 2.0
		pivot.add_child(root)
		var claw := _cone(0.045, 0.3, stem_dark)   # the hooked tip
		claw.position = Vector3(0, -root_len + 0.05, 0.12)
		claw.rotation.x = PI * 0.65
		pivot.add_child(claw)
		_limbs.append(pivot)
		_limb_phase.append(i * TAU / 5.0 * 2.0)   # alternate roots move together: a hand crawling

	# leaf arms on the stalk: these are what it whips you with
	var arm_y := root_h + stalk_h * 0.55
	var arm_len := stalk_h * 0.9
	_left_arm = _make_limb(-0.14, arm_y, arm_len, 0.06, stem)
	_right_arm = _make_limb(0.14, arm_y, arm_len, 0.06, stem)
	for arm in [_left_arm, _right_arm]:
		_visual.add_child(arm)
		var leaf := _sphere(0.3, stem.lightened(0.15))
		leaf.scale = Vector3(0.75, 1.5, 0.18)
		leaf.position.y = -arm_len - 0.2
		arm.add_child(leaf)
		var vein := _box(Vector3(0.03, 0.75, 0.02), stem_dark)
		vein.position = leaf.position + Vector3(0, 0, 0.055)
		arm.add_child(vein)
		var tip := _cone(0.09, 0.3, stem.lightened(0.1))
		tip.position.y = -arm_len - 0.75
		tip.rotation.x = PI
		arm.add_child(tip)

	# the head: a round face, fuzzy at the edges, with ONE eye in the middle
	_head = Node3D.new()
	_head.position.y = head_y
	_visual.add_child(_head)
	var face := _sphere(head_r, petal_light)
	face.scale = Vector3(1.0, 1.0, 0.8)
	_head.add_child(face)
	var rim := _sphere(head_r * 1.08, petal_dark)
	rim.scale = Vector3(1.0, 1.0, 0.55)
	rim.position.z = -head_r * 0.15
	_head.add_child(rim)
	_eye = Node3D.new()
	_eye.position = Vector3(0, head_r * 0.05, head_r * 0.72)
	_head.add_child(_eye)
	var white := _sphere(head_r * 0.55, Color("fff6b0"), true, 1.4)
	white.scale = Vector3(1.0, 0.7, 0.45)
	_eye.add_child(white)
	var iris := _sphere(head_r * 0.3, Color("ffc800"), true, 2.5)
	iris.scale = Vector3(1.0, 1.0, 0.5)
	iris.position.z = head_r * 0.2
	_eye.add_child(iris)
	var pupil := _sphere(head_r * 0.17, Color("050205"))
	pupil.scale = Vector3(1.0, 1.0, 0.5)
	pupil.position.z = head_r * 0.33
	_eye.add_child(pupil)
	var light := OmniLight3D.new()
	light.light_color = Color("ffd040")
	light.light_energy = 0.7
	light.omni_range = 3.0
	light.position.z = head_r * 0.6
	_eye.add_child(light)

	# petals: the crown on top, the two big wings, two drooping under them
	var crown := _cone(head_r * 0.6, head_r * 1.7, petal)
	crown.position.y = head_r * 1.5
	_head.add_child(crown)
	var crown_back := _cone(head_r * 0.45, head_r * 1.3, petal_dark)
	crown_back.position = Vector3(0, head_r * 1.35, -head_r * 0.35)
	crown_back.rotation.x = -0.25
	_head.add_child(crown_back)
	for side in [-1.0, 1.0]:
		var wing := _sphere(head_r * 1.1, petal)
		wing.scale = Vector3(1.6, 0.85, 0.28)
		wing.position = Vector3(side * head_r * 1.9, head_r * 0.35, -head_r * 0.3)
		wing.rotation.z = side * 0.4
		wing.rotation.y = side * 0.25
		wing.set_meta("rest", wing.scale)
		_head.add_child(wing)
		_petals.append(wing)
		var frill := _sphere(head_r * 0.7, petal_dark)
		frill.scale = Vector3(1.4, 0.6, 0.2)
		frill.position = Vector3(side * head_r * 2.6, head_r * 0.95, -head_r * 0.4)
		frill.rotation.z = side * 0.8
		frill.set_meta("rest", frill.scale)
		_head.add_child(frill)
		_petals.append(frill)
		var droop := _sphere(head_r * 0.85, petal_dark)
		droop.scale = Vector3(1.4, 0.7, 0.25)
		droop.position = Vector3(side * head_r * 1.5, -head_r * 0.9, -head_r * 0.2)
		droop.rotation.z = side * -0.55
		droop.set_meta("rest", droop.scale)
		_head.add_child(droop)
		_petals.append(droop)
		# the lower leaves on the stalk in the drawing
		var leaf := _sphere(0.28, stem.lightened(0.1))
		leaf.scale = Vector3(1.6, 0.5, 0.2)
		leaf.position = Vector3(side * 0.5, root_h + stalk_h * 0.2, -0.05)
		leaf.rotation.z = side * 0.3
		_visual.add_child(leaf)


## HOWLER: a low, long, four-legged thing. Ragged dark fur, torn ears, red eyes, a long snout
## that is mostly teeth, a whip of a tail.
func _build_hound() -> void:
	var leg_h := _height * 0.5
	var body_y := leg_h + 0.2
	var body_len := 1.5
	var dark := color.darkened(0.35)
	var light := color.lightened(0.15)

	var torso := _capsule(0.36, body_len, color)
	torso.rotation.x = PI / 2.0
	torso.position.y = body_y
	_visual.add_child(torso)
	var chest := _sphere(0.42, color)
	chest.scale = Vector3(1.1, 1.0, 0.9)
	chest.position = Vector3(0, body_y + 0.05, body_len * 0.35)
	_visual.add_child(chest)
	var haunch := _sphere(0.4, dark)
	haunch.scale = Vector3(1.0, 0.9, 0.9)
	haunch.position = Vector3(0, body_y - 0.02, -body_len * 0.38)
	_visual.add_child(haunch)
	# matted fur along the spine, ribs showing
	for i in 6:
		var tuft := _box(Vector3(0.12, 0.16, 0.14), dark)
		tuft.position = Vector3(sin(i * 2.7) * 0.08, body_y + 0.36, body_len * 0.4 - i * 0.22)
		tuft.rotation.x = -0.5 + (i % 2) * 0.3
		_visual.add_child(tuft)
	for i in 3:
		for side in [-1.0, 1.0]:
			var rib := _box(Vector3(0.05, 0.35, 0.05), light)
			rib.position = Vector3(side * 0.33, body_y, -0.1 - i * 0.15)
			rib.rotation.z = side * 0.2
			_visual.add_child(rib)
	var tail := _capsule(0.05, 0.9, dark)
	tail.position = Vector3(0, body_y + 0.25, -body_len * 0.5 - 0.35)
	tail.rotation.x = -1.1
	_visual.add_child(tail)

	# the head: forward, low, a long snout with teeth and a lower jaw that works
	_head = Node3D.new()
	_head.position = Vector3(0, body_y + 0.15, body_len * 0.5 + 0.3)
	_visual.add_child(_head)
	var skull := _sphere(0.3, color)
	skull.scale = Vector3(1.0, 0.9, 1.1)
	_head.add_child(skull)
	var snout := _box(Vector3(0.34, 0.26, 0.55), color)
	snout.position = Vector3(0, -0.06, 0.4)
	_head.add_child(snout)
	var nose := _box(Vector3(0.14, 0.1, 0.1), Color("120a0a"))
	nose.position = Vector3(0, 0.05, 0.68)
	_head.add_child(nose)
	for i in 6:
		var tooth := _cone(0.03, 0.12, Color("e8e2d0"))
		tooth.position = Vector3((i - 2.5) * 0.06, -0.2, 0.45 + absf(i - 2.5) * -0.04)
		tooth.rotation.x = PI
		_head.add_child(tooth)
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, -0.17, 0.12)
	_head.add_child(_jaw)
	var chin := _box(Vector3(0.3, 0.1, 0.5), dark)
	chin.position = Vector3(0, -0.05, 0.28)
	_jaw.add_child(chin)
	for i in 5:
		var tooth := _cone(0.025, 0.1, Color("e8e2d0"))
		tooth.position = Vector3((i - 2) * 0.06, 0.03, 0.5 - absf(i - 2) * 0.04)
		_jaw.add_child(tooth)
	for side in [-1.0, 1.0]:
		var eye := _sphere(0.07, Color("ff3020"), true, 2.5)
		eye.scale = Vector3(1.0, 0.7, 0.8)
		eye.position = Vector3(side * 0.16, 0.1, 0.24)
		_head.add_child(eye)
		var pupil := _sphere(0.025, Color("050000"))
		pupil.position = eye.position + Vector3(0, 0, 0.06)
		_head.add_child(pupil)
		var light_node := OmniLight3D.new()
		light_node.light_color = Color("ff4030")
		light_node.light_energy = 0.4
		light_node.omni_range = 2.0
		light_node.position = eye.position
		_head.add_child(light_node)
		var ear := _cone(0.1, 0.35, dark)
		ear.position = Vector3(side * 0.2, 0.32, -0.05)
		ear.rotation.z = side * -0.4
		_head.add_child(ear)

	# four legs: the back pair are its legs, the front pair its "arms" (it rears up on the back ones)
	_leg_h = leg_h
	var foot := Vector3(0.18, 0.1, 0.32)
	_left_leg = _make_leg(-0.28, leg_h, 0.09, color, foot, dark)
	_right_leg = _make_leg(0.28, leg_h, 0.09, color, foot, dark)
	_left_leg.position.z = -body_len * 0.38
	_right_leg.position.z = -body_len * 0.38
	_left_knee = _left_leg.get_node("Knee")
	_right_knee = _right_leg.get_node("Knee")
	_left_arm = _make_leg(-0.3, leg_h, 0.08, color, foot, dark)
	_right_arm = _make_leg(0.3, leg_h, 0.08, color, foot, dark)
	_left_arm.position.z = body_len * 0.38
	_right_arm.position.z = body_len * 0.38
	_fore_knees = [_left_arm.get_node("Knee"), _right_arm.get_node("Knee")]
	for leg in [_left_leg, _right_leg, _left_arm, _right_arm]:
		_visual.add_child(leg)


## SKITTER: a wide, flat, near-black body slung low between six jointed legs, a fat abdomen
## behind with red markings, a head at the front with a cluster of glowing eyes and two
## clawed feelers it rears up and slams down with.
func _build_spider() -> void:
	var body_y := _height * 0.55
	var dark := color.darkened(0.4)
	var red := Color("b02020")

	var thorax := _sphere(0.5, color)
	thorax.scale = Vector3(1.2, 0.7, 1.0)
	thorax.position.y = body_y
	_visual.add_child(thorax)
	var abdomen := _sphere(0.6, dark)
	abdomen.scale = Vector3(1.1, 0.85, 1.3)
	abdomen.position = Vector3(0, body_y + 0.1, -0.85)
	_visual.add_child(abdomen)
	var mark := _sphere(0.2, red)
	mark.scale = Vector3(1.0, 0.3, 1.8)
	mark.position = Vector3(0, body_y + 0.6, -0.85)
	_visual.add_child(mark)
	for side in [-1.0, 1.0]:
		var stripe := _box(Vector3(0.08, 0.05, 0.6), red)
		stripe.position = Vector3(side * 0.3, body_y + 0.55, -0.9)
		stripe.rotation.y = side * 0.4
		_visual.add_child(stripe)
	# bristles
	for i in 8:
		var hair := _cone(0.03, 0.25, dark)
		hair.position = Vector3(sin(i * 1.3) * 0.5, body_y + 0.4, -0.85 + cos(i * 1.3) * 0.5)
		hair.rotation.x = cos(i * 1.3) * 0.5
		hair.rotation.z = -sin(i * 1.3) * 0.5
		_visual.add_child(hair)

	# six legs: pivot at the body's side, a segment up and out to a knee, another down to the floor
	for i in 3:
		for side in [-1.0, 1.0]:
			var z := 0.4 - i * 0.4
			var pivot := Node3D.new()
			pivot.position = Vector3(side * 0.45, body_y, z)
			pivot.set_meta("side", side)
			pivot.set_meta("rest_x", 0.0)
			_visual.add_child(pivot)
			var knee := Vector3(side * 0.75, 0.55, z * 0.6)
			var foot := Vector3(side * 1.35, -body_y, z * 1.6)
			pivot.add_child(_segment(Vector3.ZERO, knee, 0.07, color))
			var joint := _sphere(0.09, dark)
			joint.position = knee
			pivot.add_child(joint)
			pivot.add_child(_segment(knee, foot, 0.05, dark))
			_limbs.append(pivot)
			# two sets of three: front+back on one side move with the middle one on the other
			_limb_phase.append(0.0 if (i + (0 if side > 0 else 1)) % 2 == 0 else PI)

	# head with a cluster of eyes, fangs, and two clawed feelers (the arms)
	_head = Node3D.new()
	_head.position = Vector3(0, body_y + 0.05, 0.6)
	_visual.add_child(_head)
	var skull := _sphere(0.32, color)
	skull.scale = Vector3(1.1, 0.8, 0.9)
	_head.add_child(skull)
	var eye_spots := [Vector3(0, 0.12, 0.28), Vector3(-0.14, 0.1, 0.26), Vector3(0.14, 0.1, 0.26),
		Vector3(-0.24, 0.0, 0.2), Vector3(0.24, 0.0, 0.2), Vector3(-0.08, 0.2, 0.22), Vector3(0.08, 0.2, 0.22), Vector3(0, 0.0, 0.3)]
	for n in eye_spots.size():
		var spot: Vector3 = eye_spots[n]
		var eye := _sphere(0.07 if n < 3 else 0.045, Color("ff3020"), true, 2.5)
		eye.position = spot
		_head.add_child(eye)
		if n < 2:
			var light_node := OmniLight3D.new()
			light_node.light_color = Color("ff4030")
			light_node.light_energy = 0.4
			light_node.omni_range = 2.0
			light_node.position = spot
			_head.add_child(light_node)
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, -0.15, 0.15)
	_head.add_child(_jaw)
	for side in [-1.0, 1.0]:
		var fang := _cone(0.05, 0.3, Color("e8e2d0"))
		fang.position = Vector3(side * 0.12, -0.12, 0.12)
		fang.rotation.x = PI + side * 0.2
		_jaw.add_child(fang)
	_left_arm = _make_limb(-0.3, body_y + 0.1, 0.8, 0.05, color)
	_right_arm = _make_limb(0.3, body_y + 0.1, 0.8, 0.05, color)
	for arm in [_left_arm, _right_arm]:
		arm.position.z = 0.7
		_visual.add_child(arm)
		var claw := _cone(0.07, 0.3, dark)
		claw.position.y = -0.9
		claw.rotation.x = PI
		arm.add_child(claw)


## GLOOP: a heap of glowing green slime that slid out of a tank. Half see-through, eyes of all
## sizes floating in it, a wide black mouth, drips, and two long tendrils it brings down like ropes.
func _build_blob() -> void:
	var r := _height * 0.47
	var glow := color
	var deep := color.darkened(0.45)

	_body = Node3D.new()
	_body.position.y = 0.02
	_visual.add_child(_body)
	var heap := _sphere(r, glow)
	heap.scale = Vector3(1.25, 1.0, 1.15)
	heap.position.y = r * 0.95
	var mat := heap.material_override as StandardMaterial3D
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(glow, 0.8)
	mat.emission_enabled = true
	mat.emission = glow
	mat.emission_energy_multiplier = 0.35
	mat.roughness = 0.2
	_body.add_child(heap)
	var core := _sphere(r * 0.6, deep)
	core.scale = Vector3(1.2, 0.9, 1.0)
	core.position.y = r * 0.8
	_body.add_child(core)
	# lumps and drips
	for i in 6:
		var lump := _sphere(r * 0.3, glow.darkened(0.1))
		lump.position = Vector3(sin(i * 1.9) * r * 1.0, r * (0.6 + (i % 3) * 0.35), cos(i * 1.9) * r * 0.9)
		_body.add_child(lump)
		var drip := _capsule(0.05, 0.35, glow)
		drip.position = Vector3(sin(i * 2.3 + 1.0) * r * 1.1, 0.2, cos(i * 2.3 + 1.0) * r * 1.0)
		_body.add_child(drip)
	var puddle := _sphere(r * 1.3, deep)
	puddle.scale = Vector3(1.0, 0.06, 1.0)
	puddle.position.y = 0.03
	_body.add_child(puddle)

	# eyes everywhere, all sizes; the mouth
	_head = Node3D.new()
	_head.position.y = r * 1.05
	_body.add_child(_head)
	var eye_spots := [[Vector3(0.0, 0.35, 1.0), 0.16], [Vector3(-0.5, 0.15, 0.85), 0.11], [Vector3(0.55, 0.3, 0.8), 0.09],
		[Vector3(0.9, -0.1, 0.4), 0.08], [Vector3(-0.95, 0.0, 0.3), 0.1], [Vector3(-0.3, 0.7, 0.6), 0.07],
		[Vector3(0.6, -0.4, 0.75), 0.06], [Vector3(0.0, 0.1, -1.0), 0.09], [Vector3(0.8, 0.3, -0.5), 0.07], [Vector3(-0.7, 0.4, -0.6), 0.08]]
	for n in eye_spots.size():
		var dir: Vector3 = (eye_spots[n][0] as Vector3).normalized()
		var er: float = eye_spots[n][1]
		var eye := _sphere(er, Color("f4f4ff"), true, 1.2)
		eye.position = Vector3(dir.x * r * 1.2, dir.y * r * 0.9, dir.z * r * 1.1)
		_head.add_child(eye)
		var pupil := _sphere(er * 0.45, Color("120000"))
		pupil.position = eye.position + dir * er * 0.7
		_head.add_child(pupil)
		if n < 3:
			var light_node := OmniLight3D.new()
			light_node.light_color = Color("a0ff80")
			light_node.light_energy = 0.5
			light_node.omni_range = 2.5
			light_node.position = eye.position
			_head.add_child(light_node)
	var mouth := _sphere(r * 0.45, Color("050805"))
	mouth.scale = Vector3(1.4, 0.5, 0.4)
	mouth.position = Vector3(0, -r * 0.25, r * 1.05)
	_head.add_child(mouth)
	for i in 7:
		var tooth := _cone(0.035, 0.14, Color("d8e0c0"))
		tooth.position = Vector3((i - 3) * r * 0.16, -r * 0.14, r * 1.15 - absf(i - 3) * 0.04)
		tooth.rotation.x = PI
		_head.add_child(tooth)
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, -r * 0.35, r * 0.9)
	_head.add_child(_jaw)
	var lip := _sphere(r * 0.35, deep)
	lip.scale = Vector3(1.6, 0.35, 0.6)
	lip.position = Vector3(0, -0.05, 0.15)
	_jaw.add_child(lip)

	# two tendrils, from the shoulders down to the floor
	var arm_len := r * 1.6
	_left_arm = _make_limb(-r * 1.1, r * 1.4, arm_len, 0.08, glow.darkened(0.15))
	_right_arm = _make_limb(r * 1.1, r * 1.4, arm_len, 0.08, glow.darkened(0.15))
	for arm in [_left_arm, _right_arm]:
		_visual.add_child(arm)
		var blob := _sphere(0.2, glow)
		blob.scale = Vector3(1.0, 0.8, 1.2)
		blob.position.y = -arm_len
		arm.add_child(blob)
		for k in 3:
			var drip := _capsule(0.035, 0.25, glow)
			drip.position = blob.position + Vector3((k - 1) * 0.12, -0.2, 0.1)
			arm.add_child(drip)


## A capsule running from `a` to `b` (both in the parent's space): legs with joints, tendrils.
func _segment(a: Vector3, b: Vector3, radius: float, c: Color) -> MeshInstance3D:
	var seg := _capsule(radius, a.distance_to(b) + radius, c)
	var dir := (b - a).normalized()
	seg.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), (a + b) / 2.0)
	return seg


func _make_bird_leg(x: float, leg_h: float, c: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(x, leg_h, 0)
	var thigh := _capsule(0.06, leg_h * 0.5, c)
	thigh.position = Vector3(0, -leg_h * 0.25, -0.12)
	thigh.rotation.x = -0.45
	pivot.add_child(thigh)
	var knee := _sphere(0.08, c.darkened(0.2))
	knee.position = Vector3(0, -leg_h * 0.48, -0.22)
	pivot.add_child(knee)
	var shin := _capsule(0.05, leg_h * 0.55, c)
	shin.position = Vector3(0, -leg_h * 0.75, -0.1)
	shin.rotation.x = 0.4
	pivot.add_child(shin)
	for t in 3:
		var toe := _box(Vector3(0.04, 0.04, 0.3), c.darkened(0.25))
		toe.position = Vector3((t - 1) * 0.07, -leg_h + 0.02, 0.15)
		toe.rotation.y = (t - 1) * 0.45
		pivot.add_child(toe)
	return pivot


## A leg that bends: hip pivot -> thigh -> "Knee" pivot -> shin + foot.
func _make_leg(x: float, leg_h: float, radius: float, c: Color, foot_size: Vector3, foot_color: Color) -> Node3D:
	var hip := Node3D.new()
	hip.position = Vector3(x, leg_h, 0)
	var thigh_len := leg_h * 0.5
	var shin_len := leg_h - thigh_len
	var thigh := _capsule(radius, thigh_len + radius, c)
	thigh.position.y = -thigh_len / 2.0
	hip.add_child(thigh)
	var knee := Node3D.new()
	knee.name = "Knee"
	knee.position.y = -thigh_len
	hip.add_child(knee)
	var cap := _sphere(radius * 1.1, c)
	knee.add_child(cap)
	var shin := _capsule(radius * 0.85, shin_len, c)
	shin.position.y = -shin_len / 2.0
	knee.add_child(shin)
	var foot := _box(foot_size, foot_color)
	foot.position = Vector3(0, -shin_len + foot_size.y / 2.0, foot_size.z * 0.25)
	knee.add_child(foot)
	return hip


func _make_limb(x: float, pivot_y: float, length: float, radius: float, c: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(x, pivot_y, 0)
	var limb := _capsule(radius, length, c)
	limb.position.y = -length / 2.0
	pivot.add_child(limb)
	return pivot


func _mat(c: Color, glow := false, glow_strength := 4.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = 0.85
	if glow:
		mat.emission_enabled = true
		mat.emission = c
		mat.emission_energy_multiplier = glow_strength
	return mat


func _sphere(radius: float, c: Color, glow := false, glow_strength := 4.0) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c, glow, glow_strength)
	return mi


func _box(size: Vector3, c: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	return mi


func _capsule(radius: float, h: float, c: Color) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = max(h, radius * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	return mi


func _cone(radius: float, h: float, c: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = h
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c)
	return mi
