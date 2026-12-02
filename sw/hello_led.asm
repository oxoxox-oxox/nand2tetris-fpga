// On-board demo for ZYNQ-7020 Hack CPU:
// - Cycles PL_LED[2:0] from 1..7..0 every 500 ms (or 100 ms while KEY0/KEY1 pressed)
// - Prints "Hello Hack! <digit>\r\n" over UART3 (115200 8N1) each cycle

    // Initialize led_cnt (R0) = 1 so LED0 turns on immediately after reset
    @1
    D=A
    @R0
    M=D

(MAIN_LOOP)
    // last_ms (R3) = TIMER_MS
    @TIMER_MS
    D=M
    @R3
    M=D

    // LED = led_cnt (R0)
    @R0
    D=M
    @LED
    M=D

    // Print "Hello Hack! "
    @72     // 'H'
    D=A
    @R1
    M=D
    @RET_0
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_0)

    @101    // 'e'
    D=A
    @R1
    M=D
    @RET_1
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_1)

    @108    // 'l'
    D=A
    @R1
    M=D
    @RET_2
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_2)

    @108    // 'l'
    D=A
    @R1
    M=D
    @RET_3
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_3)

    @111    // 'o'
    D=A
    @R1
    M=D
    @RET_4
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_4)

    @32     // ' '
    D=A
    @R1
    M=D
    @RET_5
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_5)

    @72     // 'H'
    D=A
    @R1
    M=D
    @RET_6
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_6)

    @97     // 'a'
    D=A
    @R1
    M=D
    @RET_7
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_7)

    @99     // 'c'
    D=A
    @R1
    M=D
    @RET_8
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_8)

    @107    // 'k'
    D=A
    @R1
    M=D
    @RET_9
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_9)

    @33     // '!'
    D=A
    @R1
    M=D
    @RET_10
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_10)

    @32     // ' '
    D=A
    @R1
    M=D
    @RET_11
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_11)

    // Print '0' + R0
    @48
    D=A
    @R0
    D=D+M
    @R1
    M=D
    @RET_DIGIT
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_DIGIT)

    // Print '\r' (13)
    @13
    D=A
    @R1
    M=D
    @RET_CR
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_CR)

    // Print '\n' (10)
    @10
    D=A
    @R1
    M=D
    @RET_LF
    D=A
    @R2
    M=D
    @PRINT_CHAR
    0;JMP
(RET_LF)

    // Choose delay_ms (R4): 100 ms if any KEY pressed, else 500 ms
    @KEY
    D=M
    @SLOW_DELAY
    D;JEQ
    @100
    D=A
    @R4
    M=D
    @WAIT_LOOP
    0;JMP
(SLOW_DELAY)
    @500
    D=A
    @R4
    M=D

(WAIT_LOOP)
    // Wait while (TIMER_MS - last_ms) - delay_ms < 0
    @TIMER_MS
    D=M
    @R3
    D=D-M
    @R4
    D=D-M
    @WAIT_LOOP
    D;JLT

    // led_cnt = (led_cnt + 1) & 7
    @R0
    D=M+1
    @7
    D=D&A
    @R0
    M=D

    @MAIN_LOOP
    0;JMP

// Subroutine: wait until UART TX idle, send R1[7:0], return to address in R2
(PRINT_CHAR)
    @UART_STAT
    D=M
    @PRINT_CHAR
    D;JNE
    @R1
    D=M
    @UART_DATA
    M=D
    @R2
    A=M
    0;JMP
