[Leia o README em português aqui! / Read the README in Portuguese here!](README.pt-BR.md)

<p align="center"><img src="docs/images/logo.png" alt="Citizen Burger Disorder: Godot Edition" width="520"></p>

# Citizen Burger Disorder: Godot Edition

[![Release](https://img.shields.io/github/v/release/murilopime/citizen-burger-disorder-godot)](https://github.com/murilopime/citizen-burger-disorder-godot/releases)
[![Downloads](https://img.shields.io/github/downloads/murilopime/citizen-burger-disorder-godot/total)](https://github.com/murilopime/citizen-burger-disorder-godot/releases)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478CBF?logo=godotengine&logoColor=white)
![Language: GDScript](https://img.shields.io/badge/language-GDScript-478CBF)
![Platform: Windows x64](https://img.shields.io/badge/platform-Windows%20x64-lightgrey)
![Last commit](https://img.shields.io/github/last-commit/murilopime/citizen-burger-disorder-godot)
![Rats: yes](https://img.shields.io/badge/rats-yes-8B5A2B)

### The silly burger game is back, now in Godot!!

This is a fan port of Citizen Burger Disorder (2014) from Unity 4.5 to Godot 4.8. You run a burger restaurant with two very long arms:
Cook, stack, serve, fight the rats, wash the plates and please, try not to set the kitchen on fire. Play this alone or with up to 8 players!

<p align="center"><img src="docs/images/gameplay.gif" alt="Stacking a burger and serving it" width="640"></p>

It is based on the [restored source](https://github.com/ThisIsNotAPeople/Citizen-Burger-Disorder) of the original game and also the [almost original source](https://github.com/Kritz7/Citizen-Burger-Disorder-Open/tree/main).

## What's Different?

- **Easier Multiplayer:** Since the original servers are long gone, now you can host, while the others type the address and that's it!
- **Smarter customers and rats:** They find their own way now, so no more strange pathfinding through the map.
- **Cool Drawing:** A notepad with pages you can draw and tear off, and also a cool whiteboard. Everybody sees what you draw (sorry).
- **A mirror:** Yeah, now you can see your character on the kitchen sink!!

Want the full list? Check the [update log](CHANGELOG.md).

<p align="center"><img src="docs/images/whiteboard.png" alt="A burger drawn on the whiteboard" width="640"></p>

## Quick Start

### Just Want to Play?

1. Download the latest `CitizenBurgerDisorder.exe` from [Releases](https://github.com/murilopime/citizen-burger-disorder-godot/releases/latest).
2. Open it. There is nothing else necessary to install.
3. If Windows for some reason complains, click **More info** and then **Run anyway**. The game is not signed, because it is really expensive.
4. Click **Play**.

The controls are pretty weird, so here are the basics:

| Keybind | What it f'ing does |
| --- | --- |
| WASD | Walk (Hold Shift to run). |
| Hold Q / E | Stretch out the left / right arm. |
| Left / Right Mouse Button | Hold to grab with that hand. |
| Esc | Pause Menu. The game does not really pause, so be careful! |

To pick something you first stretch the arm and grab, for example: Q+Left Mouse Button or E+Right Mouse Button.

The arm points a bit above where you look, so look down to reach the food on the counter.

### Or Play with Friends?

1. Everybody downloads the latest version of `CitizenBurgerDisorder.exe` from [Releases](https://github.com/murilopime/citizen-burger-disorder-godot/releases/latest).
2. The host clicks **Multiplayer**, sets the number of players and clicks **Host a Game**.
3. The host presses Esc in the game and sends the address to the others.
4. The others click **Multiplayer**, type the address and click **Join**.

Does it not connect? Open the UDP port 25001 in the firewall and in the router of the host, if you can't portforward, use Radmin VPN or Hamachi.

Want to know other controls? Check them on [How to Play](docs/how-to-play.md).

## Development

- [How to Build](docs/development.md): Open `godot/project.godot` in Godot 4.8 and press F5, or make the `.exe`.
- [How to Port a Script](docs/porting.md): The Unity converter and the scripts.
- [How to Test](docs/testing.md)
- [Project State](docs/progress.md)
- [Change Log](CHANGELOG.md)

## Related Projects

| Project | Description |
| --- | --- |
| [Citizen Burger Disorder](https://github.com/ThisIsNotAPeople/Citizen-Burger-Disorder) | The restored Unity source, by Ninter, Stepan-Main and DarKer. This port exists because of it. |
| [Citizen Burger Disorder Open](https://github.com/Kritz7/Citizen-Burger-Disorder-Open) | The original source, released by Kritz himself. |
| [Citizen Burger Disorder (Reverse Engineered)](https://gamejolt.com/games/citizen-burger-disorder-reverse-engineered/471596) | Their page on Game Jolt. |

## License

The code of this port is licensed under the GNU General Public License v3.0. See [LICENSE](LICENSE) for details.

The original game was released by Kritz under [CC0](https://github.com/Kritz7/Citizen-Burger-Disorder-Open/blob/main/LICENSE), and the [Godot AI](https://github.com/hi-godot/godot-ai) plugin in `godot/addons/godot_ai/` is under the MIT license.

The Eras fonts and the music are not ours, and our license does not cover them.

## Disclaimer

Citizen Burger Disorder was created by Kritz (Nick Blackburn). This port is unofficial and made by fans. Kritz does not endorse it and has nothing to do with it.

## AI Disclaimer

This port was made with the help of Claude Code.
