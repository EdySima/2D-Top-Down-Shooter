STACK SEGMENT PARA STACK
	DB 256 DUP (' ')
STACK ENDS

DATA SEGMENT PARA 'DATA'

	;DW for 16 bit register (DB for 8 bit register)

	mode db 18 ;640 x 480
	RADIUS DW 08h
	x_center dw 00h
	y_center dw 08h
	y_value dw 0
	x_value dw 08h ;RAZA CERCULUI
	decision dw 1
	colour db 1 ;1=blue


	WINDOW_WIDTH DW 140h	;320 PX
	WINDOW_HEIGHT DW 0C8h	;200 PX

	; colors
	BLACK 	DB 	00h
	WHITE 	DB 	0Fh
	RED 	DB 	04h
	GREEN	DB	02h		; [FIX 11] was 06h (= brown in the EGA palette)

	TIME_AUX DB 00h			;variable for checking time change
	FRAME_DELAY DB 05h		; [NEW] minimum time between two frames, in 1/100 s (5 => ~18-20 frames/s)
	DRAW_PAGE DB 01h		; [NEW] video page we draw on (the other one is displayed)

	; player 
	PLAYER_X DW 98h			; 152 DEC => WINDOW_WIDTH/2(320/2) - PLAYER_WIDTH/2(16/2)
	PLAYER_Y DW 5Ch			; 92 DEC => WINDOW_HEIGHT/2(200/2) - PLAYER_HEIGHT/2(16/2)
	DRAW_MARGIN_LEFT DW 08h
	DRAW_MARGIN_RIGHT DW 09h
	PLAYER_HEIGHT DW 0Fh
	PLAYER_WIDTH DW 0Fh
	PLAYER_VELOCITY DW 05h
	PLAYER_ORIENTATION DW 00h	; 0 = up, 1 = right, 2 = down, 3 = left
	
	; bullet
	BULLET_MAX EQU 0Ah
	BULLET_BYTES EQU BULLET_MAX*2	; [NEW] the arrays are DW => index step is 2 bytes
	BULLET_VELOCITY DW 05h
	BULLET_X DW 0Ah DUP(0)
	BULLET_Y DW 0Ah DUP(0)
	BULLET_POWER DW 0Ah DUP(0)
	BULLET_DIRECTION DW 0Ah DUP(0)
	BULLET_IS_SET DW 0Ah DUP(0)
	BULLET_RADIUS DW 03h
	
	
	CURRENT_BULLET_X DW 00h
	CURRENT_BULLET_Y DW 00h
	CURRENT_BULLET_PTR DW 00h
	; enemy
	ENEMY_MAX EQU 32h	; 50 DECIMAL
	ENEMY_BYTES EQU ENEMY_MAX*2	; [NEW] DW arrays => step of 2 bytes
	ENEMY_VELOCITY DW 06h
	ENEMY_RADIUS DW 08h
	ENEMY_X DW 32h DUP(0)
	ENEMY_Y DW 32h DUP(0)
	ENEMY_POWER DW 32h DUP(0)
	ENEMY_DIRECTION DW 32h DUP(0)
	ENEMY_IS_SET DW 32h DUP(0)
	; 00h - TOP to BOTTOM
	; 01h - BOTTOM to TOP
	; 02h - LEFT to RIGHT
	; 03h - RIGHT to LEFT
	
	CURRENT_ENEMIES_NR DW 1
	CURRENT_ENEMY_X DW 0
	CURRENT_ENEMY_Y DW 0
	
	DEBUG_TEXT DB '0','$'
	
	; score [NEW]
	SCORE DW 0						; +1 for every enemy hit
	SCORE_TEXT DB 'SCOR:00000'		; 10 characters, the 5 digits are rewritten every frame
	SCORE_COL EQU 30						; text column (the screen has 40 columns of 8 px) => right-aligned, row 0
	
DATA ENDS

CODE SEGMENT PARA 'CODE'

	MAIN PROC FAR
		ASSUME CS:CODE, DS:DATA, SS:STACK	;assumte as code, data and stack segments the respective registers
		PUSH DS								;push to the stack the DS register
		SUB AX, AX							;clean the AX register
		PUSH AX								;push AX to the stack
		MOV AX, DATA						;save on the AX register the contents of the DATA segment
		MOV DS, AX							;save on the DS segment the contents of AX
		POP AX								;release the top item from the stack to the AX register
		POP AX								;release the top item from the stack to the AX register
		
		CALL INIT_VIDEO						; [NEW] video mode is set ONCE, not every frame
		
		CALL SPAWN_ENEMY
		
		CHECK_TIME:
			MOV AH, 2Ch			;get the system time
			INT 21h				;CH = hour CL = minute DH = second DL = 1/100 seconds
			
			; [FIX 8] elapsed = DL - TIME_AUX, corrected when the 1/100 counter wrapped (99 -> 0)
			MOV AL, DL
			SUB AL, TIME_AUX
			JNC TIME_OK
			ADD AL, 100
			TIME_OK:
			CMP AL, FRAME_DELAY
			JB CHECK_TIME		;not enough time passed, check again
			
			MOV TIME_AUX, DL 	;update time
			
			CALL CLEAN_SCREEN	; clears the HIDDEN page
			
			CALL MOVE_PLAYER
			CALL MOVE_ENEMIES
			CALL MOVE_BULLETS
			
			CALL COLLISION_BULLET_ENEMY	; [FIX 7] now before drawing, so dead enemies are not drawn
			
			CALL DRAW_BULLETS
			CALL DRAW_PLAYER
			CALL DRAW_ENEMIES
			CALL DRAW_SCORE		; [NEW]
			
			CALL SWAP_PAGES		; [NEW] show the finished frame
			JMP CHECK_TIME
		RET
	
	MAIN ENDP
	
	INIT_VIDEO PROC NEAR				; [NEW]
		MOV AX, 000Dh					;video mode 0Dh = 320x200, 16 colors, several video pages
		INT 10h
		
		; [FIX 13] the old AH=0Bh (CGA-style 'background') call was removed: in this 16-color mode it
		; changes the palette of colors 1-3 (2 = green showed up as magenta). Background is already black.
		
		RET
	INIT_VIDEO ENDP
	
	EXIT_GAME PROC NEAR					; [NEW] ESC: back to text mode and return to DOS
		MOV AX, 0003h
		INT 10h
		MOV AX, 4C00h
		INT 21h
	EXIT_GAME ENDP
	
	CLEAN_SCREEN PROC NEAR				; [CHANGED] clears the hidden page directly in video memory
		PUSH ES
		PUSH DI
		
		; make sure the VGA writes plain bytes to all 4 planes
		MOV DX, 3CEh					;graphics controller
		MOV AX, 0001h					;index 1 (enable set/reset) = 0
		OUT DX, AX
		MOV AX, 0003h					;index 3 (rotate/function) = 0
		OUT DX, AX
		MOV AX, 0005h					;index 5 (mode) = 0 -> write mode 0
		OUT DX, AX
		MOV AX, 0FF08h					;index 8 (bit mask) = FFh
		OUT DX, AX
		MOV DX, 3C4h					;sequencer
		MOV AX, 0F02h					;index 2 (map mask) = 0Fh -> all planes
		OUT DX, AX
		
		MOV AX, 0A000h
		MOV ES, AX
		MOV AL, DRAW_PAGE
		MOV AH, 00h
		MOV CL, 13
		SHL AX, CL						;page * 2000h = offset of the page in video memory
		MOV DI, AX
		XOR AX, AX
		MOV CX, 1000h					;2000h bytes = 1000h words
		CLD
		REP STOSW
		
		POP DI
		POP ES
		RET
	CLEAN_SCREEN ENDP
	
	SWAP_PAGES PROC NEAR				; [NEW] display the page we just drew, draw on the other one next frame
		MOV AH, 05h
		MOV AL, DRAW_PAGE
		INT 10h
		XOR DRAW_PAGE, 01h
		RET
	SWAP_PAGES ENDP
	
	DRAW_PIXEL PROC NEAR
		; [FIX 5] clip: pixels outside the screen are skipped (negative values look huge when unsigned)
		CMP CX, WINDOW_WIDTH
		JAE DRAW_PIXEL_END
		CMP DX, WINDOW_HEIGHT
		JAE DRAW_PIXEL_END
		
		MOV AH, 0Ch			;set the configuration to write pixel
		MOV AL, BL			;choose the color
		MOV BH, DRAW_PAGE 	;[CHANGED] draw on the hidden page
		INT 10h				;execute the configuration
		
		DRAW_PIXEL_END:
		RET
	DRAW_PIXEL ENDP
	
	DRAW_PLAYER PROC NEAR
	
		CMP PLAYER_ORIENTATION, 00h
		JE DRAW_PLAYER_UP_CALL
		
		CMP PLAYER_ORIENTATION, 01h
		JE DRAW_PLAYER_RIGHT_CALL
		
		CMP PLAYER_ORIENTATION, 02h
		JE DRAW_PLAYER_DOWN_CALL
		
		CMP PLAYER_ORIENTATION, 03h
		JE DRAW_PLAYER_LEFT_CALL
	
		DRAW_PLAYER_UP_CALL:
			CALL DRAW_PLAYER_UP
			JMP SKIP_DRAW
	
		DRAW_PLAYER_DOWN_CALL:
			CALL DRAW_PLAYER_DOWN
			JMP SKIP_DRAW
		
		DRAW_PLAYER_LEFT_CALL:
			CALL DRAW_PLAYER_LEFT
			JMP SKIP_DRAW
			
		DRAW_PLAYER_RIGHT_CALL:
			CALL DRAW_PLAYER_RIGHT
			JMP SKIP_DRAW
		
		SKIP_DRAW:
			RET	
	DRAW_PLAYER ENDP
	
	DRAW_PLAYER_UP PROC NEAR				; draw the player for up orientation
		
		MOV AX, PLAYER_WIDTH				; calculate the middle of the player
		SHR AX, 1							; for drawing the triangle for orientation
		ADD AX, PLAYER_X					; depending on column position
		MOV DRAW_MARGIN_LEFT, AX
		INC AX
		MOV DRAW_MARGIN_RIGHT, AX
		
		MOV CX, DRAW_MARGIN_LEFT			;set the initial COLUMN of the player
		MOV DX, PLAYER_Y					;set the initial LINE of the player
		
		DRAW_PLAYER_UP_HORIZONTAL:
			MOV BL, WHITE					;choose color
			CALL DRAW_PIXEL
			
			INC CX							; next column
			MOV AX, CX						;CX - PLAYER_X < PLAYER_WIDTH => Draw pixel
			CMP AX, DRAW_MARGIN_RIGHT		; draw until margin right
			JNG DRAW_PLAYER_UP_HORIZONTAL
			
			;Draw vertical
			MOV AX, PLAYER_X				; decrement the left margin
			CMP DRAW_MARGIN_LEFT, AX
			JE SKIP_CALCULATE_MARGIN_UP		; if DRAW_MARGIN_LEFT = PLAYER_X stop incrementing and decrementing the margins
			
			MOV AX, DRAW_MARGIN_LEFT		; decrementing the left margin
			SUB AX, 1
			MOV DRAW_MARGIN_LEFT, AX
			
			MOV AX, DRAW_MARGIN_RIGHT		; incrementing the right margin
			INC AX
			MOV DRAW_MARGIN_RIGHT, AX
			
			SKIP_CALCULATE_MARGIN_UP:
				MOV CX, DRAW_MARGIN_LEFT		;go to left margin column
				INC DX							;move one line
				MOV AX, DX						
				SUB AX, PLAYER_Y				;DX - PLAYER_Y < PLAYER_HEIGHT => Draw pixel	
				CMP AX, PLAYER_HEIGHT
				JNG DRAW_PLAYER_UP_HORIZONTAL
			
		RET
	DRAW_PLAYER_UP ENDP
	
	DRAW_PLAYER_DOWN PROC NEAR				; draw the player for up orientation
		
		MOV AX, PLAYER_X
		MOV DRAW_MARGIN_LEFT, AX
		ADD AX, PLAYER_WIDTH 						
		MOV DRAW_MARGIN_RIGHT, AX
		
		MOV CX, DRAW_MARGIN_LEFT			;set the initial COLUMN of the player
		MOV DX, PLAYER_Y					;set the initial LINE of the player
		
		DRAW_PLAYER_DOWN_HORIZONTAL:
			MOV BL, WHITE					;choose color
			CALL DRAW_PIXEL
			
			INC CX							; next column
			MOV AX, CX						;CX - PLAYER_X < PLAYER_WIDTH => Draw pixel
			CMP AX, DRAW_MARGIN_RIGHT		; draw until margin right
			JNG DRAW_PLAYER_DOWN_HORIZONTAL
			
			;Draw vertical
			MOV AX, PLAYER_HEIGHT				; decrement the left margin
			SHR AX, 1
			ADD AX,PLAYER_Y
			CMP DX, AX
			JLE SKIP_CALCULATE_MARGIN_DOWN	; if DRAW_MARGIN_LEFT = PLAYER_X stop incrementing and decrementing the margins
			
			MOV AX, DRAW_MARGIN_LEFT		; decrementing the left margin
			ADD AX, 1
			MOV DRAW_MARGIN_LEFT, AX
			
			MOV AX, DRAW_MARGIN_RIGHT		; incrementing the right margin
			SUB AX, 1
			MOV DRAW_MARGIN_RIGHT, AX
			
			SKIP_CALCULATE_MARGIN_DOWN:
				MOV CX, DRAW_MARGIN_LEFT	;go to left margin column
				INC DX						;move one line
				MOV AX, DX						
				SUB AX, PLAYER_Y			;DX - PLAYER_Y < PLAYER_HEIGHT => Draw pixel	
				CMP AX, PLAYER_HEIGHT
				JNG DRAW_PLAYER_DOWN_HORIZONTAL
			
		RET
	DRAW_PLAYER_DOWN ENDP
	
	DRAW_PLAYER_LEFT PROC NEAR				; draw the player for up orientation
		
		MOV AX, PLAYER_WIDTH				; calculate the middle of the player
		SHR AX, 1							; for drawing the triangle for orientation
		ADD AX, PLAYER_X					; depending on column position
		MOV DRAW_MARGIN_LEFT, AX
		MOV AX, PLAYER_X
		ADD AX, PLAYER_WIDTH
		MOV DRAW_MARGIN_RIGHT, AX
		
		MOV CX, DRAW_MARGIN_LEFT			;set the initial COLUMN of the player
		MOV DX, PLAYER_Y					;set the initial LINE of the player
		
		DRAW_PLAYER_LEFT_HORIZONTAL:
			MOV BL, WHITE					;choose color
			CALL DRAW_PIXEL
			
			INC CX							; next column
			MOV AX, CX						;CX - PLAYER_X < PLAYER_WIDTH => Draw pixel
			CMP AX, DRAW_MARGIN_RIGHT		; draw until margin right
			JNG DRAW_PLAYER_LEFT_HORIZONTAL
			
			;Draw vertical
			MOV AX, PLAYER_HEIGHT				; decrement the left margin
			SHR AX, 1						
			ADD AX, PLAYER_Y
			CMP DX, AX
			JGE INCREMENT_MARGIN_LEFT		; if DRAW_MARGIN_LEFT = PLAYER_X stop incrementing and decrementing the margins
			
			MOV AX, DRAW_MARGIN_LEFT		; decrementing the left margin
			SUB AX, 1
			MOV DRAW_MARGIN_LEFT, AX
			JMP NEW_LINE_LEFT
			
			INCREMENT_MARGIN_LEFT:
				MOV AX, DRAW_MARGIN_LEFT		; decrementing the left margin
				INC AX
				MOV DRAW_MARGIN_LEFT, AX
			
			NEW_LINE_LEFT:
				MOV CX, DRAW_MARGIN_LEFT		;go to left margin column
				INC DX							;move one line
				MOV AX, DX						
				SUB AX, PLAYER_Y				;DX - PLAYER_Y < PLAYER_HEIGHT => Draw pixel	
				CMP AX, PLAYER_HEIGHT
				JNG DRAW_PLAYER_LEFT_HORIZONTAL
			
		RET
	DRAW_PLAYER_LEFT ENDP
	
	DRAW_PLAYER_RIGHT PROC NEAR				; draw the player for up orientation
		
		MOV AX, PLAYER_WIDTH
		SHR AX, 1
		ADD AX, PLAYER_X
		INC AX								; [FIX 12] start at X+8 so the tip reaches X+15 (exact mirror of LEFT)
		MOV DRAW_MARGIN_RIGHT, AX
		
		MOV CX, PLAYER_X					;set the initial COLUMN of the player
		MOV DX, PLAYER_Y					;set the initial LINE of the player
		
		DRAW_PLAYER_RIGHT_HORIZONTAL:
			MOV BL, WHITE					;choose color
			CALL DRAW_PIXEL
			
			INC CX							; next column
			MOV AX, CX						; CX - PLAYER_X < PLAYER_WIDTH => Draw pixel
			CMP AX, DRAW_MARGIN_RIGHT		; draw until margin right
			JNG DRAW_PLAYER_RIGHT_HORIZONTAL
			
			;Draw vertical
			MOV AX, PLAYER_HEIGHT				; decrement the left margin
			SHR AX, 1
			ADD AX,PLAYER_Y
			CMP DX, AX
			JGE DECREMENT_MARGIN_LEFT			; if DRAW_MARGIN_LEFT = PLAYER_X stop incrementing and decrementing the margins
			
			MOV AX, DRAW_MARGIN_RIGHT			; incrementing the right margin
			INC AX
			MOV DRAW_MARGIN_RIGHT, AX
			JMP NEW_LINE_RIGHT
			
			DECREMENT_MARGIN_LEFT:
				MOV AX, DRAW_MARGIN_RIGHT		; incrementing the right margin
				SUB AX, 1
				MOV DRAW_MARGIN_RIGHT, AX
			
			NEW_LINE_RIGHT:
				MOV CX, PLAYER_X	;go to left margin column
				INC DX						;move one line
				MOV AX, DX						
				SUB AX, PLAYER_Y			;DX - PLAYER_Y < PLAYER_HEIGHT => Draw pixel	
				CMP AX, PLAYER_HEIGHT
				JNG DRAW_PLAYER_RIGHT_HORIZONTAL
			
		RET
	DRAW_PLAYER_RIGHT ENDP

	MOVE_PLAYER PROC NEAR				; [REWRITTEN] read key -> move -> clamp to the screen
		MOV AH, 01h
		INT 16h
		JNZ KEY_WAITING
		JMP CLAMP_PLAYER				;no key waiting
		KEY_WAITING:
		
		MOV AH, 00h
		INT 16h
		MOV BX, AX						;keep the key
		MOV AX, 0C00h					;[FIX 9] flush the keyboard buffer (no queued-up keys)
		INT 21h
		MOV AX, BX
		
		CMP AL, 1Bh						; ESC
		JNE NOT_ESC
		CALL EXIT_GAME					; never returns
		NOT_ESC:
		
		CMP AH, 48h
		JE MOVE_PLAYER_UP
		CMP AH, 50h
		JE MOVE_PLAYER_DOWN
		CMP AH, 4Bh
		JE MOVE_PLAYER_LEFT
		CMP AH, 4Dh
		JE MOVE_PLAYER_RIGHT
		
		OR AL, 20h						; upper case -> lower case (Caps Lock)
		CMP AL, 77h			; if 'w' was pressed
		JE CALL_SPAWN_BULLET
		
		CMP AL, 71h			; if 'q' was pressed
		JE ROTATE_LEFT
		CMP AL, 65h			; if 'e' was pressed
		JE ROTATE_RIGHT
		JMP CLAMP_PLAYER
		
		MOVE_PLAYER_LEFT:
			MOV AX, PLAYER_VELOCITY
			SUB PLAYER_X, AX
			JMP CLAMP_PLAYER
			
		MOVE_PLAYER_RIGHT:
			MOV AX, PLAYER_VELOCITY
			ADD PLAYER_X, AX
			JMP CLAMP_PLAYER
			
		MOVE_PLAYER_UP:
			MOV AX, PLAYER_VELOCITY
			SUB PLAYER_Y, AX
			JMP CLAMP_PLAYER
			
		MOVE_PLAYER_DOWN:
			MOV AX, PLAYER_VELOCITY
			ADD PLAYER_Y, AX
			JMP CLAMP_PLAYER
		
		ROTATE_LEFT:
			CMP PLAYER_ORIENTATION, 00h
			JE OVERFLOW_LEFT
			SUB PLAYER_ORIENTATION, 1
			JMP CLAMP_PLAYER
		
		ROTATE_RIGHT:
			CMP PLAYER_ORIENTATION, 03h
			JE OVERFLOW_RIGHT
			ADD PLAYER_ORIENTATION, 1
			JMP CLAMP_PLAYER
		
		OVERFLOW_LEFT:
			MOV PLAYER_ORIENTATION, 03h
			JMP CLAMP_PLAYER
		
		OVERFLOW_RIGHT:
			MOV PLAYER_ORIENTATION, 00h
			JMP CLAMP_PLAYER
		
		CALL_SPAWN_BULLET:
			CALL SPAWN_BULLET
			JMP CLAMP_PLAYER
		
		; [FIX 4] keep the player inside the screen AFTER moving
		CLAMP_PLAYER:
			CMP PLAYER_X, 00h
			JGE CLAMP_X_RIGHT
			MOV PLAYER_X, 00h
		CLAMP_X_RIGHT:
			MOV AX, WINDOW_WIDTH
			SUB AX, PLAYER_WIDTH
			DEC AX						;320 - 15 - 1 = 304 (the player is 16 px wide)
			CMP PLAYER_X, AX
			JLE CLAMP_Y_TOP
			MOV PLAYER_X, AX
		CLAMP_Y_TOP:
			CMP PLAYER_Y, 00h
			JGE CLAMP_Y_BOTTOM
			MOV PLAYER_Y, 00h
		CLAMP_Y_BOTTOM:
			MOV AX, WINDOW_HEIGHT
			SUB AX, PLAYER_HEIGHT
			DEC AX						;200 - 15 - 1 = 184
			CMP PLAYER_Y, AX
			JLE CLAMP_DONE
			MOV PLAYER_Y, AX
		CLAMP_DONE:
		RET
	MOVE_PLAYER ENDP
	
	COLLISION_BULLET_ENEMY PROC NEAR
		; maxx1 > minx2 && minx1 < maxx2 && maxy1 > miny2 && miny1 < maxy2
		; BULLET_X + BULLET_RADIUS > ENEMY_X - ENEMY_RADIUS
		; BULLET_X - BULLET_RADIUS < ENEMY_X + ENEMY_RADIUS
		; BULLET_Y + BULLET_RADIUS > ENEMY_Y - ENEMY_RADIUS
		; BULLET_Y - BULLET_RADIUS < ENEMY_Y + ENEMY_RADIUS
		MOV SI, 00h
		LOOP_COLLISION_BULLETS:
			CMP SI, BULLET_BYTES
			JGE EXIT_LOOP_COLLISION_BULLETS_1
			
			MOV DX, BULLET_IS_SET[SI]
			CMP DX, 00h		
			JE COLLISION_BULLET_INCREMENT_SI_1
			
			MOV AX, BULLET_X[SI]
			MOV CURRENT_BULLET_X, AX
			
			MOV AX, BULLET_Y[SI]
			MOV CURRENT_BULLET_Y, AX
			
			MOV CURRENT_BULLET_PTR, SI
			
			MOV SI, 0
			LOOP_COLLISION_ENEMIES:
				CMP SI, ENEMY_BYTES
				JGE EXIT_LOOP_COLLISION_ENEMIES_1
				
				MOV DX, ENEMY_IS_SET[SI]
				CMP DX, 00h		
				JE COLLISION_ENEMY_INCREMENT_SI_1
				JNE CONTINUE_COLLISION_ENEMY
				
				EXIT_LOOP_COLLISION_BULLETS_1:
					JMP EXIT_LOOP_COLLISION_BULLETS
			
				COLLISION_BULLET_INCREMENT_SI_1:
					JMP COLLISION_BULLET_INCREMENT_SI
				
				EXIT_LOOP_COLLISION_ENEMIES_1:
					JMP EXIT_LOOP_COLLISION_ENEMIES
				
				COLLISION_ENEMY_INCREMENT_SI_1:
					JMP COLLISION_ENEMY_INCREMENT_SI
				
				CONTINUE_COLLISION_ENEMY:
					MOV AX, ENEMY_X[SI]
					MOV CURRENT_ENEMY_X, AX
					MOV AX, ENEMY_Y[SI]
					MOV CURRENT_ENEMY_Y, AX
					
					; BULLET_X + BULLET_RADIUS > ENEMY_X - ENEMY_RADIUS
					MOV AX, CURRENT_BULLET_X
					ADD AX, BULLET_RADIUS
					MOV BX, CURRENT_ENEMY_X
					SUB BX, ENEMY_RADIUS
					CMP AX, BX
					JNG COLLISION_ENEMY_INCREMENT_SI
					
					; BULLET_X - BULLET_RADIUS < ENEMY_X + ENEMY_RADIUS
					MOV AX, CURRENT_BULLET_X
					SUB AX, BULLET_RADIUS
					MOV BX, CURRENT_ENEMY_X
					ADD BX, ENEMY_RADIUS
					CMP AX, BX
					JNL COLLISION_ENEMY_INCREMENT_SI
					
					; [FIX 2] BULLET_Y + BULLET_RADIUS > ENEMY_Y - ENEMY_RADIUS   (the + / - were swapped with the next check)
					MOV AX, CURRENT_BULLET_Y
					ADD AX, BULLET_RADIUS
					MOV BX, CURRENT_ENEMY_Y
					SUB BX, ENEMY_RADIUS
					CMP AX, BX
					JNG COLLISION_ENEMY_INCREMENT_SI
					
					; [FIX 2] BULLET_Y - BULLET_RADIUS < ENEMY_Y + ENEMY_RADIUS
					MOV AX, CURRENT_BULLET_Y
					SUB AX, BULLET_RADIUS
					MOV BX, CURRENT_ENEMY_Y
					ADD BX, ENEMY_RADIUS
					CMP AX, BX
					JNL COLLISION_ENEMY_INCREMENT_SI
					
					INC SCORE					; [NEW] +1 point for every enemy hit
					CALL DESTROY_ENEMY
					CALL SPAWN_ENEMY			; [FIX 6] a new enemy appears (SPAWN_ENEMY keeps SI)
					JMP COLLISION_DESTROY_BULLET
					
				COLLISION_ENEMY_INCREMENT_SI:
					ADD SI, 2					; [FIX 1] DW arrays => step 2
			JMP LOOP_COLLISION_ENEMIES
			
			EXIT_LOOP_COLLISION_ENEMIES:
			
			MOV SI, CURRENT_BULLET_PTR
			JMP COLLISION_BULLET_INCREMENT_SI
			
			COLLISION_DESTROY_BULLET:
				MOV SI, CURRENT_BULLET_PTR
				CALL DESTROY_BULLET
			
			COLLISION_BULLET_INCREMENT_SI:
				ADD SI, 2						; [FIX 1]
			
		JMP LOOP_COLLISION_BULLETS
		EXIT_LOOP_COLLISION_BULLETS:
		RET
	COLLISION_BULLET_ENEMY ENDP
	
	SPAWN_BULLET PROC NEAR
		MOV SI, 00h
		
		LOOP_SPAWN_BULLETS:
			CMP SI, BULLET_BYTES
			JGE EXIT_LOOP_SPAWN_BULLETS
		
			MOV DX, BULLET_IS_SET[SI]
			CMP DX, 00h						; IF BULLET IS NOT SET
			JNE SPAWN_INCREMENT_SI
			
			MOV BULLET_IS_SET[SI], 01h
			MOV AX, PLAYER_WIDTH
			SHR AX, 1
			ADD AX, PLAYER_X
			MOV BULLET_X[SI], AX
			MOV AX, PLAYER_HEIGHT
			SHR AX, 1
			ADD AX, PLAYER_Y
			MOV BULLET_Y[SI], AX
			MOV AX, PLAYER_ORIENTATION
			MOV BULLET_DIRECTION[SI], AX
			JMP EXIT_LOOP_SPAWN_BULLETS
			
			SPAWN_INCREMENT_SI:
				ADD SI, 2					; [FIX 1]
				
		JMP LOOP_SPAWN_BULLETS
		
		EXIT_LOOP_SPAWN_BULLETS:
		
		RET
	SPAWN_BULLET ENDP
	
	
	MOVE_BULLETS PROC NEAR
		MOV SI, 0
		LOOP_MOVE_BULLETS:
			CMP SI, BULLET_BYTES
			JGE EXIT_LOOP_MOVE_BULLETS_1
			
			; [CHANGED] one single "is the bullet active?" test: BULLET_IS_SET
			CMP BULLET_IS_SET[SI], 00h
			JE MOVE_BULLET_INCREMENT_SI_1
			
			MOV DX, BULLET_DIRECTION[SI]
			
			CMP DX, 00h
			JE MOVE_BULLET_BOTTOM_TOP
			CMP DX, 01h
			JE MOVE_BULLET_LEFT_RIGHT
			CMP DX, 02h
			JE MOVE_BULLET_TOP_BOTTOM
			CMP DX, 03h
			JE MOVE_BULLET_RIGHT_LEFT
			
			MOVE_BULLET_TOP_BOTTOM:
				MOV DX, BULLET_Y[SI]
				MOV AX, BULLET_VELOCITY
				ADD DX, AX
				CMP DX, WINDOW_HEIGHT
				JGE MOVE_DESTROY_BULLET
				MOV BULLET_Y[SI], DX
				JMP MOVE_BULLET_INCREMENT_SI
				
			MOVE_BULLET_BOTTOM_TOP:
				MOV DX, BULLET_Y[SI]
				MOV AX, BULLET_VELOCITY
				SUB DX, AX
				CMP DX, 00h
				JLE MOVE_DESTROY_BULLET
				MOV BULLET_Y[SI], DX
				JMP MOVE_BULLET_INCREMENT_SI
			
			EXIT_LOOP_MOVE_BULLETS_1:
				JMP EXIT_LOOP_MOVE_BULLETS
			
			MOVE_BULLET_INCREMENT_SI_1:
				JMP MOVE_BULLET_INCREMENT_SI
			
			MOVE_BULLET_LEFT_RIGHT:
				MOV DX, BULLET_X[SI]
				MOV AX, BULLET_VELOCITY
				ADD DX, AX
				CMP DX, WINDOW_WIDTH
				JGE MOVE_DESTROY_BULLET
				MOV BULLET_X[SI], DX
				JMP MOVE_BULLET_INCREMENT_SI
				
			MOVE_BULLET_RIGHT_LEFT:
				MOV DX, BULLET_X[SI]
				MOV AX, BULLET_VELOCITY
				SUB DX, AX
				CMP DX, 0
				JLE MOVE_DESTROY_BULLET
				MOV BULLET_X[SI], DX
				JMP MOVE_BULLET_INCREMENT_SI
			
			MOVE_DESTROY_BULLET:
				CALL DESTROY_BULLET
				
			MOVE_BULLET_INCREMENT_SI:	
			ADD SI, 2						; [FIX 1]
			
		JMP LOOP_MOVE_BULLETS
		EXIT_LOOP_MOVE_BULLETS:	
		RET
	MOVE_BULLETS ENDP 
	
	DESTROY_BULLET PROC NEAR
		MOV BULLET_X[SI], 00h
		MOV BULLET_Y[SI], 00h
		MOV BULLET_DIRECTION[SI], 04h
		MOV BULLET_IS_SET[SI], 00h
		
		RET
	DESTROY_BULLET ENDP
	
	DRAW_BULLETS PROC NEAR
		MOV SI, 0
		
		LOOP_DRAW_BULLETS:
			CMP SI, BULLET_BYTES
			JGE EXIT_LOOP_DRAW_BULLETS
		
			CMP BULLET_IS_SET[SI], 00h		; [CHANGED] draw only active bullets
			JE DRAW_BULLETS_INCREMENT_SI
			
			MOV AX, BULLET_X[SI]
			MOV x_center, AX
			MOV AX, BULLET_Y[SI]
			MOV y_center, AX
			MOV AX, BULLET_RADIUS
			MOV RADIUS, AX
			MOV BL, GREEN
			CALL DRAW_CIRCLE
				
			DRAW_BULLETS_INCREMENT_SI:
				ADD SI, 2					; [FIX 1]
				
		JMP LOOP_DRAW_BULLETS
		
		EXIT_LOOP_DRAW_BULLETS:
			RET
	DRAW_BULLETS ENDP
	
	DESTROY_ENEMY PROC NEAR
		MOV ENEMY_Y[SI], 00h
		MOV ENEMY_X[SI], 00h
		MOV ENEMY_IS_SET[SI], 00h
		RET
	DESTROY_ENEMY ENDP
	
	MOVE_ENEMIES PROC NEAR
		MOV SI, 0
		LOOP_MOVE_ENEMIES:
			CMP SI, ENEMY_BYTES
			JGE EXIT_LOOP_MOVE_ENEMIES_1
			
			; [CHANGED] an enemy exists only if ENEMY_IS_SET = 1 (X=0 / Y=0 are valid positions)
			CMP ENEMY_IS_SET[SI], 00h
			JE MOVE_INCREMENT_SI_1
			
			MOV DX, ENEMY_DIRECTION[SI]
			CMP DX, 00h
			JE MOVE_TOP_BOTTOM
			CMP DX, 01h
			JE MOVE_BOTTOM_TOP
			CMP DX, 02h
			JE MOVE_LEFT_RIGHT
			CMP DX, 03h
			JE MOVE_RIGHT_LEFT
			JMP MOVE_INCREMENT_SI			;unknown direction: ignore
			
			EXIT_LOOP_MOVE_ENEMIES_1:
				JMP EXIT_LOOP_MOVE_ENEMIES
			
			MOVE_INCREMENT_SI_1:
				JMP MOVE_INCREMENT_SI
			
			MOVE_TOP_BOTTOM:
				MOV DX, ENEMY_Y[SI]
				MOV AX, ENEMY_VELOCITY
				ADD DX, AX
				MOV ENEMY_Y[SI], DX
				CMP DX, WINDOW_HEIGHT
				JGE MOVE_RESPAWN
				JMP MOVE_INCREMENT_SI
				
			MOVE_BOTTOM_TOP:
				MOV DX, ENEMY_Y[SI]
				MOV AX, ENEMY_VELOCITY
				SUB DX, AX
				MOV ENEMY_Y[SI], DX
				CMP DX, 00h
				JLE MOVE_RESPAWN
				JMP MOVE_INCREMENT_SI
				
			MOVE_LEFT_RIGHT:
				MOV DX, ENEMY_X[SI]
				MOV AX, ENEMY_VELOCITY
				ADD DX, AX
				MOV ENEMY_X[SI], DX
				CMP DX, WINDOW_WIDTH
				JGE MOVE_RESPAWN
				JMP MOVE_INCREMENT_SI
				
			MOVE_RIGHT_LEFT:
				MOV DX, ENEMY_X[SI]
				MOV AX, ENEMY_VELOCITY
				SUB DX, AX
				MOV ENEMY_X[SI], DX
				CMP DX, 00h
				JLE MOVE_RESPAWN
				JMP MOVE_INCREMENT_SI
			
			; [FIX 6] the enemy left the screen: free its slot and spawn a new one (SI stays valid)
			MOVE_RESPAWN:
				CALL DESTROY_ENEMY
				CALL SPAWN_ENEMY
				
			MOVE_INCREMENT_SI:	
			ADD SI, 2						; [FIX 1]
		JMP LOOP_MOVE_ENEMIES
		EXIT_LOOP_MOVE_ENEMIES:	
		RET
	MOVE_ENEMIES ENDP
	
	DRAW_ENEMIES PROC NEAR
		MOV SI, 0
		
		LOOP_DRAW_ENEMIES:
			CMP SI, ENEMY_BYTES
			JGE EXIT_LOOP_DRAW_ENEMIES
		
			CMP ENEMY_IS_SET[SI], 00h
			JE DRAW_INCREMENT_SI
			
			MOV AX, ENEMY_X[SI]
			MOV x_center, AX
			MOV AX, ENEMY_Y[SI]
			MOV y_center, AX
			MOV BL, RED
			MOV AX, ENEMY_RADIUS
			MOV RADIUS, AX
			CALL DRAW_CIRCLE
				
			DRAW_INCREMENT_SI:
				ADD SI, 2					; [FIX 1]
				
		JMP LOOP_DRAW_ENEMIES
		
		EXIT_LOOP_DRAW_ENEMIES:
			RET
	DRAW_ENEMIES ENDP
	
	
	DRAW_SCORE PROC NEAR					; [NEW] "SCOR:00042" in the top-right corner
		; 1) convert SCORE to 5 decimal digits inside SCORE_TEXT (positions 5..9)
		MOV AX, SCORE
		MOV CX, 10
		MOV SI, 9
		SCORE_DIGIT:
			XOR DX, DX
			DIV CX						;DX = last digit, AX = rest
			ADD DL, '0'
			MOV SCORE_TEXT[SI], DL
			DEC SI
			CMP SI, 4
			JG SCORE_DIGIT
		
		; 2) draw the 10 characters with the BIOS font, on the hidden page
		MOV SI, 0
		SCORE_CHAR:
			MOV AX, SI
			ADD AL, SCORE_COL
			MOV DL, AL					;column
			MOV DH, 00h					;row 0
			MOV BH, DRAW_PAGE
			MOV AH, 02h					;set cursor position (on page BH)
			INT 10h
			
			MOV AL, SCORE_TEXT[SI]
			MOV AH, 09h					;write character at the cursor (does not move it)
			MOV BH, DRAW_PAGE
			MOV BL, WHITE
			MOV CX, 1
			INT 10h
			
			INC SI
			CMP SI, 10
			JB SCORE_CHAR
		RET
	DRAW_SCORE ENDP
	
	SPAWN_ENEMY PROC NEAR					; [REWRITTEN] spawns in the first free slot, keeps SI
		PUSH SI
		MOV SI, 0
		
		FIND_FREE_ENEMY:
			CMP SI, ENEMY_BYTES
			JGE SPAWN_ENEMY_EXIT			;no free slot
			CMP ENEMY_IS_SET[SI], 00h
			JE FREE_ENEMY_FOUND
			ADD SI, 2
			JMP FIND_FREE_ENEMY
		
		FREE_ENEMY_FOUND:
			MOV AH, 00h
			INT 1Ah							;CX:DX = clock ticks, used as a random number
			
			MOV AX, DX
			MOV DX, 0
			MOV CX, 10
			DIV CX							;DX = remainder, 0..9
			MOV AX, DX
			MOV CX, 20h
			MUL CX							;AX = 0..288 (10 lanes of 32 px)
			ADD AX, 10h						;[FIX 3] centre of the lane: 16..304 (the old code stored CX = always 32)
			MOV ENEMY_X[SI], AX
			MOV AX, WINDOW_HEIGHT			; Y POSITION
			MOV ENEMY_Y[SI], AX
			MOV ENEMY_DIRECTION[SI], 01h
			MOV ENEMY_IS_SET[SI], 01h		;[FIX 1b] the old code never set this -> collisions never ran
		
		SPAWN_ENEMY_EXIT:
			POP SI
			RET
	SPAWN_ENEMY ENDP
	
	DRAW_CIRCLE PROC NEAR
		MOV AX, RADIUS
		MOV x_value, AX
		MOV y_value, 00h
		MOV decision, 01h
		
		
		mov ax, x_value
		sub decision, ax
		 
		drawcircle:
		
		mov cx, x_value ;Octonant 1
		add cx, x_center ;( x_value + x_center,  y_value + y_center)
		mov dx, y_value
		add dx, y_center
		CALL DRAW_PIXEL
		
		mov cx, x_value ;Octonant 4
		neg cx
		add cx, x_center ;( -x_value + x_center,  y_value + y_center)
		CALL DRAW_PIXEL
		
		mov cx, y_value ;Octonant 2
		add cx, x_center ;( y_value + x_center,  x_value + y_center)
		mov dx, x_value
		add dx, y_center
		CALL DRAW_PIXEL
		
		mov cx, y_value ;Octonant 3
		neg cx
		add cx, x_center ;( -y_value + x_center,  x_value + y_center)
		CALL DRAW_PIXEL
		
		mov cx, x_value ;Octonant 7
		add cx, x_center ;( x_value + x_center,  -y_value + y_center)
		mov dx, y_value
		neg dx
		add dx, y_center
		CALL DRAW_PIXEL
		
		mov cx, x_value ;Octonant 5
		neg cx
		add cx, x_center ;( -x_value + x_center,  -y_value + y_center)
		CALL DRAW_PIXEL

		mov cx, y_value ;Octonant 8
		add cx, x_center ;( y_value + x_center,  -x_value + y_center)
		mov dx, x_value
		neg dx
		add dx, y_center
		CALL DRAW_PIXEL
		
		mov cx, y_value ;Octonant 6
		neg cx
		add cx, x_center ;( -y_value + x_center,  -x_value + y_center)
		CALL DRAW_PIXEL
		
		inc y_value

		condition1:
		cmp decision,0
		jg condition2
		mov cx, y_value
		shl cx, 1
		jmp condition3
		
		condition2:
		dec x_value
		mov cx, y_value
		mov ax, x_value
		shl cx, 1
		shl ax, 1
		sub cx, ax
		
		condition3:
		inc cx
		add decision, cx
		mov ax, y_value
		mov dx, x_value
		cmp ax, dx
		jg readkey
		jmp drawcircle
		 
		;==========================
		readkey:

		RET
	DRAW_CIRCLE ENDP

CODE ENDS
END MAIN								; [FIX 10] explicit entry point
