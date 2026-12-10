# HIT☆THE TA!

A two-player 2D arcade game written in Verilog for the Digilent Nexys A7-100T FPGA board. Two breadboard paddles bounce a TA's face across the screen, five circuit-themed power-ups change the match, and the player with the higher score when the timer reaches 00:00 wins.

**CPE 222: Digital Electronics and Logic Design, Term Project 1/2026**

King Mongkut's University of Technology Thonburi (KMUTT), Department of Computer Engineering

Submitted to Prof. Suthathip Maneewongvatana

**Group 9**

| Name | Student ID |
| --- | --- |
| Leonora Shrestha | 68070503404 |
| Phung Ngoc Minh Anh Le | 68070503462 |
| Koshen Lille Del Mundo Escanlar | 68070503493 |
| Ravin Paul Falcasantos Chavez | 69540460048 |

**Demo video:** [Watch the demo](https://drive.google.com/file/d/1yh9LeyoujbfAIEzu7Gyfb5i9YYk-UFpf/view?usp=drivesdk)

**Final report:** https://drive.google.com/file/d/1AOcqblHPgJ1yEMtT-M_6VF-yOwdxznGZ/view?usp=sharing


<img width="637" height="479" alt="Screenshot 2026-12-09 at 16 48 30" src="https://github.com/user-attachments/assets/55dc4528-03b8-4061-8460-7e28d843e46e" />


---

## Features

- 640×480 VGA output at 60 Hz
- Finite state machine with START, PLAY, PAUSE and GAME_OVER states
- 1:30 match timer and scores up to 99, shown on the 8-digit 7-segment display
- Four TAs to choose from (P'F, P'Peem, P'Ping and P'Prince), each with a default face and two expressions. The expression changes when a paddle hits the TA
- Five power-ups: resistor, LED, coffee, op amp and burned IC
- Pixel-art sprites and background stored in memory (`.mem` files)
- RGB LEDs flash on hits, goals and power-up pickups
- All game logic runs in hardware. The design has no processor and no software

## Requirements

| Item | Details |
| --- | --- |
| Board | Digilent Nexys A7-100T |
| Software | Xilinx Vivado 2024.2 |
| Display | VGA monitor and VGA cable |
| Input | Wired USB keyboard (see the keyboard note below) |
| Cable | Micro-USB cable for programming the board |

**Keyboard note.** The USB port of the Nexys A7 does not work with every keyboard. It works with most standard keyboards, but some gaming keyboards are not recognized: the keyboard lights up, but the board ignores the keys. If the keys do not respond, try a different keyboard.

## How to Build and Run

1. Clone the repository:
   ```
   git clone https://github.com/leon0ra/G09---HIT-THE-TA---CPE222---Digital-Electronics-and-Logic-Design-Project---3rdSem.git
   cd G09---HIT-THE-TA---CPE222---Digital-Electronics-and-Logic-Design-Project---3rdSem
   ```
2. Open Vivado and create a new RTL project. Choose the part **XC7A100T-1CSG324C**, or select the Nexys A7-100T board.
3. Add all Verilog files (`.v`) as design sources, except `tb_game_engine_fsm.v`, which is a testbench and is added as a simulation source.
4. Add all `.mem` files as design sources, so that the sprite and background memories can be loaded. Keep the file names exactly as they are, because the Verilog code refers to them by name.
5. Add `nexys_a7.xdc` as the constraints file.
6. Set `top_module` as the top module.
7. Run **Synthesis**, **Implementation** and **Generate Bitstream**.
8. Connect the monitor to the VGA port and the keyboard to the USB HOST port, then power on the board.
9. Open **Hardware Manager**, connect to the board and program the device with the generated bitstream.

## How to Play

Two players share one screen. Player 1 plays with the buttons and switches on the board, and Player 2 plays with the keyboard. Player 1 controls the left paddle and Player 2 controls the right paddle. A player scores by hitting the TA with their paddle. The match lasts 1 minute 30 seconds.

| Action | Player 1 (board) | Player 2 (keyboard) |
| --- | --- | --- |
| Move paddle up and down | BTNU and BTND | W and S |
| Choose the TA | BTNL and BTNR | A and D |
| Start the game | SW[0] | Space |
| Pause and resume | SW[0] | Space |
| Reset to the START screen | BTNC | BTNC |

1. On the START screen, either player chooses the TA with the choose buttons or keys.
2. Either player starts the match with the start input.
3. Move the paddle to hit the TA, and collect power-ups by touching them with the paddle.
4. When the timer reaches 00:00, the GAME_OVER screen shows the final scores and the winner.
5. Press BTNC at any time to return to the START screen.

### Power-Ups

| Power-up | Effect |
| --- | --- |
| Resistor | Shield: the opponent cannot hit the TA for 3.5 seconds |
| LED | Screen flash that hides the TA for 0.7 seconds |
| Coffee | Adds 15 seconds to the match timer |
| Op amp | Enlarges the paddle for 3.5 seconds |
| Burned IC | Inverts the opponent's controls for 3.5 seconds |

### Scoreboard

The 7-segment display shows the match timer and both scores. The RGB LEDs (LED16 and LED17) flash when a paddle hits the TA, when a point is scored and when a power-up is collected.

## Game States

<img width="902" height="524" alt="Untitled Diagram drawio" src="https://github.com/user-attachments/assets/07c11f11-51ef-4b7f-9c76-188bb1edae15" />


| State | Description |
| --- | --- |
| START | Title screen. The players choose the TA. The match begins when either player confirms |
| PLAY | The match is running. The TA and paddles move, the timer counts down and power-ups appear |
| PAUSE | The match is frozen until either player resumes |
| GAME_OVER | The final scores and the winner are shown |

## System Design

<img width="1591" height="830" alt="messageImage_1796752119129" src="https://github.com/user-attachments/assets/c7f05835-83ad-4ea7-bc3f-84d6d2d26be6" />


## Repository Contents

All files are in the root folder of the repository.

### Verilog source files

| File | Function |
| --- | --- |
| `top_module.v` | Top module. Connects all other modules to the board pins |
| `clk_div.v` | Divides the 100 MHz clock to a 25 MHz pixel clock and creates the 60 Hz frame tick |
| `input_debouncer.v` | Filters mechanical bounce from the buttons and switches |
| `ps2_keyboard_ctrl.v` | Decodes the PS/2 scan codes from the keyboard (W/S, A/D, Space) |
| `game_engine_fsm.v` | Game states, movement, collisions, scoring, timer and power-ups |
| `anim_controller.v` | Controls the TA expression changes |
| `vga_sync.v` | Generates the 640×480 VGA timing signals (HS, VS and the pixel position) |
| `vga_render_mux.v` | Chooses the color of each pixel from the background, sprites and text |
| `sprite_renderer.v` | Finds the sprite pixel for the current screen position |
| `sprite_rom.v` | Stores the sprite and background memories loaded from the `.mem` files |
| `seven_seg_controller.v` | Shows the timer and both scores on the 7-segment display |
| `rgb_led_fx.v` | Drives LED16 and LED17 for game events |

### Simulation and constraints

| File | Function |
| --- | --- |
| `tb_game_engine_fsm.v` | Testbench for the game engine and FSM |
| `nexys_a7.xdc` | Pin constraints for the Nexys A7-100T |

### Memory files (sprites and background)

All sprites and the background were drawn by the team as pixel art and converted from `.png` to `.mem` files.

| Files | Contents | Size (pixels) |
| --- | --- | --- |
| `TA_*.mem` (12 files) | TA faces: F, Peem, Ping and Prince, each with a default face and two expressions | 32×32 |
| `PU_*.mem` (5 files) | Power-ups: resistor, LED, coffee, op amp and burned IC | 24×24 |
| `AS_Paddle_P1_16x48.mem`, `AS_Paddle_P2_16x48.mem` | Breadboard paddles for Player 1 and Player 2 | 16×48 |
| `Paddle_P1_32x96.mem`, `Paddle_P2_32x96.mem` | Larger versions of the paddles | 32×96 |
| `Long_Paddle_P1 _16x96.mem`, `Long_Paddle_P2_16x96.mem` | Longer paddles | 16×96 |
| `AS_Logo_64x64.mem` | Game logo for the START screen | 64×64 |
| `Background Updated_640x480.mem` | Night sky background | 640×480 |

The power-ups and TA faces are stored at a small size and scaled up in `top_module.v`: the power-ups are displayed at 32×32 and the TA faces at 48×48. Storing them at the displayed size used about 280 RAMB18 blocks, more than the 270 blocks available on the Nexys A7-100T.

## Testing

The testbench `tb_game_engine_fsm.v` was run in Vivado to check the game engine and its state machine. The complete design was tested on the Nexys A7-100T with a monitor and a keyboard. The problems found during development and their fixes are described in section 6 of the report.

## Known Issues

- Some gaming keyboards are not recognized by the USB port of the Nexys A7.

## Team Contributions

| Member | Role |
| --- | --- |
| Phung Ngoc Minh Anh Le | Game state FSM, game logic, input debouncing, PS/2 decoder, 7-segment and LED drivers, testbench |
| Ravin Paul Falcasantos Chavez | Clock divider, VGA sync, rendering, sprite integration |
| Koshen Lille Del Mundo Escanlar | Sprite and background art, `.mem` file conversion, presentation slides, demo video edit |
| Leonora Shrestha | Repository, bug tracking, diagrams, report and demo video |

## References

1. Atari, Inc., *Home Pong* console, 1975–1976. https://www.pong-story.com/atpong2.htm
2. Jonathan Abbott, "Verilog Pong Game," YouTube, 2013. https://www.youtube.com/watch?v=MYupnTlAYqk
3. rhit-bryantlj, "Verilog-Pong-Game," GitHub, 2022. https://github.com/rhit-bryantlj/Verilog-Pong-Game
4. NickBishop97, "Verilog-VGA-Pong-Game," GitHub, 2021. https://github.com/NickBishop97/Verilog-VGA-Pong-Game

## License

Educational project for CPE 222. All rights reserved.
