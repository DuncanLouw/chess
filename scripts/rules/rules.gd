class_name Rules
extends Resource
## Standard chess. A variant with different rules extends this script and
## overrides only the functions that are different.
## Rules never store the game: every function gets the GameState to look at.

# What a move pattern may do on a square with a piece on it
enum CaptureRule {
	MOVE_OR_CAPTURE,    # most pieces: empty squares and enemy pieces
	MOVE_ONLY,          # the pawn's forward move: empty squares only
	CAPTURE_ONLY,       # the pawn's diagonal: enemy pieces only
}

# For _slide_moves: no maximum distance, keep going until something stops it
const UNLIMITED := -1

# Vector2i.UP is (0, -1), because y goes down the screen
# Every pattern here is written from white's point of view (forward = up).
# _slide_moves and _step_moves turn it to face each piece's side (align_to_forward).
const STRAIGHT = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const DIAGONAL = [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const ALL_DIRECTIONS = STRAIGHT + DIAGONAL
const KNIGHT_JUMPS = [Vector2i(1,2), Vector2i(1,-2), Vector2i(-1,2), Vector2i(-1,-2), Vector2i(2,1), Vector2i(2,-1), Vector2i(-2,1), Vector2i(-2,-1)]
const PAWN_MOVES = [Vector2i.UP]
const PAWN_CAPTURE = [Vector2i(1,-1), Vector2i(-1,-1)]
const SIDEWAYS = [Vector2i.LEFT, Vector2i.RIGHT]

# Where the piece on `from` could move, ignoring check (check comes in a later step)
func get_piece_moves(state: GameState, from: Vector2i) -> Array[Move]:
	var moves: Array[Move] = []
	var piece: PieceData = state.squares.get(from)
	if piece == null:
		return moves
	match piece.type:
		PieceNames.ROOK:
			moves = _slide_moves(state, from, STRAIGHT)
		PieceNames.BISHOP:
			moves = _slide_moves(state, from, DIAGONAL)
		PieceNames.QUEEN:
			moves = _slide_moves(state, from, ALL_DIRECTIONS)
		PieceNames.KING:
			moves = _step_moves(state, from, ALL_DIRECTIONS)
			moves.append_array(_castling_moves(state, from, SIDEWAYS))
		PieceNames.KNIGHT:
			moves = _step_moves(state, from, KNIGHT_JUMPS)
		PieceNames.PAWN:
			var max_steps := 1 if piece.has_moved else 2    # two squares on its first move
			moves = _slide_moves(state, from, PAWN_MOVES, CaptureRule.MOVE_ONLY, max_steps)
			moves.append_array(_step_moves(state, from, PAWN_CAPTURE, CaptureRule.CAPTURE_ONLY))
			moves.append_array(_en_passant_moves(state, from, PAWN_CAPTURE))
	return moves


# The moves the player may actually make. For now that's every piece move;
# the check step will remove moves that leave your own king attacked.
func get_legal_moves(state: GameState, from: Vector2i) -> Array[Move]:
	return get_piece_moves(state, from)


# Plays a move by changing the state. A piece on the target square is
# captured simply by being replaced. The move's extra_moves (castling's rook) and
# extra_captures (en passant's pawn) happen too, so this never needs to know
# which special move it is.
# Don't call this directly to play a move: GameState.play_move() calls it and records
# what changed, for undo. New pieces (like a promoted queen) must be made with
# state.create_piece(), so they get an id.
func apply_move(state: GameState, move: Move) -> void:
	var piece: PieceData = state.squares[move.from]
	var forward: Vector2i = state.sides[piece.side].forward

	# The moving side's double steps can't be taken en passant any more
	_clear_double_step_flags(state, piece.side)

	var all_moves: Array[Move] = [move]
	all_moves.append_array(move.extra_moves)
	_move_pieces(state, all_moves)
	for square in move.extra_captures:
		state.squares[square] = null

	# A pawn's two-square move can be taken en passant until this side moves again
	piece.recently_double_moved = piece.type == PieceNames.PAWN and move.to - move.from == forward * 2
	state.turn = get_next_side(state)


# Moves several pieces at once. It picks them all up first and then puts them down,
# so the order doesn't matter and a piece can land where another one just left
# (castling with the rook 2 squares away: the king lands where the rook was).
func _move_pieces(state: GameState, moves: Array[Move]) -> void:
	var lifted: Array[PieceData] = []
	for move in moves:
		lifted.append(state.squares[move.from])
		state.squares[move.from] = null
	for i in moves.size():
		state.squares[moves[i].to] = lifted[i]
		lifted[i].has_moved = true


func _clear_double_step_flags(state: GameState, side: int) -> void:
	for other: PieceData in state.squares.values():
		if other != null and other.side == side:
			other.recently_double_moved = false


# Whose turn is next: the next side in the list, then back to the first
func get_next_side(state: GameState) -> int:
	return (state.turn + 1) % state.side_count


# Rook, bishop, queen, and the pawn's forward move: keep going in each direction until
# the edge of the board, a piece, or max_distance. Any piece stops the slide;
# capture_rule says whether an enemy piece there can be captured.
func _slide_moves(
	state: GameState,
	from: Vector2i,
	directions: Array,
	capture_rule: CaptureRule = CaptureRule.MOVE_OR_CAPTURE,
	max_distance: int = UNLIMITED
) -> Array[Move]:
	var moves: Array[Move] = []
	var piece: PieceData = state.squares[from]
	var forward: Vector2i = state.sides[piece.side].forward
	for direction: Vector2i in directions:
		var new_direction := align_to_forward(direction, forward)
		var target := from + new_direction
		var distance := 1
		while state.squares.has(target):    # false once we're off the board
			var other: PieceData = state.squares[target]
			if _can_land(piece, other, capture_rule):
				moves.append(Move.new(from, target))
			if other != null or distance == max_distance:
				break    # a piece blocks the rest of this direction, or it has gone far enough
			target += new_direction
			distance += 1
	return moves


# King, knight, and the pawn's diagonal capture: one step or jump in each direction,
# if that square is on the board and the piece may land there
func _step_moves(
	state: GameState,
	from: Vector2i,
	steps: Array,
	capture_rule: CaptureRule = CaptureRule.MOVE_OR_CAPTURE
) -> Array[Move]:
	var moves: Array[Move] = []
	var piece: PieceData = state.squares[from]
	var forward: Vector2i = state.sides[piece.side].forward
	for step: Vector2i in steps:
		var target := from + align_to_forward(step, forward)
		if state.squares.has(target) and _can_land(piece, state.squares[target], capture_rule):
			moves.append(Move.new(from, target))
	return moves


# Castling: the king moves 2 squares towards one of its own rooks, and that rook
# lands next to the king, on the square the king crossed. Both must not have moved,
# and every square between them must be empty (FIDE Laws of Chess, article 3.8).
# Step 4 (check) adds: the king may not be in check, or cross or land on an attacked square.
func _castling_moves(
	state: GameState,
	from: Vector2i,
	directions: Array
) -> Array[Move]:
	var moves: Array[Move] = []
	var piece: PieceData = state.squares[from]
	if piece.has_moved:
		return moves
	var forward: Vector2i = state.sides[piece.side].forward
	for direction: Vector2i in directions:
		var new_direction := align_to_forward(direction, forward)
		var target := from + new_direction
		var distance := 1
		while state.squares.has(target):    # false once we're off the board
			var other: PieceData = state.squares[target]
			if other != null:
				var is_own_unmoved_rook := other.type == PieceNames.ROOK and other.side == piece.side and not other.has_moved
				# At least 2 squares away, so the rook really moves. At distance 2 the king
				# lands where the rook was; apply_move picks both up before putting them
				# down, so they can swap like that.
				if is_own_unmoved_rook and distance >= 2:
					var move := Move.new(from, from + new_direction * 2)
					move.extra_moves.append(Move.new(target, from + new_direction))
					moves.append(move)
				break    # the first piece found blocks the rest of this direction
			target += new_direction
			distance += 1
	return moves


# En passant: a diagonal capture move onto an empty square that an enemy pawn skipped
# with its double step, which removes that pawn. That square is where the pawn would be
# if it had only moved one, so this works for every direction (4 players too).
func _en_passant_moves(
	state: GameState,
	from: Vector2i,
	steps: Array
) -> Array[Move]:
	var moves: Array[Move] = []
	var piece: PieceData = state.squares[from]
	var forward: Vector2i = state.sides[piece.side].forward
	for step: Vector2i in steps:
		var target := from + align_to_forward(step, forward)
		if not state.squares.has(target) or not _can_land(piece, state.squares[target], CaptureRule.MOVE_ONLY):
			continue    # off the board, or not empty
		# A pawn of side s that skipped `target` is now one more step along s's forward
		for s in state.sides.size():
			if s == piece.side:
				continue
			var pawn_square: Vector2i = target + state.sides[s].forward
			var other: PieceData = state.squares.get(pawn_square)    # null if empty or off the board
			if other != null and other.side == s and other.type == PieceNames.PAWN and other.recently_double_moved:
				var move := Move.new(from, target)
				move.extra_captures.append(pawn_square)
				moves.append(move)
	return moves


# Whether `piece` may end its move on a square holding `other` (null = empty).
# Shared by every movement helper, so the capture rules live in one place.
func _can_land(piece: PieceData, other: PieceData, capture_rule: CaptureRule) -> bool:
	if other == null:
		return capture_rule != CaptureRule.CAPTURE_ONLY
	return other.side != piece.side and capture_rule != CaptureRule.MOVE_ONLY

# Turns a pattern written for white (forward = up) to face `forward`:
# a quarter turn for a side moving left or right, a half turn for one moving down
func align_to_forward(vec: Vector2i, forward: Vector2i) -> Vector2i:
	var new_x := -vec.x * forward.y - vec.y * forward.x
	var new_y := vec.x * forward.x - vec.y * forward.y
	return Vector2i(new_x, new_y)
