`default_nettype none


/*  final presentation: fixing bugs, adding theme
 *  Adapted from the object_pro example (160x120, 3-bit color, one 8x8 object).
 *
 *  press KEY[0] to reset. The black background appears. Press KEY[1] to draw the
 *  object at its starting position. The arrow keys: each press (or each repeat while
 *  held) moves the object one step (STEP pixels). The last PS/2 byte received is shown on
 *  HEX1-0 and LEDR[7:0], for debugging the keyboard.
*/

module keyboard(CLOCK_50, SW, KEY, LEDR, PS2_CLK, PS2_DAT, HEX5, HEX4, HEX3, HEX2, HEX1, HEX0,
				VGA_R, VGA_G, VGA_B,
				VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK);

    parameter RESOLUTION = "160x120"; // "640x480" "320x240" "160x120"

    // specify the color depth. This design supports depths of 9, 6, and 3
    parameter COLOR_DEPTH = 9; // 9 6 3

    // specify the number of bits needed for an X (column) pixel coordinate on the VGA display
    parameter nX = (RESOLUTION == "640x480") ? 10 : ((RESOLUTION == "320x240") ? 9 : 8);
    // specify the number of bits needed for a Y (row) pixel coordinate on the VGA display
    parameter nY = (RESOLUTION == "640x480") ? 9 : ((RESOLUTION == "320x240") ? 8 : 7);

    
    // state names for the FSM that controls drawing of objects
    parameter A = 2'b00, B = 2'b01, C = 2'b10, D = 2'b11;

	input wire CLOCK_50;	
	input wire [9:0] SW;
	input wire [3:0] KEY;
	output wire [9:0] LEDR;
    inout wire PS2_CLK, PS2_DAT;
    output wire [6:0] HEX5, HEX4, HEX3, HEX2, HEX1, HEX0;
	output wire [7:0] VGA_R;
	output wire [7:0] VGA_G;
	output wire [7:0] VGA_B;
	output wire VGA_HS;
	output wire VGA_VS;
	output wire VGA_BLANK_N;
	output wire VGA_SYNC_N;
	output wire VGA_CLK;	
	
	
	
	
    wire Resetn, KEY1;                       // reset and synchronized KEY[1]
    wire [nX-1:0] O1_x;                      // pixel x from the object
    wire [nY-1:0] O1_y;                      // pixel y from the object
    wire [COLOR_DEPTH-1:0] O1_color;         // pixel color from the object
    wire O1_write, O1_done;                  // write enable, and "move finished"
    wire rec;                                // arrow key pressed (pulse)
    wire [1:0] dir;                          // which arrow
    wire [7:0] last_byte;                    // last keyboard byte (for debugging)

    // new
    wire timeUp;
    wire restart;
    wire [3:0] qSec;
    wire [3:0] q10sec;
    wire [3:0] qMin;
    wire won;
    wire [1:0] dbg;
    wire key0;


    // Signals sent to the VGA adapter
    wire [nX-1:0] display_x;
    wire [nY-1:0] display_y;
    wire [COLOR_DEPTH-1:0] display_color;
    wire display_write;

    // Screen states
    localparam START_DRAW = 4'd0;
    localparam START_WAIT = 4'd1;
    localparam MAZE_DRAW  = 4'd2;
    localparam TIMER_RESET = 4'd3;
    localparam START_GAME_A = 4'd4;
    localparam START_GAME_B = 4'd5;
    localparam PLAY       = 4'd6;
    localparam WIN_DRAW   = 4'd7;
    localparam WIN_WAIT   = 4'd8;
    localparam TIME_DRAW  = 4'd9;
    localparam TIME_WAIT  = 4'd10;
    localparam CHEST_DRAW = 4'd11;

    reg [3:0] screenState;

    // Detect a new KEY[1] press
    reg key1Prev;
    wire key1Press;

    assign key1Press = KEY1 & ~key1Prev;

    // Screen drawing signals
    wire imageStart;
    wire imageDone;
    wire [1:0] imageSelect;

    wire [7:0] image_x;
    wire [6:0] image_y;
    wire [COLOR_DEPTH-1:0] image_color;
    wire image_write;

    // Signals for the player and timer
    wire objectResetn;
    wire timerResetn;
    wire gameGo;

    wire chestDone;
    wire [7:0] chest_x;
    wire [6:0] chest_y;
    wire [COLOR_DEPTH-1:0] chest_color;
    wire chest_write;



    assign Resetn = KEY[0];
    sync S1 (~KEY[1], Resetn, CLOCK_50, KEY1);

    // keyboard: receives PS/2 bytes and decodes the arrow keys
    ps2_arrow PA (CLOCK_50, Resetn, PS2_CLK, PS2_DAT, rec, dir, last_byte);
 
    // updated
    object O1 (
        .Resetn(objectResetn),
        .Clock(CLOCK_50),
        .go(gameGo),
        .ps2_rec(rec & (screenState == PLAY)),
        .dir(dir),
        .timeUp(timeUp),
        .dbg(dbg),
        .VGA_x(O1_x),
        .VGA_y(O1_y),
        .VGA_color(O1_color),
        .VGA_write(O1_write),
        .restart(restart),
        .done(O1_done),
        .won(won),
        .key(key0)
    );


    // 2-minute game timer
    game_timer Timer (
        .clk(CLOCK_50),
        .Resetn(timerResetn),
        .restart(restart),
        .timeUp(timeUp),
        .qSec(qSec),
        .q10sec(q10sec),
        .qMin(qMin)
    );

    // check for key[1] press
    always @(posedge CLOCK_50) begin

        if (!Resetn)
            key1Prev <= 1'b0;

        else
            key1Prev <= KEY1;

    end
    

    // screen controller FSM
    always @(posedge CLOCK_50) begin

        if (!Resetn) begin
            screenState <= START_DRAW;
        end

        else begin
            case (screenState)
                // Display start screen
                START_DRAW:
                    if (imageDone)
                        screenState <= START_WAIT;

                // Wait for KEY[1] to start the game
                START_WAIT:
                    if (key1Press)
                        screenState <= MAZE_DRAW;

                // Restore the maze background
                MAZE_DRAW:
                     if (imageDone)
                        screenState <= CHEST_DRAW;

                CHEST_DRAW:
                    if (chestDone)
                        screenState <= TIMER_RESET;
                // Reset player position and timer
                TIMER_RESET:
                    screenState <= START_GAME_A;

                // Give the object FSM time to leave reset
                START_GAME_A:
                    screenState <= START_GAME_B;

                // Send the start signal to the object FSM
                START_GAME_B:
                    screenState <= PLAY;

                // Normal gameplay
                PLAY: begin

                    if (won)
                        screenState <= WIN_DRAW;

                    else if (timeUp)
                        screenState <= TIME_DRAW;

                end

                // Display win screen
                WIN_DRAW:
                    if (imageDone)
                        screenState <= WIN_WAIT;

                // Wait for restart after winning
                WIN_WAIT:
                    if (key1Press)
                        screenState <= START_DRAW;

                // Display time-up screen
                TIME_DRAW:
                    if (imageDone)
                        screenState <= TIME_WAIT;

                // Wait for restart after time expires
                TIME_WAIT:
                    if (key1Press)
                        screenState <= START_DRAW;

                default:
                    screenState <= START_DRAW;

            endcase

        end

    end

    // Start the image drawing controller only during drawing states

    assign imageStart =
        (screenState == START_DRAW) ||
        (screenState == MAZE_DRAW)  ||
        (screenState == WIN_DRAW)   ||
        (screenState == TIME_DRAW);


    // Select which MIF file to display

    assign imageSelect =
        (screenState == START_DRAW) ? 2'b00 :
        (screenState == MAZE_DRAW)  ? 2'b01 :
        (screenState == WIN_DRAW)   ? 2'b10 :
                                      2'b11;


    // Reset the object FSM when starting a new game

    assign objectResetn =
        Resetn & (screenState != TIMER_RESET);


    // Keep the timer reset outside gameplay

    assign timerResetn =
        Resetn & (screenState == PLAY);


    // The object FSM receives a start signal for two cycles.
    // The first cycle moves it from A to B.
    // The second cycle starts drawing the player.

    assign gameGo =
        (screenState == START_GAME_A) ||
        (screenState == START_GAME_B);


    // During gameplay, use the player FSM.
    // During other screens, use the image drawing controller.

    assign display_x =
    (screenState == PLAY) ? O1_x :
    (screenState == CHEST_DRAW) ? chest_x :
    image_x;

    assign display_y =
    (screenState == PLAY) ? O1_y :
    (screenState == CHEST_DRAW) ? chest_y :
    image_y;

    assign display_color =
    (screenState == PLAY) ? O1_color :
    (screenState == CHEST_DRAW) ? chest_color :
    image_color;

    assign display_write =
    (screenState == PLAY) ? O1_write :
    (screenState == CHEST_DRAW) ? chest_write :
    image_write;

   


    screen_image_drawer Screen (
        .Clock(CLOCK_50),
        .Resetn(Resetn),
        .start(imageStart),
        .imageSelect(imageSelect),
        .done(imageDone),
        .VGA_x(image_x),
        .VGA_y(image_y),
        .VGA_color(image_color),
        .VGA_write(image_write)
    );


    chest_drawer ChestDrawer (
    .Clock(CLOCK_50),
    .Resetn(Resetn),
    .start(screenState == CHEST_DRAW),
    .done(chestDone),
    .VGA_x(chest_x),
    .VGA_y(chest_y),
    .VGA_color(chest_color),
    .VGA_write(chest_write)
);


    defparam O1.RESOLUTION = RESOLUTION;
    defparam O1.nX = nX;
    defparam O1.nY = nY;
    defparam O1.COLOR_DEPTH = COLOR_DEPTH;

    // changed
    // 4 x 4 pixel object
    defparam O1.xOBJ = 3;
    defparam O1.yOBJ = 3;
    defparam O1.BOX_SIZE_X = 4;
    defparam O1.BOX_SIZE_Y = 4;

    // Move one pixel per arrow-key press
    defparam O1.STEP = 1;

    defparam O1.XOFFSET = 29;
    defparam O1.YOFFSET = 114;

    defparam O1.INIT_FILE = "./object_mem_4_4_3.mif";





    // connect to VGA adapter
    vga_adapter VGA (
        .resetn(Resetn),
        .clock(CLOCK_50),
        .color(display_color),
        .x(display_x),
        .y(display_y),
        .write(display_write),
        .VGA_R(VGA_R),
        .VGA_G(VGA_G),
        .VGA_B(VGA_B),
        .VGA_HS(VGA_HS),
        .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N),
        .VGA_CLK(VGA_CLK));
        defparam VGA.RESOLUTION = RESOLUTION;
        defparam VGA.BACKGROUND_IMAGE = "./Maze2bmp_160_3.mif";   // 160x120, 3-bit, all black
        defparam VGA.COLOR_DEPTH = COLOR_DEPTH;
 
//    // debugging displays
//    assign LEDR = {2'b0, last_byte};
//    hex7seg H0 (last_byte[3:0], HEX0);
//    hex7seg H1 (last_byte[7:4], HEX1);

    // changed
    // Display timer as M:SS
    hex7seg T0 (qSec, HEX0);
    hex7seg T1 (q10sec, HEX1);
    hex7seg T2 (qMin, HEX2);
	  assign HEX3 = 7'b1111111;
  assign HEX4 = 7'b1111111;

    hex7seg K0 ({3'b000, key0}, HEX5); // display key

endmodule


// Receives PS/2 bytes (like object example: synchronize PS2_CLK/PS2_DAT, shift in 11 bits on each falling edge of PS2_CLK) and decodes the arrow keys.
// Arrow keys send an E0 byte first:  up E0 75, down E0 72, left E0 6B, right E0 74
// A release sends E0 F0 xx, and is ignored. 'rec' is a one-clock pulse per press

module ps2_arrow (Clock, Resetn, PS2_CLK, PS2_DAT, rec, dir, last_byte);
    input wire Clock, Resetn, PS2_CLK, PS2_DAT;
    output reg rec;
    output reg [1:0] dir;
    output reg [7:0] last_byte;
 
    wire clk_s, dat_s;
    sync S1 (PS2_CLK, Resetn, Clock, clk_s);
    sync S2 (PS2_DAT, Resetn, Clock, dat_s);
 
    reg prev_clk;
    wire negedge_clk;
    always @(posedge Clock)
        prev_clk <= clk_s;
    assign negedge_clk = prev_clk & ~clk_s;
 
    // PS/2 packet: START(0) d0..d7 PARITY STOP(1). Each new bit enters at the top.
    reg [10:0] shift;
    reg [3:0] cnt;
    reg got;                        // a full 11-bit packet has been received
    always @(posedge Clock) begin
        got <= 1'b0;
        if (!Resetn) begin
            shift <= 11'b0;
            cnt <= 4'b0;
        end
        else if (negedge_clk) begin
            shift <= {dat_s, shift[10:1]};
            if (cnt == 4'd10) begin
                cnt <= 4'b0;
                got <= 1'b1;
            end
            else
                cnt <= cnt + 1'b1;
        end
    end
 
    wire [7:0] code;
    assign code = shift[8:1];       // the byte that was just received
 
    reg ext, brk;
    always @(posedge Clock) begin
        rec <= 1'b0;
        if (!Resetn) begin
            ext <= 1'b0;
            brk <= 1'b0;
            dir <= 2'b00;
            last_byte <= 8'b0;
        end
        else if (got) begin
            last_byte <= code;
            if (code == 8'hE0)
                ext <= 1'b1;                    // arrow (extended) key follows
            else if (code == 8'hF0)
                brk <= 1'b1;                    // a key release follows
            else begin
                if (ext && !brk) begin          // make code of an extended key
                    case (code)
                        8'h6B: begin dir <= 2'b00; rec <= 1'b1; end   // left
                        8'h74: begin dir <= 2'b11; rec <= 1'b1; end   // right
                        8'h75: begin dir <= 2'b01; rec <= 1'b1; end   // up
                        8'h72: begin dir <= 2'b10; rec <= 1'b1; end   // down
                        default: ;
                    endcase
                end
                ext <= 1'b0;
                brk <= 1'b0;
            end
        end
    end
endmodule



// syncronizer, implemented as two FFs in series
module sync(D, Resetn, Clock, Q);
    input wire D;
    input wire Resetn, Clock;
    output reg Q;

    reg Qi; // internal node

    always @(posedge Clock)
        if (Resetn == 0) begin
            Qi <= 1'b0;
            Q <= 1'b0;
        end
        else begin
            Qi <= D;
            Q <= Qi;
        end
endmodule

// n-bit register with enable
module regn(R, Resetn, E, Clock, Q);
    parameter n = 8;
    input wire [n-1:0] R;
    input wire Resetn, E, Clock;
    output reg [n-1:0] Q;

    always @(posedge Clock)
        if (!Resetn)
            Q <= 0;
        else if (E)
            Q <= R;
endmodule

// n-bit up/down-counter with reset, load, enable, and direction control
module upDn_count (R, Clock, Resetn, L, E, Dir, Q);
    parameter n = 8;
    parameter STEP = 1;
    input wire [n-1:0] R;
    input wire Clock, Resetn, E, L, Dir;
    output reg [n-1:0] Q;

    wire [n-1:0] step_val;
    assign step_val = STEP;

    always @ (posedge Clock)
        if (Resetn == 0)
            Q <= {n{1'b0}};
        else if (L == 1)
            Q <= R;
        else if (E)
            if (Dir)
                Q <= Q + step_val;
            else
                Q <= Q - step_val;
endmodule

module hex7seg (hex, display);
    input wire [3:0] hex;
    output reg [6:0] display;

    /*
     *       0  
     *      ---  
     *     |   |
     *    5|   |1
     *     | 6 |
     *      ---  
     *     |   |
     *    4|   |2
     *     |   |
     *      ---  
     *       3  
     */
    always @ (hex)
        case (hex)
            4'h0: display = 7'b1000000;
            4'h1: display = 7'b1111001;
            4'h2: display = 7'b0100100;
            4'h3: display = 7'b0110000;
            4'h4: display = 7'b0011001;
            4'h5: display = 7'b0010010;
            4'h6: display = 7'b0000010;
            4'h7: display = 7'b1111000;
            4'h8: display = 7'b0000000;
            4'h9: display = 7'b0011000;
            4'hA: display = 7'b0001000;
            4'hB: display = 7'b0000011;
            4'hC: display = 7'b1000110;
            4'hD: display = 7'b0100001;
            4'hE: display = 7'b0000110;
            4'hF: display = 7'b0001110;
        endcase
endmodule


// new

module object (Resetn, Clock, go, ps2_rec, dir,timeUp, dbg, VGA_x, VGA_y, VGA_color, VGA_write, restart, done, won, key);

    parameter RESOLUTION = "160x120";
    parameter nX = 8;
    parameter nY = 7;
    parameter COLS = 160;
    parameter ROWS = 117;
    parameter COLOR_DEPTH = 9;
    parameter STEP = 1;
    parameter XOFFSET = 29;
    parameter YOFFSET = 114;
    parameter LEFT = 2'b00, RIGHT = 2'b11,
              UP = 2'b01, DOWN = 2'b10;
    parameter xOBJ = 2, yOBJ = 2;
    parameter BOX_SIZE_X = 4; // changed to 4 for a 4 pixel image
    parameter BOX_SIZE_Y = 4; // changed to 4 for a 4 pixel image
    parameter INIT_FILE = "./object_mem_4_4_3.mif";
	parameter EXIT_Y = 3; // exit is rows 4-5, so once you do that you’re there, you’re out


    // Position of the key on the maze
    parameter keyX = 115;
    parameter keyY = 64;


    // FSM states
    parameter A  = 5'b00000, B  = 5'b00001,
          C  = 5'b00010, D  = 5'b00011,
          E  = 5'b00100, F  = 5'b00101,
          G  = 5'b00110, H  = 5'b00111,
          I  = 5'b01000, J  = 5'b01001,
          K  = 5'b01010, M  = 5'b01011,
          N  = 5'b01100, O  = 5'b01101,
          P  = 5'b01110,
          KS = 5'b01111,
          KR = 5'b10000;



    input wire Resetn, Clock;
    input wire go, ps2_rec;
    input wire [1:0] dir;   
    input wire timeUp;

    output reg [1:0] dbg;     // add to the port list
    output reg won;
    output wire [nX-1:0] VGA_x;
    output wire [nY-1:0] VGA_y;
    output wire [COLOR_DEPTH-1:0] VGA_color;
    output wire VGA_write; 
    output reg restart; //for the 2 minute timer
    output reg done;
    output reg key;



    // PLAYER POSITION
    wire [nX-1:0] X, X0;
    wire [nY-1:0] Y, Y0;
    wire [xOBJ-1:0] XC;
    wire [yOBJ-1:0] YC;
    wire [COLOR_DEPTH-1:0] obj_color;
	 
	 
	 
	 // key image colour from the 8x8 ROM
	 wire [COLOR_DEPTH-1:0] key_color;
	 
	 // cyan is the transparent background color
	 parameter [COLOR_DEPTH-1:0] KEY_TRANSPARENT = 9'h03F;

    // FSM CONTROL SIGNALS

    reg [4:0] y_Q, Y_D;    
    reg Lx, Ly, Ex, Ey;
    reg Lxc, Lyc, Exc, Eyc;
    reg write, erase;

    // DIRECTION SIGNALS

    wire Left, Right, Up, Down;
    assign Left  = (dir == LEFT);
    assign Right = (dir == RIGHT);
    assign Up    = (dir == UP);
    assign Down  = (dir == DOWN);

    // SCREEN BOUNDARY CHECKS

    wire can_left, can_right, can_up, can_down;
    wire valid_move;

// changed for 4 pixel image
   assign can_left =
        (X >= STEP + (BOX_SIZE_X >> 1));

    assign can_right =
        (X + STEP + ((BOX_SIZE_X - 1) >> 1) < COLS);

    assign can_up =
        (Y >= STEP + (BOX_SIZE_Y >> 1));

    assign can_down =
        (Y + STEP + ((BOX_SIZE_Y - 1) >> 1) < ROWS);

    assign valid_move =
        ((Right & can_right) |
        (Left  & can_left)  |
        (Up    & can_up)    |
        (Down  & can_down)) && !exitLocked;

    // PROPOSED NEW POSITION

    reg [nX-1:0] targetX;
    reg [nY-1:0] targetY;
    wire [nX-1:0] proposedX;
    wire [nY-1:0] proposedY;
    assign proposedX =
        Right ? X + STEP :
        Left  ? X - STEP : X;   

        //if right = true, x+step, if false, and left true x -step, if neither true =x

    assign proposedY =    Down ? Y + STEP :  Up   ? Y - STEP : Y;


    
    reg keyPass;

    wire touchKey;
    wire exitLocked;

    // Check whether the proposed player position overlaps the key
	 // player is 4x4 key is 8x8
    assign touchKey =
    (proposedX + 1 >= keyX) && (proposedX - 2 <= keyX + 7) &&
    (proposedY + 1 >= keyY) && (proposedY - 2 <= keyY + 7);


    // Prevent the player from entering the exit before collecting the key
    assign exitLocked = (proposedY <= 11) && (proposedX >= 124) && (proposedX <= 135) && !key;

    
    // Pixel coordinates for the selected object
    wire [nX-1:0] pixelX;
    wire [nY-1:0] pixelY;
	 
	 reg [nX-1:0] pixelX_delay;
	 reg [nY-1:0] pixelY_delay;
	 reg write_delay;
	 
	 reg erase_delay;
	 reg keyPass_delay;

    assign pixelX = keyPass ? keyX + XC: X - (BOX_SIZE_X >> 1) + XC;
    assign pixelY = keyPass ? keyY + YC : Y - (BOX_SIZE_Y >> 1) + YC;
	 
	 
	 always @(posedge Clock) begin
		if (!Resetn) begin
			pixelX_delay <= 0;
			pixelY_delay <= 0;
			write_delay <= 0;
			erase_delay <= 0;
			keyPass_delay <= 0;
		end
		else begin
			pixelX_delay <= pixelX;
			pixelY_delay <= pixelY;
			write_delay <= write;
			erase_delay <= erase;
			keyPass_delay <= keyPass;
		end
	end
	 

    // PLAYER POSITION COUNTERS

    assign X0 = XOFFSET;
    assign Y0 = YOFFSET;
    upDn_count UX (X0, Clock, Resetn, Lx, Ex, Right, X);
    defparam UX.n = nX;
    defparam UX.STEP = STEP;
    upDn_count UY (Y0, Clock, Resetn, Ly, Ey, Down, Y);
    defparam UY.n = nY;
    defparam UY.STEP = STEP;

    // PLAYER PIXEL COUNTERS

    upDn_count U3 ({xOBJ{1'b0}}, Clock, Resetn,
                   Lxc, Exc, 1'b1, XC);

    defparam U3.n = xOBJ;

    upDn_count U4 ({yOBJ{1'b0}}, Clock, Resetn,
                   Lyc, Eyc, 1'b1, YC);

    defparam U4.n = yOBJ;


    
    // COLLISION DETECTION

    reg [1:0] scanIndex;
    wire [nX-1:0] checkX;
    wire [nY-1:0] checkY;

    // Check the three pixels on the leading edge.

// changed for 4 pixel image
    assign checkX =
        Right ? targetX + ((BOX_SIZE_X - 1) >> 1) :
        Left  ? targetX - (BOX_SIZE_X >> 1) :
            targetX - (BOX_SIZE_X >> 1) + scanIndex;

    assign checkY =
        Down ? targetY + ((BOX_SIZE_Y - 1) >> 1) :
        Up   ? targetY - (BOX_SIZE_Y >> 1) :
           targetY - (BOX_SIZE_Y >> 1) + scanIndex;

    // MAZE MEMORY ADDRESS

    wire [14:0] mazeAddress;

    wire [14:0] collisionAddress;

    wire [14:0] eraseAddress;

    // One bit per pixel.

    // 1 = wall

    // 0 = path

    wire mazePixel;

    assign collisionAddress = checkY * 160 + checkX;

    assign eraseAddress = pixelY * 160 + pixelX;

    // Select the maze ROM address.

    assign mazeAddress =

        ((y_Q == C) || (y_Q == N) || (y_Q == O))

                  ? eraseAddress :

        ((y_Q == I) || (y_Q == J) || (y_Q == K))

                  ? collisionAddress :

                    15'd0;

    // Maze ROM instance.

    maze_rom Maze (

        .clock(Clock),

        .address(mazeAddress),

        .q(mazePixel)

    );

    // PLAYER IMAGE ROM (4x4)

    object_mem U6 ({YC[1:0], XC[1:0]}, Clock, obj_color);

    defparam U6.n = COLOR_DEPTH;

    defparam U6.Mn = 4;
	 
	 defparam U6.NUM_WORDS = 16;

    defparam U6.INIT_FILE = INIT_FILE;

	 
	 // key IMAGE ROM (8x8)

    object_mem KeyImage ({YC, XC}, Clock, key_color);

    defparam KeyImage.n = COLOR_DEPTH;

    defparam KeyImage.Mn = 6;
	 
	 defparam KeyImage.NUM_WORDS = 64;

    defparam KeyImage.INIT_FILE = "./key.mif";
	 
    // VGA OUTPUTS

    wire [COLOR_DEPTH-1:0] selectedColor;

    assign selectedColor =
    erase_delay ? (mazePixel ? 9'h000 : 9'h03F) : keyPass_delay ? key_color :
            obj_color; // changed

    // Register X coordinate.

    regn U7 (pixelX_delay, Resetn, 1'b1, Clock, VGA_x);

    defparam U7.n = nX;

    // Register Y coordinate.

    regn U8 (pixelY_delay, Resetn, 1'b1, Clock, VGA_y);

    defparam U8.n = nY;

    // Register write enable.

    regn U9 (write_delay, Resetn, 1'b1, Clock, VGA_write);

    defparam U9.n = 1;

    // Register colour to keep it aligned with X, Y and write.

    regn U10 (selectedColor, Resetn, 1'b1,  Clock, VGA_color);

    defparam U10.n = COLOR_DEPTH;

    // FSM NEXT-STATE LOGIC

    always @(*) begin

        case (y_Q)

            // Load starting position

            A:

                Y_D = KS;

            // Wait for key press

           
        // changed for win screen and to fix reset
	   B: begin
            if (go && (won || timeUp))
                Y_D = C;       // Restart: erase the old player first
            else if (go)
                Y_D = KS;
            else if (won || timeUp)
                Y_D = B;       // Keep waiting on the end screen
            else if (ps2_rec)
                Y_D = C;       // Process arrow-key movement
            else
                Y_D = B;
            end

            C:

                Y_D = N;

            // Wait for maze ROM output

            N:

                Y_D = O;

            // Restore old player pixel

            O:

                if (XC != (keyPass ? 3'd7 :BOX_SIZE_X - 1))

                    Y_D = C;

                else

                    Y_D = D;

            // Move to next row to erase

            D: // changed to fix reset issue

            if (YC != (keyPass ? 3'd7 : BOX_SIZE_Y - 1))
                Y_D = C;
            else if (keyPass)
                Y_D = KR;     // key box erased: go draw the sprite

            else if (timeUp || won)
                Y_D = P;
            else
                 Y_D = E;

            // Calculate proposed movement

            E:

                if (valid_move)

                    Y_D = I;

                else

                    Y_D = F;

            // Give maze ROM an address

            I:

                Y_D = J;

            // Wait for ROM output

            J:

                Y_D = K;

            // Check maze pixel

            K:

                if (mazePixel == 1'b1)

                    Y_D = F;       // Wall: reject movement

                else if (scanIndex == BOX_SIZE_X - 1) 
                    Y_D = M;      // changed: All 4 pixels clear

                else

                    Y_D = I;       // Check next pixel

            // Accept movement

            M:
                 if (touchKey && !key)
                    Y_D = KS;
                else

                    Y_D = F;

            // Draw player row

            F:

                if (XC != (keyPass ? 3'd7 : BOX_SIZE_X - 1))

                    Y_D = F;

                else

                    Y_D = G;

            // Move to next drawing row

            G:

                if (YC != (keyPass ? 3'd7 : BOX_SIZE_Y - 1))

                    Y_D = F;
                else if (keyPass)
                    Y_D = KR;     // key box drawn: go draw the sprite

                else

                    Y_D = H;

            // Wait for key release

            H:

                if (go)

                    Y_D = H;

                else

                    Y_D = B;    

            // Restart: position reloaded, now redraw key then sprite
            P:  Y_D = KS;

            // Draw/erase key first
            KS:
                if (key)
                    Y_D = C;      // already collected: erase the key's box
                else
                    Y_D = F;      // not collected: draw the key's box

            // Now draw the sprite
            KR: Y_D = F;


            default:

                Y_D = A;

        endcase

    end

    // FSM OUTPUT LOGIC

    always @(*) begin

        Lx = 0;

        Ly = 0;

        Ex = 0;

        Ey = 0;

        Lxc = 0;

        Lyc = 0;

        Exc = 0;

        Eyc = 0;

        write = 0;

        erase = 0;

        done = 0;    

        restart = 0;

        case (y_Q)

            // Load starting position

            A: begin

                Lx = 1;

                Ly = 1;

            end

            // Reset player pixel counters

            // changed for win screen
            B: begin
                Lxc = 1;
                Lyc = 1;
                restart = go & ~won & ~timeUp;
            end


            // Restore old maze pixels

            O: begin

                Exc = 1;

                write = 1;

                erase = 1;

            end

            // Move to next row when erasing

            D: begin

                Lxc = 1;

                Eyc = (YC != (keyPass ? 3'd7 : BOX_SIZE_Y - 1));

            end                 

            //prepare for drawing

            E: begin

            	Lxc = 1;

                Lyc = 1;    

            end

            // Draw player

            F: begin

                Exc = 1;
					 
					 // skip cyan pixels when drawing key
//					 if (keyPass)
//						write = (key_color != KEY_TRANSPARENT);
//					else
						write = 1;

            end

            // Move to next row when drawing

            G: begin

                Lxc = 1;

                Eyc = (YC != (keyPass ? 3'd7 : BOX_SIZE_Y - 1));

            end

            // Update player position

            M: begin

                Ex = Right | Left;

                Ey = Up | Down;

            end

            // Finished drawing

            H:

                done = 1;   

            P: begin            

              restart = 1;

                Lx = 1;

                Ly = 1;

                Lxc = 1;

                Lyc = 1; 
            end

            // Zero the pixel counters for the key pass
            KS: begin
                Lxc = 1;
                Lyc = 1;
            end

            // Zero them again before the sprite pass
            KR: begin
                Lxc = 1;
                Lyc = 1;
            end


            default:;

        endcase

    end

    // FSM STATE AND COLLISION REGISTERS

    always @(posedge Clock) begin

        if (!Resetn) 

begin

            y_Q <= A;

            targetX <= XOFFSET;
            targetY <= YOFFSET;
            scanIndex <= 0;
            key <= 0;
            keyPass <= 1'b0;


      	  end

        else

        begin

            y_Q <= Y_D;

            // Save proposed position before collision checks.

            if (y_Q == E) 

            begin

                if (valid_move) 

                    begin

                    targetX <= proposedX;
                    targetY <= proposedY;
                    scanIndex <= 0;

               		 end

        		    end


             // Collect the key
            if (y_Q == M && touchKey)
                key <= 1;
            //xcoor and ycoor od o1 are the same as key

            // Restart: key goes back on the board
            if (y_Q == P) begin
                key <= 0;
                targetX <= XOFFSET;   // keep collision target in sync with the reset position
                targetY <= YOFFSET;
            end

            if (y_Q == KS) keyPass <= 1'b1; // start draw/erase key
            if (y_Q == KR) keyPass <= 1'b0; // end draw/erase key



            // Move to the next pixel if the current one is clear.

                // changed
            if ((y_Q == K) && (mazePixel == 1'b0) && (scanIndex != BOX_SIZE_X - 1)) begin
                scanIndex <= scanIndex + 1'b1;
            end

        end

    end

//check if object has left maze

 always @(posedge Clock) begin // changed won logic
    if (!Resetn)
        won <= 1'b0;
    else if (y_Q == P)
        won <= 1'b0;
    else if (y_Q == H && Y <= EXIT_Y && key)
        won <= 1'b1;
end

 //debugging for no movement

always @(posedge Clock) begin

		 if (!Resetn) dbg <= 2'b00;

		 else begin

			  if (y_Q == B && ps2_rec)        dbg[0] <= 1'b1; 

 // FSM saw an arrow press (ps2_rec = 1 when direction seen)

			 if (y_Q == K && mazePixel == 1) dbg[1] <= 1'b1;  // ROM reported a wall

			 end
		end

endmodule


// ONE-BIT MAZE ROM

module maze_rom (input wire clock, input wire [14:0] address,output wire q);

    altsyncram MazeMemory (
        .clock0(clock),
        .address_a(address),
        .q_a(q),
        .wren_a(1'b0),
        .data_a(1'b0),
        .rden_a(1'b1)
    );

    defparam
        MazeMemory.operation_mode = "ROM",
        MazeMemory.width_a = 1,
        MazeMemory.widthad_a = 15,
        MazeMemory.numwords_a = 19200,
        MazeMemory.address_reg_a = "UNREGISTERED",
        MazeMemory.outdata_reg_a = "CLOCK0",
        MazeMemory.init_file = "./maze_bitmap.mif",
        MazeMemory.intended_device_family = "Cyclone V",
        MazeMemory.lpm_type = "altsyncram";

endmodule


module game_timer(clk, Resetn, restart, timeUp, qSec, q10sec, qMin);

    input  wire clk, Resetn;

    input  wire restart;          // 1-clock pulse from the maze FSM

    output wire timeUp;           // high when 2:00 is reached

    output wire [3:0] qSec, q10sec, qMin;

    wire [3:0] nSec= 4'b1001 ; //stop at 9

    wire [3:0] n10Sec= 4'b0101; //stop at 5  

    wire [3:0] nMin = 4'b0010; //stop at 1 min


    // need 26 bits to represent 50 mill

    wire [25:0] t; //t for time

    wire enable; // to see if upcounter should go

    wire e10Sec, eMin, endMaze, clr;

    assign clr  = Resetn  && ~restart; //demorgans law:  = ~(~resetN | restart)

    //down counter for 1 sec

    downCounter down( clk, clr, t);

    //enable for upcounter will equal 1 when time = 0;

    assign enable = (t == 0) & (qMin != 4'd2); 

    //counter for 1 second (if time == 0, up count)

    upCounter sec( clk, clr, enable, nSec,  qSec, e10Sec);

    upCounter sec10(clk, clr, e10Sec, n10Sec, q10sec, eMin);

    upCounter min(clk, clr, eMin, nMin, qMin, endMaze);


    //if qMin = 2 pause time? Or reset time. Idk. 

    assign timeUp = (qMin ==4'd2) ;//times up when qMin =2

endmodule

module downCounter( clk, clr, q);

    input clk, clr;

        output reg [25:0] q;

    always @(posedge clk)

    begin

        if(!clr)

            q<=26'd49999999;

        else if (!q)

            //back at 0 seconds. Reset

            q<=26'd49999999;

        else

            q <= q-1;

    end

endmodule

module upCounter( clk, clr, E, n, q, enableNext);

    input clk, clr, E;

    input [3:0] n;

        output reg [3:0] q;

        output enableNext;

        assign enableNext = E & (q==n);

    always @(posedge clk)

    begin

        if(!clr)

            q<=0;

        else if (E) //enable is out from nbit counter

        begin

            if(q == n) //at 10 reset

                q <= 0;

                    else	

                        q <= q+1;

                end

    end

endmodule

module Decseg7 (input [3:0] c, output [6:0] hex); 

    wire c3 = c[3], c2 = c[2], c1 = c[1], c0 = c[0]; 

    // segment a (hex[0]): off for 1, 4 

    assign hex[0] = (c2 & ~c1 & ~c0) | (~c3 & ~c2 & ~c1 & c0); 

    // segment b (hex[1]): off for 5, 6 

    assign hex[1] = (c2 & ~c1 & c0) | (c2 & c1 & ~c0);

     // segment c (hex[2]): off for 2 

    assign hex[2] = ~c2 & c1 & ~c0;

     // segment d (hex[3]): off for 1, 4, 7 

    assign hex[3] = (c2 & ~c1 & ~c0) | (c2 & c1 & c0) | (~c3 & ~c2 & ~c1 & c0);

     // segment e (hex[4]): off for 1, 3, 4, 5, 7, 9 

    assign hex[4] = c0 | (c2 & ~c1);

     // segment f (hex[5]): off for 1, 2, 3, 7

     assign hex[5] = (~c2 & c1) | (c1 & c0) | (~c3 & ~c2 & c0);

     // segment g (hex[6]): off for 0, 1, 7 

    assign hex[6] = (~c3 & ~c2 & ~c1) | (c2 & c1 & c0); 

endmodule


// new
// for win screen
module screen_image_drawer (
    input wire Clock,
    input wire Resetn,
    input wire start,
    input wire [1:0] imageSelect,

    output reg done,

    output reg [7:0] VGA_x,
    output reg [6:0] VGA_y,
    output wire [COLOR_DEPTH-1:0] VGA_color,
    output reg VGA_write
);
		
		parameter COLOR_DEPTH = 9;

    // Image selection:
    // 00 = Start screen
    // 01 = Maze background
    // 10 = Win screen
    // 11 = Time-up screen

    reg [14:0] scanAddress;
    reg [7:0] scanX;
    reg [6:0] scanY;

    reg active;
    reg armed;
    reg finishing;

    // ROM colour outputs
    wire [COLOR_DEPTH-1:0] startColor;
    wire [COLOR_DEPTH-1:0] mazeColor;
    wire [COLOR_DEPTH-1:0] winColor;
    wire [COLOR_DEPTH-1:0] timeColor;

    // Four image ROMs share the same address.

    object_mem StartImage (
        .address(scanAddress),
        .clock(Clock),
        .q(startColor)
    );

    defparam StartImage.n = COLOR_DEPTH;
    defparam StartImage.Mn = 15;
    defparam StartImage.NUM_WORDS = 19200;
    defparam StartImage.INIT_FILE = "./start_screen6.mif";


    object_mem MazeImage (
        .address(scanAddress),
        .clock(Clock),
        .q(mazeColor)
    );

    defparam MazeImage.n = COLOR_DEPTH;
    defparam MazeImage.Mn = 15;
    defparam MazeImage.NUM_WORDS = 19200;
    defparam MazeImage.INIT_FILE = "./Maze2bmp_160_3.mif";


    object_mem WinImage (
        .address(scanAddress),
        .clock(Clock),
        .q(winColor)
    );

    defparam WinImage.n = COLOR_DEPTH;
    defparam WinImage.Mn = 15;
    defparam WinImage.NUM_WORDS = 19200;
    defparam WinImage.INIT_FILE = "./win_screen7.mif";


    object_mem TimeImage (
        .address(scanAddress),
        .clock(Clock),
        .q(timeColor)
    );

    defparam TimeImage.n = COLOR_DEPTH;
    defparam TimeImage.Mn = 15;
    defparam TimeImage.NUM_WORDS = 19200;
    defparam TimeImage.INIT_FILE = "./timeUp_screen6.mif";


    // Select the colour from the appropriate ROM.

    assign VGA_color =
        (imageSelect == 2'b00) ? startColor :
        (imageSelect == 2'b01) ? mazeColor  :
        (imageSelect == 2'b10) ? winColor   :
                                  timeColor;


    // Draw the selected image.

    always @(posedge Clock) begin

        if (!Resetn) begin

            scanAddress <= 0;
            scanX <= 0;
            scanY <= 0;

            VGA_x <= 0;
            VGA_y <= 0;
            VGA_write <= 0;

            active <= 0;
            armed <= 1;
            finishing <= 0;

            done <= 0;

        end
        else begin

            done <= 0;

            // Allow another drawing operation once start goes low.
            if (!start)
                armed <= 1;

            // Begin drawing a new image.
            if (start && armed && !active && !finishing) begin

                active <= 1;
                armed <= 0;

                scanAddress <= 0;
                scanX <= 0;
                scanY <= 0;

            end

            if (active) begin

                // Register the coordinates.
                // These are delayed to match the synchronous ROM output.

                VGA_x <= scanX;
                VGA_y <= scanY;
                VGA_write <= 1;

                // Last pixel of the image.
                if (scanAddress == 15'd19199) begin

                    active <= 0;
                    finishing <= 1;

                end
                else begin

                    scanAddress <= scanAddress + 1'b1;

                    // Move to the next pixel.
                    if (scanX == 159) begin

                        scanX <= 0;
                        scanY <= scanY + 1'b1;

                    end
                    else begin

                        scanX <= scanX + 1'b1;

                    end

                end

            end
            else begin

                VGA_write <= 0;

                // Allow the final ROM pixel to be written
                // before reporting that drawing is complete.

                if (finishing) begin

                    finishing <= 0;
                    done <= 1;

                end

            end

        end

    end

endmodule

// new
module chest_drawer (
    input wire Clock,
    input wire Resetn,
    input wire start,

    output reg done,

    output reg [7:0] VGA_x,
    output reg [6:0] VGA_y,
    output wire [COLOR_DEPTH-1:0] VGA_color,
    output reg VGA_write
);
		parameter COLOR_DEPTH = 9;

    // Fixed chest position on the screen
    // need to check this
    localparam CHEST_X = 126;
    localparam CHEST_Y = 2;

    // Address of the pixel being read from the 8 x 8 ROM
    reg [5:0] chestAddress;

    // Position of the pixel within the 8 x 8 chest
    reg [5:0] pixelIndex;

    // Colour read from the chest ROM
    wire [COLOR_DEPTH-1:0] chestColor;

    // Control states
    localparam IDLE   = 2'd0;
    localparam FETCH  = 2'd1;
    localparam DRAW   = 2'd2;
    localparam FINISH = 2'd3;

    reg [1:0] state;

    // Prevent the chest from being drawn repeatedly
    // while start remains high
    reg armed;

    // Chest ROM

    object_mem ChestImage (
        .address(chestAddress),
        .clock(Clock),
        .q(chestColor)
    );

    defparam ChestImage.n = COLOR_DEPTH;
    defparam ChestImage.Mn = 6;
    defparam ChestImage.NUM_WORDS = 64;
    defparam ChestImage.INIT_FILE = "./chest.mif";

    // The ROM colour is sent directly to the VGA output
    assign VGA_color = chestColor;

    
    // Chest drawing controller

    always @(posedge Clock) begin

        if (!Resetn) begin

            // Reset the drawing controller
            state <= IDLE;

            chestAddress <= 0;
            pixelIndex <= 0;

            VGA_x <= 0;
            VGA_y <= 0;
            VGA_write <= 0;

            done <= 0;
            armed <= 1;

        end else begin

            // Default output values
            done <= 0;
            VGA_write <= 0;

            // Allow another drawing operation after start goes low
            if (!start)
                armed <= 1;

            case (state)

            
                // Wait for the start signal

                IDLE: begin

                    if (start && armed) begin

                        // Begin drawing the chest
                        chestAddress <= 0;
                        pixelIndex <= 0;

                        armed <= 0;
                        state <= FETCH;

                    end

                end

                // Read a pixel from the ROM

                FETCH: begin

                    // The ROM reads chestAddress on this clock edge.
                    // Its output becomes available for the DRAW state.
                    state <= DRAW;

                end

                // Draw the current pixel

                DRAW: begin

                    // Calculate the screen position of this pixel
                    // The chest is 8 pixels wide and 8 pixels tall.

                    VGA_x <= CHEST_X + pixelIndex[2:0];
                    VGA_y <= CHEST_Y + pixelIndex[5:3];

                    // Output the pixel colour
                    VGA_write <= 1;

                    // Check whether all 64 pixels have been drawn
                    if (pixelIndex == 6'd63) begin

                        state <= FINISH;

                    end else begin

                        // Move to the next pixel
                        pixelIndex <= pixelIndex + 1'b1;
                        chestAddress <= chestAddress + 1'b1;

                        // Read the next pixel
                        state <= FETCH;

                    end

                end

                // Drawing is complete

                FINISH: begin

                    done <= 1;
                    state <= IDLE;

                end

                default: begin

                    state <= IDLE;

                end

            endcase

        end

    end

endmodule

