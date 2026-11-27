extends Node2D
## Runs the game: starts a variant, turns clicks into moves, and keeps the screen (board,
## status label and menus) up to date. The rules decide what's allowed; GameState remembers.

# Every variant file in this folder is listed in the variant menu
const VARIANT_FOLDER := "res://variants/"

@export var variant: ChessVariant    # the variant the game starts with

var state := GameState.new()
var rules: Rules
var legal_moves: Array[Move] = []    # the selected piece's moves (empty when nothing is selected)
var status := Rules.GameStatus.PLAYING    # updated after every move, undo and redo
var variants: Array[ChessVariant] = []    # every variant found, in the variant menu's order
var promotion_moves: Array[Move] = []    # while choosing a promotion: one move per piece type

@onready var board: Board = $BoardArea/Board    # the Board node, fetched once the scene is ready
@onready var status_label: Label = $GameStatus    # shows whose turn it is, check, checkmate, ...
@onready var variant_menu: OptionButton = $VariantMenu    # lists every variant found
@onready var promotion_menu: OptionButton = $PromotionMenu    # appears when a pawn reaches the end


func _ready() -> void:
	board.square_clicked.connect(_on_board_square_clicked)    # run that function on every click
	# The lists that open from the menus have their own font size; make them readable
	variant_menu.get_popup().add_theme_font_size_override("font_size", 32)
	promotion_menu.get_popup().add_theme_font_size_override("font_size", 32)
	promotion_menu.hide()
	_fill_variant_menu()
	_start_game(variant)


# Runs every time the Board reports a clicked or tapped square
func _on_board_square_clicked(square: Vector2i) -> void:
	_close_promotion_menu()    # clicking the board cancels an unfinished promotion choice

	# The game is over: no more moves (undo and redo still work)
	if status == Rules.GameStatus.CHECKMATE or status == Rules.GameStatus.STALEMATE:
		return

	# 1. The selected piece can move to this square: play that move. A promotion gives
	#    several moves to the same square (one per piece type), so the player picks one.
	var moves_here: Array[Move] = []
	for move in legal_moves:
		if move.to == square:
			moves_here.append(move)
	if moves_here.size() == 1:
		_play(moves_here[0])
		return
	if moves_here.size() > 1:
		_open_promotion_menu(moves_here)
		return

	# 2. One of the current player's own pieces: select it and show its moves
	var piece: PieceData = state.squares.get(square)    # null if empty or off the board
	if piece != null and piece.side == state.turn:
		legal_moves = rules.get_legal_moves(state, square)
		board.show_moves(square, legal_moves)
		return

	# 3. Anything else: deselect
	_deselect()


# The variant menu: start a new game of the chosen variant
func _on_variant_menu_item_selected(index: int) -> void:
	_start_game(variants[index])


# The player picked a piece in the promotion menu (index 0 is the "Promote to..." title)
func _on_promotion_menu_item_selected(index: int) -> void:
	if index == 0 or index > promotion_moves.size():
		return
	var move := promotion_moves[index - 1]
	_close_promotion_menu()
	_play(move)


# The Reset button: starts a new game of the same variant
func _on_reset_button_pressed() -> void:
	_start_game(variant)


# The Refresh button: rebuilds all piece nodes from the state, in case anything looks wrong
func _on_refresh_button_pressed() -> void:
	_deselect()
	board.show_state(state, variant)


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


# Starts a new game of `new_variant`: its rules, its layout, an empty history.
# Used at the start, by Reset and by the variant menu.
func _start_game(new_variant: ChessVariant) -> void:
	if new_variant == null or new_variant.rules == null:
		push_error("This variant has no Rules set, so it can't be played.")
		status_label.text = "That variant has no rules"
	else:
		variant = new_variant
		rules = variant.rules
		_deselect()
		state.load_layout(variant)
		board.show_state(state, variant)
		_update_status()
	_select_in_variant_menu(variant)    # the menu always shows the variant being played


# Plays a move: the rules play it, the state records it for undo, and the screen follows
func _play(move: Move) -> void:
	state.play_move(rules, move)
	_deselect()
	board.update_pieces(state, variant)
	_update_status()


func _deselect() -> void:
	legal_moves = []
	board.clear_moves()
	_close_promotion_menu()


# Asks the rules how the game stands for the side to move, and shows it in the label.
# (The label's text can be changed from code like any other property.)
func _update_status() -> void:
	if rules == null:
		return    # no game has started (the starting variant has no rules)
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


# Finds every variant file in VARIANT_FOLDER and lists it in the variant menu.
# ResourceLoader.list_directory also works in exported games (Android), where Godot
# renames resource files; listing the folder's files directly wouldn't find them there.
func _fill_variant_menu() -> void:
	variant_menu.clear()
	variants.clear()
	for file in ResourceLoader.list_directory(VARIANT_FOLDER):
		if file.get_extension() != "tres" and file.get_extension() != "res":
			continue    # a subfolder or another kind of file
		var found := load(VARIANT_FOLDER + file) as ChessVariant
		if found == null:
			continue    # a resource, but not a variant
		variants.append(found)
		variant_menu.add_item(found.display_name if found.display_name != "" else file.get_basename())


# Selects `shown` in the variant menu. load() hands out the same object for the same file,
# so the variant set in the Inspector is found in the list.
func _select_in_variant_menu(shown: ChessVariant) -> void:
	var index := variants.find(shown)
	if index != -1:
		variant_menu.select(index)


# A pawn reached the end: list the pieces it can become (one move each) and let the
# player pick. The first line is only a title, so picking any piece counts as a change.
func _open_promotion_menu(moves: Array[Move]) -> void:
	promotion_moves = moves
	promotion_menu.clear()
	promotion_menu.add_item("Promote to...")
	promotion_menu.set_item_disabled(0, true)
	for move in moves:
		promotion_menu.add_item(move.promote_to.capitalize())
	promotion_menu.select(0)
	promotion_menu.show()
	promotion_menu.show_popup()    # opens the list straight away


func _close_promotion_menu() -> void:
	promotion_moves = []
	promotion_menu.hide()
