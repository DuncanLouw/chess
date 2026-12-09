# Chess (working title)

Chess made in Godot, built so that rule variants are easy to add. A variant is a data file with the board layout and the players; the rules are small functions a variant can override. The goal is variants such as atomic ("nuke") chess, 4-player chess, King of the Hill and games with fewer pieces.

> **Status: playable demo.** Standard chess plays by the full rules except the draw rules (see [Known limits](#known-limits)). A 4-player board is included, still using the 2-player rules.

*Standard chess: tap a piece to see its moves, and the text shows whose turn it is. Scholar's mate ends the game: "Checkmate! Black loses".*

![Playing standard chess: moves shown as dots, the turn shown in text, and Scholar's mate ending in checkmate](docs/Chess-1.gif)

## What works

- **All standard moves:** every piece, castling, en passant, and promotion with a choice of piece.
- **Check, checkmate and stalemate:** moves that would leave your own king attacked aren't offered, castling isn't allowed in, through or into check, and the game ends on checkmate or stalemate.
- **Undo and redo** for every move, including castling, en passant and promotion. Each move records what it changed, so going back never replays the rules.
- **Any board shape:** layouts of any size, with squares left out (holes, cut corners). The board scales to fit the window.
- **Any number of sides,** each moving in its own direction (up, down, left or right), with its own colours.
- **Variant menu:** every variant in the `variants/` folder shows up automatically.
- **Desktop and Android:** tap works like click; tested on a low-end phone.

*Test Check: the king can't castle short, because the knight attacks the square it would cross, but castling long works. The bishop is pinned to the king, so it has no moves at all.*

![The Test Check variant: the king's moves leave out the attacked square and short castling, long castling works, and the pinned bishop has no moves](docs/Chess-2.gif)

*Promotion: when a pawn reaches the end, a menu asks what it becomes. Undo goes back so the same move can be tried as a queen, bishop or knight.*

![A pawn reaching the last row and becoming a queen, a bishop and a knight in turn, using Undo in between](docs/Chess-4.gif)

## Variants included

| Variant | What it shows |
| --- | --- |
| Standard Chess | Normal chess |
| 4 Player Chess (2P-Rules) | A 14 × 14 board with the corners cut and four sides moving in four directions. Uses the 2-player rules for now |
| Test Check | A small position for testing pins, check and castling through check |
| Test No Pawns | Standard chess without pawns: an open board for testing how pieces move |
| Test Only Knights | One knight each and no kings: was used to time how fast the board updates |
| Test File Size (No-Rules) | A variant with no rules set: the game refuses to start it and says so |

The test variants are kept on purpose: they're how each rule was checked while building it.

*4 Player Chess: each side's pawns move in their own direction, and turns go Red → Blue → Yellow → Green.*

![The 4-player board: red, blue, yellow and green pawns each moving in their own direction, one side after another](docs/Chess-3.gif)

## How to play

- **Click or tap a piece** of the side whose turn it is. Dots show where it can move; a red square is a capture.
- **Click or tap a marked square** to move there. When a pawn reaches the end, a menu asks which piece it becomes.
- **Undo / Redo** step through the moves. **Reset** starts the same variant again. **Refresh** rebuilds the pieces on screen from the game state.
- **The variant menu** starts a new game of another variant.
- The text under the buttons says whose turn it is, check, checkmate or stalemate.

## Making a variant

1. In Godot, duplicate `variants/standard.tres` and open the copy in the Inspector.
2. **Display Name:** the name in the variant menu.
3. **Sides,** in turn order. Each has a **letter** (used in the layout), a **display name**, a **forward** direction (`(0, -1)` = up, `(0, 1)` = down, `(1, 0)` = right, `(-1, 0)` = left) and its **colours**.
4. **Layout:** one line per row, one code per square, separated by spaces:
   - two letters for a piece: the side's letter, then the piece's letter, e.g. `wK` (white king), `bP` (black pawn)
   - `..` for an empty square
   - `xx` for no square at all (a hole or a cut corner)
5. **Piece Names** maps the piece letters to piece types (`K` → king, `Q` → queen, ...).

Save it in `variants/` and it appears in the menu. For example, a small board:

```
xx bR bK bR xx
.. bP bP bP ..
.. .. .. .. ..
.. wP wP wP ..
xx wR wK wR xx
```

A variant with different rules gets its own Rules script that extends `rules.gd` and overrides only the functions that change.

## How it's built

- **GameState** is the whole game as data: what's on each square, whose turn it is, and the move history.
- **Rules** decide which moves exist and what a move does. They never store the game, so check detection can try a move on the real state and put it back.
- **Board** only shows a state and reports clicks; it never changes the game.
- **Variants** are data files (`.tres`) that hold the layout, the sides and which Rules to use.

Check detection plays each candidate move, asks whether any enemy piece could then reach your king, and takes the move back with a snapshot. Movement patterns are written from white's point of view and turned to face each side's forward direction, which is what makes the 4-player board work without extra code.

The full design notes, decisions and build history are in [project_guide.md](project_guide.md).

## Known limits

- **No draws by repetition, by the 50-move rule, or when neither side can checkmate** (for example king against king). Players can agree on these and use Reset.
- **4-player chess uses the 2-player rules:** a checkmate ends the game for everyone instead of knocking one player out.
- No computer opponent and no online play: it's for players sharing one device.
- The interface is functional, not polished.

## Running it

1. Install [Godot 4.7](https://godotengine.org/).
2. In Godot's Project Manager, choose **Import** and select `project.godot` from this folder.
3. Press **F5** to run.

The vector art plugin is already included in `addons/`, so nothing else needs installing.

The pieces are vector art, drawn in Inkscape and imported with the Scalable Vector Shapes 2D plugin, so they stay sharp at any size. One drawing per piece type is used for every side, and each side's colours are applied in the game.

## Made with AI assistance

I designed this game and wrote code for it myself, with Claude (an AI assistant by Anthropic) as a coding helper: it explained how Godot does things, reviewed my code, and wrote some parts on request, for example undo and redo, promotion, the menus and much of the documentation. The commit messages say who wrote what, and [project_guide.md](project_guide.md) records the design decisions and reviews along the way.

## Credits

- Made with [Godot Engine](https://godotengine.org/) (MIT license, see [godotengine.org/license](https://godotengine.org/license)).
- [Scalable Vector Shapes 2D](https://github.com/Teaching-myself-Godot/ez-curved-lines-2d) by René van der Ark, Mark Hedberg and contributors (MIT license), included in `addons/curved_lines_2d/`.
- Piece art drawn by me in Inkscape, based on the chess piece diagrams by Cburnett on Wikimedia Commons (as used in Wikipedia's [Chess piece](https://en.wikipedia.org/wiki/Chess_piece) article), under the BSD license. See [CREDITS.md](CREDITS.md).

## License

My code and art are under the [Prosperity Public License 3.0.0](LICENSE.md):

- **Free for noncommercial use:** personal projects, hobbies, study, and noncommercial organisations such as charities and schools.
- **Commercial use:** a free 30-day trial. After that, a commercial licence is needed.

**Also allowed, no need to ask:**

- Any kind of teaching or education, including at schools that charge fees and in paid courses.
- Showing or covering the project in videos or streams that earn money, such as on YouTube.

**Contact me for a commercial licence:** duncan.louw4@gmail.com

The plugin in `addons/` keeps its own MIT license, and the original piece designs remain Cburnett's under his licenses (see [CREDITS.md](CREDITS.md)).
