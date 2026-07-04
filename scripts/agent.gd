class_name Agent
extends RefCounted
## One inhabitant of the world.
##
## BODY: pos/vel, steered by boids-ish social forces — it wanders, drifts toward
## its neighbours, keeps its distance, and now and then stops to *talk* to
## whoever it bumped into.
##
## MIND: the crudest possible world-model — dead reckoning ("I'll keep drifting
## straight"). The gap between that and where reality actually puts it is its
## SURPRISE. Only surprise the colony SHARES becomes SUSPICION; a private hiccup
## is dismissed as noise. Gossip spreads doubt: talk to someone who suspects, and
## you start to wonder too. Cross the threshold and the inhabitant WAKES.

var pos: Vector2
var vel: Vector2

var predicted: Vector2      ## where it expected to be this tick (dead reckoning)
var surprise := 0.0         ## this tick's prediction error, normalized & clamped
var suspicion := 0.0        ## accumulated doubt; >= WAKE it stops believing
var awake := false          ## latched once woken (a memory-edit can undo)
var edited_flash := 0.0     ## visual pulse when its memory was just rewritten

# --- social life ---
var wander := 0.0           ## steering angle, drifts randomly
var partner: Agent = null   ## who it's currently talking to (null = free)
var talk_time := 0.0        ## ticks left in the current conversation
var talk_cd := 0.0          ## ticks until it's willing to talk again
var glyph := ""             ## the little thing it's "saying" right now

const MAX_SURPRISE := 4.0
const WAKE := 1.0

func predict(dt: float) -> void:
	predicted = pos + vel * dt

## Compare where reality put us against where we expected to be.
func observe(scale: float) -> void:
	surprise = clampf(predicted.distance_to(pos) / scale, 0.0, MAX_SURPRISE)

func talking() -> bool:
	return partner != null
