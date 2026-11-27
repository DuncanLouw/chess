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

# How the game stands for the side whose turn it is (see get_game_status)
enum GameStatus {
	PLAYING,      # not in check, and has a legal move
	CHECK,        # in check, but has a move that gets out of it
	CHECKMATE,    # in check, and no legal move: that side has lost
	STALEMATE,    # not in check, but no legal move either: a draw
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

# The usual order of promotion choices; other piece types a variant has come after these
const PROMOTION_ORDER = [PieceNames.QUEEN, PieceNames.ROOK, PieceNames.BISHOP, PieceNames.KNIGHT]


# Where the piece on `from` could move, ignoring check. Attack detection (is_in_check)
# uses this for the enemy's pieces, so it must never ask about check itself.
# Castling isn't here: it depends on check, so get_legal_moves adds it.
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
		PieceNames.KNIGHT:
			moves = _step_moves(state, from, KNIGHT_JUMPS)
		PieceNames.PAWN:
			var max_steps := 1 if piece.has_moved else 2    # two squares on its first move
			moves = _slide_moves(state, from, PAWN_MOVES, CaptureRule.MOVE_ONLY, max_steps)
			moves.append_array(_step_moves(state, from, PAWN_CAPTURE, CaptureRule.CAPTURE_ONLY))
			moves.append_array(_en_passant_moves(state, from, PAWN_CAPTURE))
			moves = _add_promotions(state, moves, state.sides[piece.side].forward)
	return moves


# The moves the player may actually make: the piece's moves (plus castling for a king),
# minus every move that would leave the player's own king attacked.
func get_legal_moves(state: GameState, from: Vector2i) -> Array[Move]:
	var moves := get_piece_moves(state, from)
	var legal_moves : Array[Move] = []
	
	var piece: PieceData = state.squares.get(from)
	if piece != null and piece.type == PieceNames.KING:    # only the king castles
		moves.append_array(_castling_moves(state, from, SIDEWAYS))
	
	# Try every move and keep the ones that don't leave the king attacked
	for move in moves:
		if _leaves_king_safe(state, move):
			legal_moves.append(move)
	return legal_moves


# Whether `side`'s king is attacked: does any enemy piece have a move onto its square?
# Uses get_piece_moves, never get_legal_moves: asking whether the enemy's moves are legal
# would ask about check again, forever. (A pinned enemy piece still gives check, too.)
func is_in_check(state: GameState, side: int) -> bool:
	var enemy_squares : Array[Vector2i] = []
	var found_king := false
	var king_square : Vector2i
	for square in state.squares:
		var piece : PieceData = state.squares[square]
		if piece != null:
			if piece.side != side:
				enemy_squares.append(square)
			elif piece.type == PieceNames.KING:
				king_square = square
				found_king = true
	if not found_king:
		push_error("No king Found")
		return false    # no king can't be in check (a variant without kings needs its own rules)
	for square in enemy_squares:
		var moves := get_piece_moves(state, square)
		for move in moves:
			if move.to == king_square:
				return true
	return false


# Plays the move on the real state, asks whether the mover's king is attacked, and puts
# everything back with the snapshot. Not with play_move + undo: play_move would drop
# the undone moves, so clicking a piece after undoing would wipe out redo.
func _leaves_king_safe(state: GameState, move: Move) -> bool:
	var snapshot := state.take_snapshot()
	var side := state.squares[move.from].side    # before apply_move: afterwards move.from is empty
	apply_move(state, move)
	var is_king_safe := not is_in_check(state, side)
	state.restore_snapshot(snapshot)
	return is_king_safe


# Whether `side` can make at least one legal move. It stops at the first piece that can,
# so it's quick in normal positions; only a checkmate or stalemate tries every piece.
func has_a_legal_move(state: GameState, side: int) -> bool:
	for square in state.squares:
		var piece : PieceData = state.squares[square]
		if piece != null and piece.side == side:
			var moves := get_legal_moves(state, square)
			if not moves.is_empty():
				return true
	return false


# How the game stands for the side whose turn it is. main.gd calls this after every
# move, undo and redo. Variants that end differently (4-player, King of the Hill)
# override it.
func get_game_status(state: GameState) -> GameStatus:
	var is_current_side_in_check := is_in_check(state, state.turn)
	var no_legal_moves := not has_a_legal_move(state, state.turn)
	# Each `true` is one thing wrong, so the patterns read from nothing wrong
	# ([false, false], still playing) to both wrong ([true, true], checkmate), with
	# check and stalemate in between. That's why this is no_legal_moves, not can_move.
	match [is_current_side_in_check, no_legal_moves]:
		[true, true]:
			return GameStatus.CHECKMATE
		[true, false]:
			return GameStatus.CHECK
		[false, true]:
			return GameStatus.STALEMATE
	return GameStatus.PLAYING    # [false, false]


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

	# Promotion: the pawn is replaced by a new piece (a new PieceData with its own id, made
	# with create_piece so undo and redo can find it)
	if move.promote_to != "":
		var promoted := state.create_piece(move.promote_to, piece.side)
		promoted.has_moved = true    # so a promoted rook can't castle
		state.squares[move.to] = promoted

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
# every square between them must be empty, and the king may not be in check or cross
# or land on an attacked square (FIDE Laws of Chess, article 3.8).
# Only call this from get_legal_moves: it asks about check, so calling it from
# get_piece_moves would loop forever through the enemy king's castling.
func _castling_moves(
	state: GameState,
	from: Vector2i,
	directions: Array
) -> Array[Move]:
	var moves: Array[Move] = []
	var piece: PieceData = state.squares[from]
	if piece.has_moved or is_in_check(state, piece.side):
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
			# The square the king crosses may not be attacked: put the king there alone and
			# ask. (Its landing square is checked by get_legal_moves' normal filter.)
			# `distance <= 1` comes first, so the slow test only runs for that one square.
			if distance <= 1 and not _leaves_king_safe(state, Move.new(from, target)):
				break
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


# Promotion: a pawn move that lands on the last square in the pawn's forward direction
# becomes one move per piece type it can turn into (promote_to). main.gd lets the player pick.
func _add_promotions(state: GameState, moves: Array[Move], forward: Vector2i) -> Array[Move]:
	var types := _promotion_types(state)
	if types.is_empty():
		return moves    # a variant with nothing to promote to: the pawn stays a pawn
	var result: Array[Move] = []
	for move in moves:
		if not _is_last_square(state, move.to, forward):
			result.append(move)
			continue
		for type in types:
			var promotion := Move.new(move.from, move.to)
			promotion.extra_captures.append_array(move.extra_captures)
			promotion.promote_to = type
			result.append(promotion)
	return result


# The piece types a pawn can turn into: every piece in the variant except the king and the
# pawn. Queen, rook, bishop and knight first, then any other types the variant has.
func _promotion_types(state: GameState) -> Array[String]:
	var types: Array[String] = []
	var variant_types := state.piece_names.values()
	for type: String in PROMOTION_ORDER:
		if variant_types.has(type):
			types.append(type)
	for type: String in variant_types:
		if type != PieceNames.KING and type != PieceNames.PAWN and not types.has(type):
			types.append(type)
	return types


# Whether no square of the board lies further ahead of `square` in the `forward` direction,
# so a pawn there can't go any further. A hole (xx) with squares behind it isn't the end.
func _is_last_square(state: GameState, square: Vector2i, forward: Vector2i) -> bool:
	var ahead := square + forward
	# A board can't be longer than its number of squares, so that's far enough to look
	for _i in state.squares.size():
		if state.squares.has(ahead):
			return false
		ahead += forward
	return true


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
