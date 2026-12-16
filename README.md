# Maze-game
Our project utilizes a DE1-SoC FPGA to create a maze game where using a PS/2 keyboard, the user controls the duck object across the maze shown on the VGA to pick up the key, in order to exit the maze before the time runs out! 


Duck Maze Game

A maze game written in Verilog for the DE1-SoC FPGA board, built for ECE241 (Digital Systems, University of Toronto) by Claire Yang and Sara Ahmed.

Guide the duck through the maze, pick up the key and reach the exit within 2 minutes.

Start screen

**Demo**
(https://drive.google.com/file/d/1JkGh7yBrkgvZTUj3OieR3tbbhnmb46Ut/view?usp=sharing)

**Features**
- Start, win and time-up screens
- PS/2 keyboard movement with wall collision detection
- Key pickup that unlocks the exit
- 2-minute timer on the seven-segment displays



**Running it**
- Open quartus/keyboard.qpf in Quartus Prime and compile.
- Program the DE1-SoC (5CSEMA5F31C6). Connect a VGA monitor and a PS/2 keyboard.
- KEY[0] resets, KEY[1] starts, the arrow keys move.

**Design**
Module
- keyboard:	Top level, screen controller FSM, VGA source selection
- ps2_arrow:	Decodes arrow-key scan codes
- object:	Movement, drawing, collision and key logic
- game_timer:	Time limit
- screen_image_drawer:	Full-screen images from ROM
- chest_drawer:	Treasure chest sprite

**Debugging log**
- Problem: A wall was detected even on the path	
  - Fix: Swapped the wall and path values


- Problem: Key was too far to reach before the time limit	
  - Fix: Moved the key


- Problem: Player could leave the start and walk around the maze
- Fix: Limited the vertical coordinates



- Problem: Extra duck drawn after a hard reset
  - Fix: Adjusted reset and screen-state control


- Problem:Duck not drawing or erasing properly	
  - Fix: Held coordinates, erase, write and keyPass for one more clock


- Problem: Full-screen images displayed incorrectly	
  - Fix: Moved to 9-bit colour and resized to 160x120 before MIF conversion
 
Note:
- VGA Adapter code is not included as it was written by 241 Course Instructors. 


