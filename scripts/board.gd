class_name Board
extends Node2D
## Shows a GameState: draws the squares and the highlights, keeps one node per piece,
## and reports clicks. It never changes the game itself; main.gd and the rules do that.

# Sent when a square is clicked or tapped. The Board only reports it;
# main.gd decides what happens.
signal square_clicked(square: Vector2i)

# The size of one square in the board's own coordinates. The whole board is scaled
# afterwards to fit its area (fit_to_area), so this only sets the proportions.
const SQUARE_SIZE := 100

@export var piece_scale := 0.9    # pieces are a bit smaller than their square
@export var light_color := Color("#f0d9b5")
@export var dark_color := Color("#b58863")
@export var selected_color := Color(1.0, 0.85, 0.2, 0.5)    # the selected piece's square
@export var move_color := Color(0.0, 0.0, 0.0, 0.25)        # dots on squares it can move to
@export var capture_color := Color(0.8, 0.1, 0.1, 0.4)      # squares where it can capture

# Which node shows which piece. The key is the piece's PieceData: apply_move moves
# that same object around the board, so its node can simply follow it.
var piece_nodes: Dictionary[PieceData, Piece] = {}

# The state currently shown: which squares to draw, how big the board is, and what's
# on the squares (to tell captures apart from normal moves in the highlights)
var shown_state: GameState

# What to highlight: the selected square and the selected piece's moves
var has_selection := false
var selected_square := Vector2i.ZERO
var shown_moves: Array[Move] = []


func _ready() -> void:
	# Inside a Control (the BoardArea), the board fills that area, and fits again
	# whenever the area changes size
	var area := get_parent() as Control
	if area != null:
		area.resized.connect(fit_to_area)


# Godot calls this when the board needs drawing (after queue_redraw()). Everything drawn
# here appears under the pieces, because the pieces are child nodes.
func _draw() -> void:
	if shown_state == null:
		return    # Godot draws once when the board enters the scene, before any state is shown
	_draw_layout()
	if has_selection:
		_draw_highlights()


# Clicks and taps. Godot sends a tap on a touch screen as a left mouse click,
# so this handles both.
func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton    # null if this isn't a mouse button event
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	# Converts the click position into this node's own coordinates, so it works
	# wherever the board is placed, however it's scaled, and however the window is scaled
	var local_click := make_input_local(click) as InputEventMouseButton
	square_clicked.emit(position_to_square(local_click.position))


# Shows a whole new state: rebuilds every piece node from scratch, fits the board to its
# area and redraws the squares. Slow (~125 ms for a full board), so it's only for the
# start, Reset, Refresh and new layouts. After a move, use update_pieces() instead.
func show_state(state: GameState, variant: ChessVariant) -> void:
	for node in piece_nodes.values():
		node.queue_free()    # deletes the node safely at the end of this frame
	piece_nodes.clear()
	update_pieces(state, variant)
	fit_to_area()     # a new layout can have a different size
	queue_redraw()    # ... and different squares


# Makes the piece nodes match the state, changing only what's different: pieces that
# moved get their node moved, captured pieces lose their node, and only new pieces
# (like a promoted pawn) get a new node. It works for every kind of move without
# needing to know what happened.
func update_pieces(state: GameState, variant: ChessVariant) -> void:
	shown_state = state
	var on_board: Dictionary[PieceData, bool] = {}    # every piece still on the board

	for square: Vector2i in state.squares:
		var piece_data: PieceData = state.squares[square]
		if piece_data == null:
			continue
		on_board[piece_data] = true
		if piece_nodes.has(piece_data):
			piece_nodes[piece_data].position = square_to_position(square)    # moved, or stayed put
		else:
			add_piece(square, piece_data, variant)    # a new piece

	# Pieces that are no longer on the board were captured: delete their nodes.
	# (.keys() gives a copy, so erasing inside the loop is safe.)
	for piece_data: PieceData in piece_nodes.keys():
		if not on_board.has(piece_data):
			piece_nodes[piece_data].queue_free()
			piece_nodes.erase(piece_data)


# Creates the node for one piece and puts it on its square
func add_piece(square: Vector2i, piece_data: PieceData, variant: ChessVariant) -> void:
	var path := "res://scenes/pieces/%s.tscn" % piece_data.type
	if not ResourceLoader.exists(path):    # gives a clear error instead of a crash
		push_error("No scene for piece type '%s' (%s)" % [piece_data.type, path])
		return
	var piece: Piece = load(path).instantiate()

	var side: Side = variant.sides[piece_data.side]
	piece.set_colors(side.fill_color, side.outline_color)
	piece.position = square_to_position(square)
	piece.scale = Vector2.ONE * piece_scale
	$Pieces.add_child(piece)
	piece_nodes[piece_data] = piece


# Scales and centres the board so it fills its parent Control without stretching
func fit_to_area() -> void:
	var area := get_parent() as Control
	if area == null or shown_state == null:
		return
	# The board's size in squares: the furthest square each way (layouts start at (0, 0))
	var size_in_squares := Vector2i.ZERO
	for square: Vector2i in shown_state.squares:
		size_in_squares.x = maxi(size_in_squares.x, square.x + 1)
		size_in_squares.y = maxi(size_in_squares.y, square.y + 1)
	if size_in_squares == Vector2i.ZERO:
		return
	var board_size := Vector2(size_in_squares) * SQUARE_SIZE
	# The smaller of the two ratios, so the board fits both ways without stretching
	var fit := minf(area.size.x / board_size.x, area.size.y / board_size.y)
	scale = Vector2.ONE * fit
	position = (area.size - board_size * fit) / 2.0


# Highlights the selected square and where its piece can move
func show_moves(from: Vector2i, moves: Array[Move]) -> void:
	has_selection = true
	selected_square = from
	shown_moves = moves
	queue_redraw()    # asks Godot to run _draw() again


# Removes the selection and the move marks
func clear_moves() -> void:
	has_selection = false
	shown_moves = []
	queue_redraw()


# Converts a square like (4, 7) into the position of its centre, in the board's coordinates
func square_to_position(square: Vector2i) -> Vector2:
	return (Vector2(square) + Vector2(0.5, 0.5)) * SQUARE_SIZE


# The rectangle a square covers, for drawing
func square_to_rect(square: Vector2i) -> Rect2:
	return Rect2(Vector2(square) * SQUARE_SIZE, Vector2.ONE * SQUARE_SIZE)


# The reverse of square_to_position: which square a point on the board is in
func position_to_square(point: Vector2) -> Vector2i:
	return Vector2i((point / SQUARE_SIZE).floor())


# Draws every square of the shown state. Squares that aren't part of the board ("xx" in
# a layout) aren't in state.squares, so they're simply not drawn: the background shows.
func _draw_layout() -> void:
	for square: Vector2i in shown_state.squares:
		_draw_square(square)


# One square, light or dark like a chessboard
func _draw_square(square: Vector2i) -> void:
	var color: Color = light_color if (square.x + square.y) % 2 == 0 else dark_color
	draw_rect(square_to_rect(square), color)


# The selected piece's square, and where it can go: a dot on empty squares, a tinted
# square where it can capture (the tint shows around the piece, which is drawn on top)
func _draw_highlights() -> void:
	draw_rect(square_to_rect(selected_square), selected_color)

	var mover: PieceData = shown_state.squares.get(selected_square)
	var drawn: Dictionary[Vector2i, bool] = {}    # squares already marked
	for move in shown_moves:
		# A promotion gives several moves to the same square (one per piece type): mark it once,
		# or the see-through colours would stack up and look darker
		if drawn.has(move.to):
			continue
		drawn[move.to] = true
		var target: PieceData = shown_state.squares.get(move.to)
		var is_capture := (target != null and target.side != mover.side) or not move.extra_captures.is_empty()
		if is_capture:
			draw_rect(square_to_rect(move.to), capture_color)
		elif target != null:
			# A move onto your own piece (castling onto the rook's square): a dot would
			# be hidden under the piece, so the whole square is tinted instead
			draw_rect(square_to_rect(move.to), move_color)
		else:
			draw_circle(square_to_position(move.to), SQUARE_SIZE * 0.15, move_color)
