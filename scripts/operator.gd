extends Node
## Who holds the *edit token* — the right to alter reality.
##
## In God mode the PLAYER holds it: you pull seams, bend laws, wipe memories.
## When you Descend into an agent (Incarnate mode, coming in step 4) the token
## passes to the MACHINE — an LLM becomes the operator of the reality *you*
## now live inside, and it decides what anomalies to reveal or deny.
##
## Everything downstream just asks: who holds the token right now?

enum Holder { PLAYER, MACHINE }

var holder: int = Holder.PLAYER

## Ring buffer of every reality-edit performed, so that on Ascend the player
## can read back what was done to them while they were incarnate. Dramatic irony.
var edit_log: Array[String] = []

func log_edit(what: String) -> void:
	var who := "you" if holder == Holder.PLAYER else "the machine"
	edit_log.append("[t=%d] %s: %s" % [WorldEngine.tick_count, who, what])
	if edit_log.size() > 200:
		edit_log.pop_front()

func player_holds() -> bool:
	return holder == Holder.PLAYER
