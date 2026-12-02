extends RefCounted
## Picks a random index out of `count`, never the same one twice running.

var count := 1
var last := -1


func _init(n: int = 1) -> void:
	count = maxi(n, 1)


func next() -> int:
	if count == 1:
		last = 0
	elif last < 0:
		last = randi() % count
	else:
		var n := randi() % (count - 1)
		last = n + 1 if n >= last else n
	return last
