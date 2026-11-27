class_name Move
extends RefCounted
## One possible move: the square a piece moves from, and the square it moves to.
## Special moves list their extra effects, so apply_move doesn't need to know what they are.

var from: Vector2i
var to: Vector2i

# Extra things this move does besides moving the piece (empty for most moves)
var extra_moves: Array[Move] = []          # other pieces that move too (castling: the rook)
var extra_captures: Array[Vector2i] = []   # squares that get emptied too (en passant: the pawn)
var promote_to := ""                       # promotion: the piece type the pawn becomes ("" = none)

# The change record, filled in by GameState.play_move() once the move is played.
# `changes` has one entry per square the move changed: a normal move gives two
# (the square it left and the square it landed on, with any captured piece as that
# square's "before"); castling, en passant or an atomic explosion give more.
# Undo and redo only use this record, so they never run the rules.
var changes: Array[SquareChange] = []
var turn_before := 0
var turn_after := 0


func _init(from_square: Vector2i, to_square: Vector2i) -> void:
	from = from_square
	to = to_square
