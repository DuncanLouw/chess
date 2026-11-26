extends Node2D

@export var variant: ChessVariant

var state := GameState.new()
var rules: Rules
var legal_moves: Array[Move] = []    # the selected piece's moves (empty when nothing is selected)
var status := Rules.GameStatus.PLAYING    # updated after every move, undo and redo

@onready var board: Board = $BoardArea/Board    # the Board node, fetched once the scene is ready
@onready var status_label: Label = $GameStatus    # shows whose turn it is, check, checkmate, ...


func _ready() -> void:
	if variant.rules == null:
		push_error("The variant '%s' has no Rules set, so the game won't start." % variant.display_name)
		return
	rules = variant.rules
	state.load_layout(variant)
	board.show_state(state, variant)
	board.square_clicked.connect(_on_board_square_clicked)    # run that function on every click
	_update_status()


# Runs every time the Board reports a clicked or tapped square
func _on_board_square_clicked(square: Vector2i) -> void:
	# The game is over: no more moves (undo and redo still work)
	if status == Rules.GameStatus.CHECKMATE or status == Rules.GameStatus.STALEMATE:
		return

	# 1. One of the selected piece's moves goes to this square: play it
	for move in legal_moves:
		if move.to == square:
			state.play_move(rules, move)    # the rules play it, the state records it for undo
			_deselect()
			board.update_pieces(state, variant)
			_update_status()
			return

	# 2. One of the current player's own pieces: select it and show its moves
	var piece: PieceData = state.squares.get(square)    # null if empty or off the board
	if piece != null and piece.side == state.turn:
		legal_moves = rules.get_legal_moves(state, square)
		board.show_moves(square, legal_moves)
		return

	# 3. Anything else: deselect
	_deselect()


func _deselect() -> void:
	legal_moves = []
	board.clear_moves()


# Asks the rules how the game stands for the side to move, and shows it in the label.
# (The label's text can be changed from code like any other property.)
func _update_status() -> void:
	status = rules.get_game_status(state)
	var side_name := _side_name(state.turn)
	match status:
		Rules.GameStatus.PLAYING:
			status_label.text = "%s to move" % side_name
		Rules.GameStatus.CHECK:
			status_label.text = "%s is in check" % side_name
		Rules.GameStatus.CHECKMATE:
			status_label.text = "Checkmate! %s loses" % side_name
		Rules.GameStatus.STALEMATE:
			status_label.text = "Stalemate: a draw"


# A side's name for messages: its display_name, or its letter if it has no name yet
func _side_name(side_index: int) -> String:
	var side: Side = variant.sides[side_index]
	return side.display_name if side.display_name != "" else side.letter


# The Refresh button: rebuilds all piece nodes from the state, in case anything looks wrong
func _on_refresh_button_pressed() -> void:
	_deselect()
	board.show_state(state, variant)


# The Reset button: starts a new game from the variant's layout
func _on_reset_button_pressed() -> void:
	_deselect()
	state.load_layout(variant)
	board.show_state(state, variant)
	_update_status()


# The Undo button: takes back the last move (does nothing if there's none)
func _on_undo_button_pressed() -> void:
	state.undo()
	_deselect()
	board.update_pieces(state, variant)
	_update_status()


# The Redo button: plays the last undone move again (does nothing if there's none)
func _on_redo_button_pressed() -> void:
	state.redo()
	_deselect()
	board.update_pieces(state, variant)
	_update_status()
