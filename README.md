# 2D Top-Down Shooter

A small arcade game for **DOS**, written entirely in **x86 assembly** (MASM/TASM syntax).
You control a rotating ship in the middle of the screen and shoot the red circles that
float up from the bottom. Every enemy you hit gives you one point.

It is a learning project: no libraries, no C runtime, just BIOS (`INT 10h`, `INT 16h`,
`INT 1Ah`) and DOS (`INT 21h`) services plus a few direct VGA register writes.

The game was developed in 2021.

## Project Structure

```
├── screenshots/   # Screenshots of the game
├── GAME.asm       # Main source code in 16-bit x86 Assembly
├── GAME.EXE       # Compiled DOS executable (optional, for immediate play)
├── MASM.EXE       # The compiler to create the GAME.OBJ file
├── LINK.EXE       # The file to create the GAME.EXE file
└── README.md      # Project documentation
```

## Gameplay

- Your ship starts in the centre of the screen and points **up**.
- An enemy (a red circle) spawns at the bottom of the screen, in a random column, and drifts upward.
- Rotate the ship, line it up with the enemy and fire. A bullet flies in the direction the
  ship is facing until it leaves the screen or hits an enemy.
- Each hit destroys the enemy, adds **1 point** to the score (top-right corner) and a new
  enemy spawns at the bottom. If an enemy reaches the top edge without being hit, it simply
  respawns at the bottom (no points are lost).
- There is currently no "game over": the ship cannot be hurt, so the goal is simply to get
  the highest score you can. Press `ESC` whenever you want to quit.


## Controls

| Key                | Action                                       |
|--------------------|----------------------------------------------|
| Arrow keys         | Move the ship (5 px per step)                |
| `Q`                | Rotate the ship counter-clockwise (90 deg)   |
| `E`                | Rotate the ship clockwise (90 deg)           |
| `W`                | Shoot in the direction the ship is facing    |
| `ESC`              | Quit and return to DOS                       |

`Q`, `E` and `W` also work with Caps Lock on. The ship is clamped to the screen, so it
can reach every edge and corner but never leaves the visible area.


## Features

- **Rotating ship** - a 16x16 px arrow that can point up, right, down or left. The shape
  is drawn pixel by pixel with a small row-by-row routine for each orientation.
- **Shooting** - up to 10 bullets can be on screen at once (`BULLET_MAX`).
- **Enemies** - circles drawn with an integer midpoint (Bresenham-style) circle algorithm.
  Enemies spawn in one of 10 vertical lanes, chosen with the BIOS clock as a random source.
- **Collision detection** - bullet vs. enemy, using a bounding-box overlap test.
- **Score** - a 5-digit counter (`SCOR:00000`) drawn in the top-right corner using the BIOS
  font. The counter wraps back to 0 after 65535.
- **Flicker-free rendering** - double buffering with two video pages (see below).
- **Clean exit** - `ESC` restores text mode and returns to DOS.

**Note:** Only "bottom -> top" enemies are spawned right now, but the movement code already supports all
four directions.


### A note about "Jump out of range"

Conditional jumps (`JE`, `JGE`, `JB`, ...) on the x86 can only reach 127 bytes forward or 
backward. Some assemblers (TASM, MASM) refuse to assemble a
jump that is too far; others silently convert it. The code is written so that
**no conditional jump is longer than about 90 bytes**, using small "trampoline" labels.


## Technical overview

| Item            | Details                                                                      |
|-----------------|------------------------------------------------------------------------------|
| Language        | x86 assembly, 16-bit real mode, only 8086-compatible instructions            |
| Syntax          | MASM / TASM (`SEGMENT`, `ASSUME`, `PROC`, ...)                               |
| Output          | DOS `.EXE`                                                                   |
| Video mode      | `0Dh` - EGA/VGA 320x200, 16 colours, planar, 8 video pages                   |
| Frame rate      | about 18-20 frames/s (`FRAME_DELAY`, measured with the DOS 1/100 s clock)    |
| Input           | BIOS keyboard (`INT 16h`), one key processed per frame                       |
| Random numbers  | BIOS tick counter (`INT 1Ah`, function 0)                                    |


### Data layout

Bullets and enemies are stored in *structure-of-arrays* form (`BULLET_X`, `BULLET_Y`,
`BULLET_DIRECTION`, `BULLET_IS_SET`, ... and the same for enemies). A slot is "alive" only when
its `IS_SET` word is non-zero. Since every array element is a **word**, the index register `SI`
always moves in steps of **2** (`BULLET_BYTES = BULLET_MAX * 2`, `ENEMY_BYTES = ENEMY_MAX * 2`).


## System Requirements & Prerequisites

Because this application is written in 16-bit Assembly for MS-DOS, modern 64-bit operating systems (Windows 10/11, Linux, macOS) cannot run it natively. You will need:

1. **DOSBox** (or DOSBox Staging / DOSBox-X) – to emulate the MS-DOS environment.

2. **A 16-bit Assembler and Linker** (only required if you want to assemble `GAME.asm` from source):

   * **MASM** (`MASM.EXE` + `LINK.EXE`) - There are already provided within the project's files
   
   **or** 

   * **TASM** (`TASM.EXE` + `TLINK.EXE`).


## Installation and Running Instructions

### Step 1: Prepare the Project Folder

1. Download and install [DOSBox](https://www.dosbox.com/).

2. Create a local directory (for example, `C:\ASM_GAME`) and place `GAME.asm` inside it (along with `MASM.EXE` / `LINK.EXE` or `TASM.EXE` / `TLINK.EXE` if you plan to build it yourself).


### Step 2: Mount the Directory in DOSBox

1. Launch **DOSBox**.

2. Mount your project directory as a virtual `C:` drive by running:

   ```
   mount c C:\ASM_GAME
   ```

3. Switch to the mounted drive:

   ```
   c:
   ```


### Step 3: Assemble and Link (Build)

If you only have the `GAME.asm` source file, generate the `GAME.EXE` executable using one of the following options:

* **Option A – Using MASM:**

  ```
  masm GAME.asm;
  link GAME.obj;
  ```

* **Option B – Using TASM:**

  ```
  tasm GAME.asm
  tlink GAME.obj
  ```

*(Note: The trailing `;` in the MASM/LINK commands skips the interactive prompts for intermediate filenames).*

### Step 4: Run the Game

Once `GAME.EXE` has been generated (or if you already have the pre-built executable), start the game by typing:

```
GAME.EXE
```

> **DOSBox Performance Tip:** If the game runs too fast or too slow, you can adjust the emulation speed in DOSBox using `Ctrl + F11` (decrease CPU cycles) and `Ctrl + F12` (increase CPU cycles).

If you change `BULLET_MAX` or `ENEMY_MAX`, also resize the matching `DW ... DUP(0)` arrays.


## Possible next steps

- Game over and lives (ship / enemy collision)
- Several enemies at once, increasing difficulty with the score
- Enemies coming from all four sides (the movement code is already there)
- High-score table saved to a file
- Sound through the PC speaker
- Direct keyboard input (`INT 9` handler) for simultaneous move + shoot
- Frame timing synchronised with the vertical retrace (port `3DAh`)


## Screenshots

![First](screenshots/1.first.png)
![Second](screenshots/2.second.png)
