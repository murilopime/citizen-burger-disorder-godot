# How to Play

## Controls

| Input | Action |
|---|---|
| WASD / arrows | Move |
| Mouse | Look |
| Shift / Ctrl | Run / walk slowly |
| Hold Q / E | Stretch out the left / right arm |
| Left mouse (with Q) / Right mouse or Alt (with E) | Grab with that hand; release to drop |
| Other hand's grab button, while holding the fire extinguisher | Spray |
| Notepad or page in the hand | It stays there with nothing held down; click that hand's grab button to let go |
| Other hand's grab button, while holding the notepad | Write on it: the cursor shows and the page comes up close |
| While writing | Left mouse draws, right mouse tears the page off into the other hand; click off the page, Esc, Q or E to stop |
| Left mouse, arms in, looking at the whiteboard | Draw on it: left mouse draws, or takes a pen or the eraser from the ledge; right mouse always rubs out; click outside, Esc, Q or E to stop |
| Enter | Online: talk to the others; Enter sends it, Esc drops it |
| Esc | Pause menu (the game keeps running, as in the original) |

Tip: the arm points 30° above where you look (as in the original), so look
down at the counter to reach food lying on it.

## Together

Multiplayer in the main menu: one player chooses how many may play (2 to 8) and
presses Host a Game, the others type that player's address and press Join. The host finds the addresses in the pause
menu (Esc). The game uses UDP port 25001, as the original did, and asks the
router to let it in; if the router does not do that, open the port by hand or
put everybody on Radmin VPN or Hamachi. The host closing the game ends it for
all. In the pause menu the host can also Kick a player, who may come back, or
Ban them: then nobody from that internet address gets in again until the host
lets them back in there or that game is over. Everything is shared: the kitchen, the customers, fire and what is drawn.

## Debug Mode

A switch in the options, off at first. With it on, the ways of the customers
and rats are drawn on the floor (`NavView`): green for who is going in, blue to
a seat, orange for who is going away or passing by, red for rats, with a square
at each corner and a ring at the end. Online only the host sees them.

It also brings a Debug button in the main menu and the pause menu, where those
lines can be switched off, and with a skin preview: choose a picture (or drop one on
the window) to see it on the body that players and customers share, and turn
that with the mouse. When the picture is saved again in a drawing program, the
preview follows. Start from
`godot/assets/Resources/skins/TEMPLATE.png` (256 x 512). It only shows the
picture: nobody wears it in the game.
