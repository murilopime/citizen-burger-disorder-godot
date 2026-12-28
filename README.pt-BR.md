[Read the README in English here! / Leia o README em inglês aqui!](README.md)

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

### O jogo bobo de hambúrguer voltou, agora na Godot!!

Este é um port de fã do Citizen Burger Disorder (2014), da Unity 4.5 para a Godot 4.8. Você cuida de uma hamburgueria com dois braços compridos demais:
Cozinhe, monte, sirva, brigue com os ratos, lave os pratos e, por favor, tente não botar fogo na cozinha. Jogue sozinho ou com até 8 jogadores!

<p align="center"><img src="docs/images/gameplay.gif" alt="Montando um hambúrguer e servindo" width="640"></p>

Ele se baseia no [código restaurado](https://github.com/ThisIsNotAPeople/Citizen-Burger-Disorder) do jogo original e também no [código quase original](https://github.com/Kritz7/Citizen-Burger-Disorder-Open/tree/main).

## O Que Mudou?

- **Multiplayer mais fácil:** Como os servidores originais já eram faz tempo, agora você mesmo cria a partida, os outros digitam o endereço e pronto!
- **Clientes e ratos mais espertos:** Eles acham o próprio caminho, então chega de andar por uns lugares estranhos do mapa.
- **Desenhos:** Um bloco de notas com folhas que dá para desenhar e arrancar, e também um quadro branco muitooo legal. Todo mundo vê o que você desenha (foi mal).
- **Um espelho:** Yup, agora dá para ver o seu personagem na pia da cozinha!!

Quer ver a lista completa? Veja o [log de atualização](CHANGELOG.md).

<p align="center"><img src="docs/images/whiteboard.png" alt="Um hambúrguer desenhado no quadro branco" width="640"></p>

## Início Rápido

### Só Quer Jogar?

1. Baixe o `CitizenBurgerDisorder.exe` mais recente em [Releases](https://github.com/murilopime/citizen-burger-disorder-godot/releases/latest).
2. Abra. Não precisa instalar mais nada.
3. Se o Windows reclamar por algum motivo, clique em **Mais informações** e depois em **Executar assim mesmo**. O jogo não tem assinatura digital, porque isso é caro pra caramba.
4. Clique em **Play**.

Os controles são bem estranhos, então aqui vai o básico:

| Tecla | Que bomba ela faz |
| --- | --- |
| WASD | Anda (segure Shift para correr). |
| Segurar Q / E | Estica o braço esquerdo / direito. |
| Botão esquerdo / direito do mouse | Segure para agarrar com aquela mão. |
| Esc | Menu de pausa. O jogo não pausa de verdade, então cuidado! |

Para pegar alguma coisa, primeiro estique o braço e depois agarre. Por exemplo: Q + botão esquerdo do mouse, ou E + botão direito do mouse.

O braço aponta um pouco acima de onde você olha, então olhe para baixo para pegar a comida no balcão.

### Ou Jogar com os Amigos?

1. Todo mundo baixa a versão mais recente do `CitizenBurgerDisorder.exe` em [Releases](https://github.com/murilopime/citizen-burger-disorder-godot/releases/latest).
2. Quem vai criar a partida clica em **Multiplayer**, escolhe o número de jogadores e clica em **Host a Game**.
3. Na partida, essa pessoa aperta Esc e passa o endereço para os outros.
4. Os outros clicam em **Multiplayer**, digitam o endereço e clicam em **Join**.

Não conectou? Abra a porta UDP 25001 no firewall e no roteador de quem criou a partida. Se não der para abrir a porta, use o Radmin VPN ou o Hamachi.

Quer saber os outros controles? Veja em [Como Jogar](docs/how-to-play.md) (em inglês).

## Desenvolvimento

Lembrando que esses documentos estão em inglês.

- [Como Compilar](docs/development.md): Abra `godot/project.godot` na Godot 4.8 e aperte F5, ou gere o `.exe`.
- [Como Portar um Script](docs/porting.md): O conversor da Unity e os scripts.
- [Como Testar](docs/testing.md)
- [Estado do Projeto](docs/progress.md)
- [Log de Atualização](CHANGELOG.md)

## Projetos Relacionados

| Projeto | Descrição |
| --- | --- |
| [Citizen Burger Disorder](https://github.com/ThisIsNotAPeople/Citizen-Burger-Disorder) | O código da Unity restaurado, por Ninter, Stepan-Main e DarKer. Este port existe por causa dele. |
| [Citizen Burger Disorder Open](https://github.com/Kritz7/Citizen-Burger-Disorder-Open) | O código original, liberado pelo próprio Kritz. |
| [Citizen Burger Disorder (Reverse Engineered)](https://gamejolt.com/games/citizen-burger-disorder-reverse-engineered/471596) | A página deles no Game Jolt. |

## Licença

O código deste port está licenciado sob a GNU General Public License v3.0. Veja [LICENSE](LICENSE) para detalhes.

O jogo original foi liberado pelo Kritz em [CC0](https://github.com/Kritz7/Citizen-Burger-Disorder-Open/blob/main/LICENSE), e o plugin [Godot AI](https://github.com/hi-godot/godot-ai), em `godot/addons/godot_ai/`, usa a licença MIT.

As fontes Eras e a música não são nossas, e nossa licença não cobre esses arquivos.

## Aviso

O Citizen Burger Disorder foi criado por Kritz (Nick Blackburn). Este port não é oficial e é feito por fãs. O Kritz não endossa nem tem nada a ver com ele.

## Aviso de IA

Este port foi feito com a ajuda do Claude Code.
