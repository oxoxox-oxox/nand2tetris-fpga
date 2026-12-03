#!/usr/bin/env python3
"""Generate sw/tetris.asm — playable Tetris for Nand2Tetris Hack CPU on ZYNQ-7020."""

from pathlib import Path

BOARD_BASE = 256      # 20 x 10 = 200 words (256..455)
ROW_OFF_BASE = 460    # 20 words: r * 10 (460..479)
SCR_ROW_BASE = 480    # 20 words: 16384 + (8 + r * 12) * 32 + 11 (480..499)
DR_BASE = 512         # 7 * 4 * 4 = 112 words (512..623)
DC_BASE = 640         # 7 * 4 * 4 = 112 words (640..751)
SEG_BASE = 768        # 10 words: 7-segment masks for 0..9 (768..777)

# 7 Tetrominoes x 4 rotations x 4 (dr, dc) cells
TETROMINOES = [
    # 0: I
    [
        [(1, 0), (1, 1), (1, 2), (1, 3)],
        [(0, 2), (1, 2), (2, 2), (3, 2)],
        [(2, 0), (2, 1), (2, 2), (2, 3)],
        [(0, 1), (1, 1), (2, 1), (3, 1)],
    ],
    # 1: O
    [
        [(0, 1), (0, 2), (1, 1), (1, 2)],
        [(0, 1), (0, 2), (1, 1), (1, 2)],
        [(0, 1), (0, 2), (1, 1), (1, 2)],
        [(0, 1), (0, 2), (1, 1), (1, 2)],
    ],
    # 2: T
    [
        [(0, 1), (1, 0), (1, 1), (1, 2)],
        [(0, 1), (1, 1), (1, 2), (2, 1)],
        [(1, 0), (1, 1), (1, 2), (2, 1)],
        [(0, 1), (1, 0), (1, 1), (2, 1)],
    ],
    # 3: S
    [
        [(0, 1), (0, 2), (1, 0), (1, 1)],
        [(0, 1), (1, 1), (1, 2), (2, 2)],
        [(1, 1), (1, 2), (2, 0), (2, 1)],
        [(0, 0), (1, 0), (1, 1), (2, 1)],
    ],
    # 4: Z
    [
        [(0, 0), (0, 1), (1, 1), (1, 2)],
        [(0, 2), (1, 1), (1, 2), (2, 1)],
        [(1, 0), (1, 1), (2, 1), (2, 2)],
        [(0, 1), (1, 0), (1, 1), (2, 0)],
    ],
    # 5: J
    [
        [(0, 0), (1, 0), (1, 1), (1, 2)],
        [(0, 1), (0, 2), (1, 1), (2, 1)],
        [(1, 0), (1, 1), (1, 2), (2, 2)],
        [(0, 1), (1, 1), (2, 0), (2, 1)],
    ],
    # 6: L
    [
        [(0, 2), (1, 0), (1, 1), (1, 2)],
        [(0, 1), (1, 1), (2, 1), (2, 2)],
        [(1, 0), (1, 1), (1, 2), (2, 0)],
        [(0, 0), (0, 1), (1, 1), (2, 1)],
    ],
]

SEG_MASKS = [63, 6, 91, 79, 102, 109, 125, 7, 127, 111]


class AsmBuilder:
    def __init__(self) -> None:
        self.lines: list[str] = []
        self.uid = 0

    def label(self, prefix: str) -> str:
        self.uid += 1
        return f"{prefix}_{self.uid}"

    def emit(self, *items: str) -> None:
        for item in items:
            self.lines.append(item)

    def call(self, sub: str, ret_var: str = "sub_ret") -> None:
        ret_lbl = self.label(f"RET_{sub}")
        self.emit(
            f"@{ret_lbl}",
            "D=A",
            f"@{ret_var}",
            "M=D",
            f"@{sub}",
            "0;JMP",
            f"({ret_lbl})",
        )

    def print_str(self, text: str) -> None:
        for ch in text:
            code = ord(ch)
            self.emit(f"@{code}", "D=A", "@print_arg", "M=D")
            self.call("PRINT_CHAR", "uart_ret")

    def print_decimal(self, var_name: str) -> None:
        """Print non-negative value in var_name (0..999) in decimal over UART."""
        lbl_h = self.label("DEC_H")
        lbl_h_done = self.label("DEC_H_DONE")
        lbl_t = self.label("DEC_T")
        lbl_t_done = self.label("DEC_T_DONE")
        lbl_skip_h = self.label("DEC_SKIP_H")
        lbl_skip_t = self.label("DEC_SKIP_T")

        self.emit(
            f"@{var_name}",
            "D=M",
            "@rem_val",
            "M=D",
            "@R1",
            "M=0",  # hundreds
            f"({lbl_h})",
            "@rem_val",
            "D=M",
            "@100",
            "D=D-A",
            f"@{lbl_h_done}",
            "D;JLT",
            "@rem_val",
            "M=D",
            "@R1",
            "M=M+1",
            f"@{lbl_h}",
            "0;JMP",
            f"({lbl_h_done})",
            "@R2",
            "M=0",  # tens
            f"({lbl_t})",
            "@rem_val",
            "D=M",
            "@10",
            "D=D-A",
            f"@{lbl_t_done}",
            "D;JLT",
            "@rem_val",
            "M=D",
            "@R2",
            "M=M+1",
            f"@{lbl_t}",
            "0;JMP",
            f"({lbl_t_done})",
            # Print hundreds if > 0
            "@R1",
            "D=M",
            f"@{lbl_skip_h}",
            "D;JEQ",
            "@48",
            "D=D+A",
            "@print_arg",
            "M=D",
        )
        self.call("PRINT_CHAR", "uart_ret")
        self.emit(
            f"({lbl_skip_h})",
            # Print tens if hundreds > 0 or tens > 0
            "@R1",
            "D=M",
            "@R2",
            "D=D|M",
            f"@{lbl_skip_t}",
            "D;JEQ",
            "@R2",
            "D=M",
            "@48",
            "D=D+A",
            "@print_arg",
            "M=D",
        )
        self.call("PRINT_CHAR", "uart_ret")
        self.emit(
            f"({lbl_skip_t})",
            "@rem_val",
            "D=M",
            "@48",
            "D=D+A",
            "@print_arg",
            "M=D",
        )
        self.call("PRINT_CHAR", "uart_ret")

    def build(self) -> str:
        self.emit("// Playable Tetris for Nand2Tetris Hack CPU on ZYNQ-7020")
        self.emit("// Auto-generated by sw/tools/gen_tetris.py")
        self.emit("")

        # ------------------------------------------------------------
        # Startup & table initialization
        # ------------------------------------------------------------
        self.emit(
            "@21845",
            "D=A",
            "@lfsr",
            "M=D",
            "@prev_key",
            "M=0",
            "@key_time",
            "M=0",
        )

        # ROW_OFF_BASE[0..19] and SCR_ROW_BASE[0..19]
        for r in range(20):
            row_off = r * 10
            scr_base = 16384 + (8 + r * 12) * 32 + 11
            self.emit(
                f"@{row_off}",
                "D=A",
                f"@{ROW_OFF_BASE + r}",
                "M=D",
                f"@{scr_base}",
                "D=A",
                f"@{SCR_ROW_BASE + r}",
                "M=D",
            )

        # DR_BASE and DC_BASE
        for p_idx, rots in enumerate(TETROMINOES):
            for rot_idx, cells in enumerate(rots):
                for c_idx, (dr, dc) in enumerate(cells):
                    idx = (p_idx << 4) + (rot_idx << 2) + c_idx
                    self.emit(
                        f"@{dr}",
                        "D=A",
                        f"@{DR_BASE + idx}",
                        "M=D",
                        f"@{dc}",
                        "D=A",
                        f"@{DC_BASE + idx}",
                        "M=D",
                    )

        # SEG_BASE[0..9]
        for d_idx, mask in enumerate(SEG_MASKS):
            self.emit(
                f"@{mask}",
                "D=A",
                f"@{SEG_BASE + d_idx}",
                "M=D",
            )

        self.call("INIT_GAME", "sub_ret")

        # ------------------------------------------------------------
        # Main Loop
        # ------------------------------------------------------------
        self.emit("(MAIN_LOOP)")
        self.emit(
            "@KBD",
            "D=M",
            "@key_val",
            "M=D",
            "@NO_KEY",
            "D;JEQ",
            # Key is pressed: check if new key or repeat interval >= 150 ms
            "@prev_key",
            "D=D-M",
            "@HANDLE_KEY",
            "D;JNE",
            "@TIMER_MS",
            "D=M",
            "@key_time",
            "D=D-M",
            "@150",
            "D=D-A",
            "@CHECK_GRAVITY",
            "D;JLT",
            "(HANDLE_KEY)",
            "@key_val",
            "D=M",
            "@prev_key",
            "M=D",
            "@TIMER_MS",
            "D=M",
            "@key_time",
            "M=D",
            # Stir LFSR with TIMER_MS on human keypress
            "@lfsr",
            "D=M",
            "@TIMER_MS",
            "D=D+M",
            "@32767",
            "D=D&A",
            "@lfsr",
            "M=D",
        )

        # Restart keys: 'r' (114), 'R' (82), Enter (128)
        for rk in (114, 82, 128):
            self.emit(
                "@key_val",
                "D=M",
                f"@{rk}",
                "D=D-A",
                "@DO_RESTART",
                "D;JEQ",
            )

        # If game_over != 0, skip gameplay controls
        self.emit(
            "@game_over",
            "D=M",
            "@CHECK_GRAVITY",
            "D;JNE",
        )

        # Left: 130, 'a'(97), 'A'(65)
        for lk in (130, 97, 65):
            self.emit("@key_val", "D=M", f"@{lk}", "D=D-A", "@ACT_LEFT", "D;JEQ")
        # Right: 132, 'd'(100), 'D'(68)
        for rk in (132, 100, 68):
            self.emit("@key_val", "D=M", f"@{rk}", "D=D-A", "@ACT_RIGHT", "D;JEQ")
        # Rotate: 131, 'w'(119), 'W'(87), Space(32)
        for uk in (131, 119, 87, 32):
            self.emit("@key_val", "D=M", f"@{uk}", "D=D-A", "@ACT_ROTATE", "D;JEQ")
        # Soft drop: 133, 's'(115), 'S'(83)
        for dk in (133, 115, 83):
            self.emit("@key_val", "D=M", f"@{dk}", "D=D-A", "@ACT_DROP", "D;JEQ")
        self.emit("@CHECK_GRAVITY", "0;JMP")

        self.emit(
            "(NO_KEY)",
            "@prev_key",
            "M=0",
            "@CHECK_GRAVITY",
            "0;JMP",
            "(DO_RESTART)",
        )
        self.call("INIT_GAME", "sub_ret")
        self.emit("@MAIN_LOOP", "0;JMP")

        # --- Actions ---
        self.emit(
            "(ACT_LEFT)",
            "@cur_r",
            "D=M",
            "@test_r",
            "M=D",
            "@cur_c",
            "D=M-1",
            "@test_c",
            "M=D",
            "@cur_rot",
            "D=M",
            "@test_rot",
            "M=D",
        )
        self.call("CHECK_FIT", "fit_ret")
        self.emit("@fit_ok", "D=M", "@CHECK_GRAVITY", "D;JEQ")
        self.emit("@draw_val", "M=0")
        self.call("DRAW_ACTIVE", "draw_ret")
        self.emit("@cur_c", "M=M-1", "@draw_val", "M=1")
        self.call("DRAW_ACTIVE", "draw_ret")
        self.emit("@CHECK_GRAVITY", "0;JMP")

        self.emit(
            "(ACT_RIGHT)",
            "@cur_r",
            "D=M",
            "@test_r",
            "M=D",
            "@cur_c",
            "D=M+1",
            "@test_c",
            "M=D",
            "@cur_rot",
            "D=M",
            "@test_rot",
            "M=D",
        )
        self.call("CHECK_FIT", "fit_ret")
        self.emit("@fit_ok", "D=M", "@CHECK_GRAVITY", "D;JEQ")
        self.emit("@draw_val", "M=0")
        self.call("DRAW_ACTIVE", "draw_ret")
        self.emit("@cur_c", "M=M+1", "@draw_val", "M=1")
        self.call("DRAW_ACTIVE", "draw_ret")
        self.emit("@CHECK_GRAVITY", "0;JMP")

        self.emit(
            "(ACT_ROTATE)",
            "@cur_r",
            "D=M",
            "@test_r",
            "M=D",
            "@cur_c",
            "D=M",
            "@test_c",
            "M=D",
            "@cur_rot",
            "D=M+1",
            "@3",
            "D=D&A",
            "@test_rot",
            "M=D",
        )
        self.call("CHECK_FIT", "fit_ret")
        self.emit("@fit_ok", "D=M", "@CHECK_GRAVITY", "D;JEQ")
        self.emit("@draw_val", "M=0")
        self.call("DRAW_ACTIVE", "draw_ret")
        self.emit("@test_rot", "D=M", "@cur_rot", "M=D", "@draw_val", "M=1")
        self.call("DRAW_ACTIVE", "draw_ret")
        self.emit("@CHECK_GRAVITY", "0;JMP")

        self.emit(
            "(ACT_DROP)",
            "@TIMER_MS",
            "D=M",
            "@last_drop_ms",
            "M=D",
        )
        self.call("STEP_DOWN", "sub_ret")
        self.emit("@MAIN_LOOP", "0;JMP")

        # --- Gravity ---
        self.emit(
            "(CHECK_GRAVITY)",
            "@game_over",
            "D=M",
            "@MAIN_LOOP",
            "D;JNE",
            "@TIMER_MS",
            "D=M",
            "@last_drop_ms",
            "D=D-M",
            "@500",
            "D=D-A",
            "@MAIN_LOOP",
            "D;JLT",
            "@TIMER_MS",
            "D=M",
            "@last_drop_ms",
            "M=D",
        )
        self.call("STEP_DOWN", "sub_ret")
        self.emit("@MAIN_LOOP", "0;JMP")

        # ------------------------------------------------------------
        # STEP_DOWN: move active piece down 1 row, or lock & clear
        # ------------------------------------------------------------
        self.emit(
            "(STEP_DOWN)",
            "@sub_ret",
            "D=M",
            "@step_ret",
            "M=D",
            "@cur_r",
            "D=M+1",
            "@test_r",
            "M=D",
            "@cur_c",
            "D=M",
            "@test_c",
            "M=D",
            "@cur_rot",
            "D=M",
            "@test_rot",
            "M=D",
        )
        self.call("CHECK_FIT", "fit_ret")
        self.emit("@fit_ok", "D=M", "@STEP_LOCK", "D;JEQ")
        self.emit("@draw_val", "M=0")
        self.call("DRAW_ACTIVE", "draw_ret")
        self.emit("@cur_r", "M=M+1", "@draw_val", "M=1")
        self.call("DRAW_ACTIVE", "draw_ret")
        self.emit("@step_ret", "A=M", "0;JMP")

        self.emit("(STEP_LOCK)")
        self.call("LOCK_AND_CLEAR", "board_ret")
        self.emit("@step_ret", "A=M", "0;JMP")

        # ------------------------------------------------------------
        # INIT_GAME
        # ------------------------------------------------------------
        self.emit(
            "(INIT_GAME)",
            "@sub_ret",
            "D=M",
            "@init_ret",
            "M=D",
            # Clear board[0..199]
            f"@{BOARD_BASE}",
            "D=A",
            "@tmp_addr",
            "M=D",
            "@200",
            "D=A",
            "@R1",
            "M=D",
            "(CLR_BRD_LOOP)",
            "@tmp_addr",
            "A=M",
            "M=0",
            "@tmp_addr",
            "M=M+1",
            "@R1",
            "MD=M-1",
            "@CLR_BRD_LOOP",
            "D;JGT",
            "@score",
            "M=0",
            "@LED",
            "M=0",
            "@game_over",
            "M=0",
        )
        self.call("CLEAR_SCREEN_AND_FRAME", "draw_ret")
        self.call("NEXT_RAND_PIECE", "next_ret")
        self.emit("@R1", "D=M", "@next_piece", "M=D")
        self.call("SPAWN_PIECE", "spawn_ret")
        self.call("DRAW_SCORE", "score_ret")
        self.emit("@draw_val", "M=1")
        self.call("DRAW_ACTIVE", "draw_ret")
        self.emit(
            "@TIMER_MS",
            "D=M",
            "@last_drop_ms",
            "M=D",
        )
        self.print_str("TETRIS START\r\n")
        self.emit("@init_ret", "A=M", "0;JMP")

        # ------------------------------------------------------------
        # CLEAR_SCREEN_AND_FRAME
        # ------------------------------------------------------------
        self.emit(
            "(CLEAR_SCREEN_AND_FRAME)",
            "@SCREEN",
            "D=A",
            "@tmp_addr",
            "M=D",
            "@8192",
            "D=A",
            "@R1",
            "M=D",
            "(CLR_SCR_LOOP)",
            "@tmp_addr",
            "A=M",
            "M=0",
            "@tmp_addr",
            "M=M+1",
            "@R1",
            "MD=M-1",
            "@CLR_SCR_LOOP",
            "D;JGT",
            # Left & right vertical walls of playfield (y = 5..250 -> 246 rows)
            # Left wall: col 10, word = 16384 + 5*32 + 10 = 16554, pattern = ~8191 (0xE000)
            "@16554",
            "D=A",
            "@tmp_addr",
            "M=D",
            "@246",
            "D=A",
            "@R1",
            "M=D",
            "(DRAW_VWALL)",
            "@8191",
            "D=!A",
            "@tmp_addr",
            "A=M",
            "M=D",
            "@tmp_addr",
            "D=M",
            "@11",  # col 21 = col 10 + 11
            "D=D+A",
            "A=D",
            "M=1",
            "M=M+1",
            "M=M+1",
            "M=M+1",
            "M=M+1",
            "M=M+1",
            "M=M+1",  # value = 7 (0x0007)
            "@32",
            "D=A",
            "@tmp_addr",
            "M=D+M",
            "@R1",
            "MD=M-1",
            "@DRAW_VWALL",
            "D;JGT",
        )
        # Top bar (y=5..7) & bottom bar (y=248..250), cols 11..20 (0xFFFF)
        for y_bar in (5, 6, 7, 248, 249, 250):
            base_w = 16384 + y_bar * 32 + 11
            self.emit(
                f"@{base_w}",
                "D=A",
                "@tmp_addr",
                "M=D",
                "@10",
                "D=A",
                "@R1",
                "M=D",
                f"(HBAR_{y_bar})",
                "@tmp_addr",
                "A=M",
                "M=-1",
                "@tmp_addr",
                "M=M+1",
                "@R1",
                "MD=M-1",
                f"@HBAR_{y_bar}",
                "D;JGT",
            )

        # NEXT preview box: cols 23..28, y=24..99
        for y_bar in (24, 25, 98, 99):
            base_w = 16384 + y_bar * 32 + 23
            self.emit(
                f"@{base_w}",
                "D=A",
                "@tmp_addr",
                "M=D",
                "@6",
                "D=A",
                "@R1",
                "M=D",
                f"(NBAR_{y_bar})",
                "@tmp_addr",
                "A=M",
                "M=-1",
                "@tmp_addr",
                "M=M+1",
                "@R1",
                "MD=M-1",
                f"@NBAR_{y_bar}",
                "D;JGT",
            )
        self.emit(
            "@17175",  # 16384 + 24*32 + 23
            "D=A",
            "@tmp_addr",
            "M=D",
            "@76",
            "D=A",
            "@R1",
            "M=D",
            "(DRAW_NBOX_V)",
            "@3",
            "D=A",
            "@tmp_addr",
            "A=M",
            "M=D",
            "@16383",
            "D=!A",  # 0xC000
            "@R2",
            "M=D",
            "@tmp_addr",
            "D=M",
            "@5",
            "D=D+A",  # col 28 = col 23 + 5
            "@R3",
            "M=D",
            "@R2",
            "D=M",
            "@R3",
            "A=M",
            "M=D",
            "@32",
            "D=A",
            "@tmp_addr",
            "M=D+M",
            "@R1",
            "MD=M-1",
            "@DRAW_NBOX_V",
            "D;JGT",
            "@draw_ret",
            "A=M",
            "0;JMP",
        )

        # ------------------------------------------------------------
        # NEXT_RAND_PIECE -> returns 0..6 in R1
        # ------------------------------------------------------------
        self.emit(
            "(NEXT_RAND_PIECE)",
            "@lfsr",
            "D=M",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "@lfsr",
            "D=D+M",
            "@12345",
            "D=D+A",
            "@32767",
            "D=D&A",
            "@lfsr",
            "M=D",
            "@TIMER_MS",
            "D=D+M",
            "@31",
            "D=D&A",
            "@R1",
            "M=D",
            "(MOD7_LOOP)",
            "@R1",
            "D=M",
            "@7",
            "D=D-A",
            "@MOD7_DONE",
            "D;JLT",
            "@R1",
            "M=D",
            "@MOD7_LOOP",
            "0;JMP",
            "(MOD7_DONE)",
            "@next_ret",
            "A=M",
            "0;JMP",
        )

        # ------------------------------------------------------------
        # SPAWN_PIECE: cur_piece = next_piece, pick new next_piece, draw NEXT box
        # ------------------------------------------------------------
        self.emit(
            "(SPAWN_PIECE)",
            "@next_piece",
            "D=M",
            "@cur_piece",
            "M=D",
            "@cur_rot",
            "M=0",
            "@cur_r",
            "M=0",
            "@3",
            "D=A",
            "@cur_c",
            "M=D",
        )
        self.call("NEXT_RAND_PIECE", "next_ret")
        self.emit("@R1", "D=M", "@next_piece", "M=D")

        # Clear NEXT preview interior (cols 24..27, y = 32..87 -> 56 scanlines)
        self.emit(
            "@17432",  # 16384 + 32*32 + 24
            "D=A",
            "@tmp_addr",
            "M=D",
            "@56",
            "D=A",
            "@R1",
            "M=D",
            "(CLR_NEXT_LOOP)",
            "@tmp_addr",
            "A=M",
            "M=0",
            "A=A+1",
            "M=0",
            "A=A+1",
            "M=0",
            "A=A+1",
            "M=0",
            "@32",
            "D=A",
            "@tmp_addr",
            "M=D+M",
            "@R1",
            "MD=M-1",
            "@CLR_NEXT_LOOP",
            "D;JGT",
        )
        # Draw 4 tiles of next_piece (rot=0) in NEXT box
        self.emit(
            "@0",
            "D=A",
            "@cell_i",
            "M=D",
            "(DRAW_NEXT_CELLS)",
            "@next_piece",
            "D=M",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "@cell_i",
            "D=D+M",
            "@tmp_idx",
            "M=D",
            f"@{DR_BASE}",
            "A=D+A",
            "D=M",  # dr (0..3)
            "@tile_r",
            "M=D",
            "@tmp_idx",
            "D=M",
            f"@{DC_BASE}",
            "A=D+A",
            "D=M",  # dc (0..3)
            "@tile_c",
            "M=D",
            # word_addr = 16384 + (38 + tile_r*12)*32 + 24 + tile_c = 17624 + tile_r*384 + tile_c
            "@17624",
            "D=A",
            "@tile_c",
            "D=D+M",
            "@tmp_addr",
            "M=D",
            "@tile_r",
            "D=M",
            "@NEXT_MUL_DONE",
            "D;JEQ",
            "@R2",
            "M=D",
            "(NEXT_MUL_LOOP)",
            "@384",
            "D=A",
            "@tmp_addr",
            "M=D+M",
            "@R2",
            "MD=M-1",
            "@NEXT_MUL_LOOP",
            "D;JGT",
            "(NEXT_MUL_DONE)",
            "@10",
            "D=A",
            "@R1",
            "M=D",
            "(DRAW_NTILE_LOOP)",
            "@32766",
            "D=A",
            "@tmp_addr",
            "A=M",
            "M=D",
            "@32",
            "D=A",
            "@tmp_addr",
            "M=D+M",
            "@R1",
            "MD=M-1",
            "@DRAW_NTILE_LOOP",
            "D;JGT",
            "@cell_i",
            "M=M+1",
            "D=M",
            "@4",
            "D=D-A",
            "@DRAW_NEXT_CELLS",
            "D;JLT",
            "@spawn_ret",
            "A=M",
            "0;JMP",
        )

        # ------------------------------------------------------------
        # CHECK_FIT(test_r, test_c, test_rot) -> sets fit_ok (0/1)
        # ------------------------------------------------------------
        self.emit(
            "(CHECK_FIT)",
            "@fit_ok",
            "M=0",
            "@cell_i",
            "M=0",
            "(FIT_LOOP)",
            # idx = cur_piece*16 + test_rot*4 + cell_i
            "@cur_piece",
            "D=M",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "@R1",
            "M=D",
            "@test_rot",
            "D=M",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "@R1",
            "D=D+M",
            "@cell_i",
            "D=D+M",
            "@tmp_idx",
            "M=D",
            # r = test_r + DR[idx]
            f"@{DR_BASE}",
            "A=D+A",
            "D=M",
            "@test_r",
            "D=D+M",
            "@tile_r",
            "M=D",
            "@FIT_FAIL",
            "D;JLT",
            "@20",
            "D=D-A",
            "@FIT_FAIL",
            "D;JGE",
            # c = test_c + DC[idx]
            "@tmp_idx",
            "D=M",
            f"@{DC_BASE}",
            "A=D+A",
            "D=M",
            "@test_c",
            "D=D+M",
            "@tile_c",
            "M=D",
            "@FIT_FAIL",
            "D;JLT",
            "@10",
            "D=D-A",
            "@FIT_FAIL",
            "D;JGE",
            # check board[ROW_OFF[tile_r] + tile_c] == 0
            "@tile_r",
            "D=M",
            f"@{ROW_OFF_BASE}",
            "A=D+A",
            "D=M",
            "@tile_c",
            "D=D+M",
            f"@{BOARD_BASE}",
            "A=D+A",
            "D=M",
            "@FIT_FAIL",
            "D;JNE",
            "@cell_i",
            "M=M+1",
            "D=M",
            "@4",
            "D=D-A",
            "@FIT_LOOP",
            "D;JLT",
            "@fit_ok",
            "M=1",
            "(FIT_FAIL)",
            "@fit_ret",
            "A=M",
            "0;JMP",
        )

        # ------------------------------------------------------------
        # DRAW_ACTIVE(draw_val) -> draws/erases 4 cells of cur_piece
        # ------------------------------------------------------------
        self.emit(
            "(DRAW_ACTIVE)",
            "@cell_i",
            "M=0",
            "(DACT_LOOP)",
            "@cur_piece",
            "D=M",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "@R1",
            "M=D",
            "@cur_rot",
            "D=M",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "@R1",
            "D=D+M",
            "@cell_i",
            "D=D+M",
            "@tmp_idx",
            "M=D",
            f"@{DR_BASE}",
            "A=D+A",
            "D=M",
            "@cur_r",
            "D=D+M",
            "@tile_r",
            "M=D",
            "@tmp_idx",
            "D=M",
            f"@{DC_BASE}",
            "A=D+A",
            "D=M",
            "@cur_c",
            "D=D+M",
            "@tile_c",
            "M=D",
        )
        self.call("DRAW_TILE", "sub_ret")
        self.emit(
            "@cell_i",
            "M=M+1",
            "D=M",
            "@4",
            "D=D-A",
            "@DACT_LOOP",
            "D;JLT",
            "@draw_ret",
            "A=M",
            "0;JMP",
        )

        # ------------------------------------------------------------
        # DRAW_TILE(tile_r, tile_c, draw_val)
        # ------------------------------------------------------------
        self.emit(
            "(DRAW_TILE)",
            "@tile_r",
            "D=M",
            f"@{SCR_ROW_BASE}",
            "A=D+A",
            "D=M",
            "@tile_c",
            "D=D+M",
            "@32",
            "D=D+A",  # start at scanline +1 inside 12px row
            "@tmp_addr",
            "M=D",
            "@draw_val",
            "D=M",
            "@DTILE_ZERO",
            "D;JEQ",
            "@32766",
            "D=A",
            "@R2",
            "M=D",
            "@DTILE_GO",
            "0;JMP",
            "(DTILE_ZERO)",
            "@R2",
            "M=0",
            "(DTILE_GO)",
            "@10",
            "D=A",
            "@R1",
            "M=D",
            "(DTILE_LOOP)",
            "@R2",
            "D=M",
            "@tmp_addr",
            "A=M",
            "M=D",
            "@32",
            "D=A",
            "@tmp_addr",
            "M=D+M",
            "@R1",
            "MD=M-1",
            "@DTILE_LOOP",
            "D;JGT",
            "@sub_ret",
            "A=M",
            "0;JMP",
        )

        # ------------------------------------------------------------
        # DRAW_BOARD: redraw all 200 cells from RAM
        # ------------------------------------------------------------
        self.emit(
            "(DRAW_BOARD)",
            "@tile_r",
            "M=0",
            "(DB_ROW)",
            "@tile_c",
            "M=0",
            "(DB_COL)",
            "@tile_r",
            "D=M",
            f"@{ROW_OFF_BASE}",
            "A=D+A",
            "D=M",
            "@tile_c",
            "D=D+M",
            f"@{BOARD_BASE}",
            "A=D+A",
            "D=M",
            "@draw_val",
            "M=D",
        )
        self.call("DRAW_TILE", "sub_ret")
        self.emit(
            "@tile_c",
            "M=M+1",
            "D=M",
            "@10",
            "D=D-A",
            "@DB_COL",
            "D;JLT",
            "@tile_r",
            "M=M+1",
            "D=M",
            "@20",
            "D=D-A",
            "@DB_ROW",
            "D;JLT",
            "@draw_ret",
            "A=M",
            "0;JMP",
        )

        # ------------------------------------------------------------
        # LOCK_AND_CLEAR
        # ------------------------------------------------------------
        self.emit(
            "(LOCK_AND_CLEAR)",
            # Write active piece 4 cells into board RAM
            "@cell_i",
            "M=0",
            "(LOCK_CELL_LOOP)",
            "@cur_piece",
            "D=M",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "@R1",
            "M=D",
            "@cur_rot",
            "D=M",
            "A=D",
            "D=D+A",
            "A=D",
            "D=D+A",
            "@R1",
            "D=D+M",
            "@cell_i",
            "D=D+M",
            "@tmp_idx",
            "M=D",
            f"@{DR_BASE}",
            "A=D+A",
            "D=M",
            "@cur_r",
            "D=D+M",
            f"@{ROW_OFF_BASE}",
            "A=D+A",
            "D=M",
            "@R1",
            "M=D",
            "@tmp_idx",
            "D=M",
            f"@{DC_BASE}",
            "A=D+A",
            "D=M",
            "@cur_c",
            "D=D+M",
            "@R1",
            "D=D+M",
            f"@{BOARD_BASE}",
            "A=D+A",
            "M=1",
            "@cell_i",
            "M=M+1",
            "D=M",
            "@4",
            "D=D-A",
            "@LOCK_CELL_LOOP",
            "D;JLT",
            # Scan rows 19 down to 0 for full lines
            "@lines_cleared",
            "M=0",
            "@19",
            "D=A",
            "@scan_r",
            "M=D",
            "(SCAN_ROW_LOOP)",
            "@scan_r",
            "D=M",
            "@SCAN_DONE",
            "D;JLT",
            f"@{ROW_OFF_BASE}",
            "A=D+A",
            "D=M",
            f"@{BOARD_BASE}",
            "D=D+A",
            "@tmp_addr",
            "M=D",
            "@10",
            "D=A",
            "@col_c",
            "M=D",
            "(CHK_FULL_LOOP)",
            "@tmp_addr",
            "A=M",
            "D=M",
            "@ROW_NOT_FULL",
            "D;JEQ",
            "@tmp_addr",
            "M=M+1",
            "@col_c",
            "MD=M-1",
            "@CHK_FULL_LOOP",
            "D;JGT",
            # Row scan_r is full! Shift rows above down
            "@lines_cleared",
            "M=M+1",
            "@scan_r",
            "D=M",
            "@shift_r",
            "M=D",
            "(SHIFT_ROW_LOOP)",
            "@shift_r",
            "D=M",
            "@CLR_TOP_ROW",
            "D;JLE",
            "D=D-1",
            f"@{ROW_OFF_BASE}",
            "A=D+A",
            "D=M",
            f"@{BOARD_BASE}",
            "D=D+A",
            "@R1",
            "M=D",  # src row ptr
            "@shift_r",
            "D=M",
            f"@{ROW_OFF_BASE}",
            "A=D+A",
            "D=M",
            f"@{BOARD_BASE}",
            "D=D+A",
            "@R2",
            "M=D",  # dst row ptr
            "@10",
            "D=A",
            "@col_c",
            "M=D",
            "(COPY_ROW_LOOP)",
            "@R1",
            "A=M",
            "D=M",
            "@R2",
            "A=M",
            "M=D",
            "@R1",
            "M=M+1",
            "@R2",
            "M=M+1",
            "@col_c",
            "MD=M-1",
            "@COPY_ROW_LOOP",
            "D;JGT",
            "@shift_r",
            "M=M-1",
            "@SHIFT_ROW_LOOP",
            "0;JMP",
            "(CLR_TOP_ROW)",
            f"@{BOARD_BASE}",
            "D=A",
            "@tmp_addr",
            "M=D",
            "@10",
            "D=A",
            "@col_c",
            "M=D",
            "(CLR_TOP_LOOP)",
            "@tmp_addr",
            "A=M",
            "M=0",
            "@tmp_addr",
            "M=M+1",
            "@col_c",
            "MD=M-1",
            "@CLR_TOP_LOOP",
            "D;JGT",
            # Re-check same scan_r because rows shifted down into it
            "@SCAN_ROW_LOOP",
            "0;JMP",
            "(ROW_NOT_FULL)",
            "@scan_r",
            "M=M-1",
            "@SCAN_ROW_LOOP",
            "0;JMP",
            "(SCAN_DONE)",
            "@lines_cleared",
            "D=M",
            "@NO_LINES",
            "D;JEQ",
            "@score",
            "M=D+M",
            "D=M",
            "@7",
            "D=D&A",
            "@LED",
            "M=D",
        )
        self.call("DRAW_BOARD", "draw_ret")
        self.call("DRAW_SCORE", "score_ret")
        self.print_str("LINE! Score: ")
        self.print_decimal("score")
        self.print_str("\r\n")

        self.emit("(NO_LINES)")
        self.call("SPAWN_PIECE", "spawn_ret")
        self.emit(
            "@cur_r",
            "D=M",
            "@test_r",
            "M=D",
            "@cur_c",
            "D=M",
            "@test_c",
            "M=D",
            "@cur_rot",
            "D=M",
            "@test_rot",
            "M=D",
        )
        self.call("CHECK_FIT", "fit_ret")
        self.emit("@fit_ok", "D=M", "@SPAWN_OK", "D;JNE")

        # Game over!
        self.emit(
            "@game_over",
            "M=1",
            "@7",
            "D=A",
            "@LED",
            "M=D",
            # Draw bold banner bar across playfield middle (y=122..133, cols 11..20)
            "@20299",  # 16384 + 122*32 + 11
            "D=A",
            "@tmp_addr",
            "M=D",
            "@12",
            "D=A",
            "@R1",
            "M=D",
            "(GO_BANNER_ROW)",
            "@tmp_addr",
            "D=M",
            "@R2",
            "M=D",
            "@10",
            "D=A",
            "@R3",
            "M=D",
            "(GO_BANNER_COL)",
            "@21845",
            "D=A",
            "@R2",
            "A=M",
            "M=D",
            "@R2",
            "M=M+1",
            "@R3",
            "MD=M-1",
            "@GO_BANNER_COL",
            "D;JGT",
            "@32",
            "D=A",
            "@tmp_addr",
            "M=D+M",
            "@R1",
            "MD=M-1",
            "@GO_BANNER_ROW",
            "D;JGT",
        )
        self.print_str("GAME OVER! Score: ")
        self.print_decimal("score")
        self.print_str(" (Press R)\r\n")
        self.emit("@board_ret", "A=M", "0;JMP")

        self.emit("(SPAWN_OK)", "@draw_val", "M=1")
        self.call("DRAW_ACTIVE", "draw_ret")
        self.emit(
            "@TIMER_MS",
            "D=M",
            "@last_drop_ms",
            "M=D",
            "@board_ret",
            "A=M",
            "0;JMP",
        )

        # ------------------------------------------------------------
        # DRAW_SCORE: draw 3-digit 7-seg score at cols 24, 25, 26 (y=140)
        # ------------------------------------------------------------
        self.emit(
            "(DRAW_SCORE)",
            "@score",
            "D=M",
            "@rem_val",
            "M=D",
            "@R4",
            "M=0",  # hundreds
            "(DS_H)",
            "@rem_val",
            "D=M",
            "@100",
            "D=D-A",
            "@DS_H_DONE",
            "D;JLT",
            "@rem_val",
            "M=D",
            "@R4",
            "M=M+1",
            "@DS_H",
            "0;JMP",
            "(DS_H_DONE)",
            "@R5",
            "M=0",  # tens
            "(DS_T)",
            "@rem_val",
            "D=M",
            "@10",
            "D=D-A",
            "@DS_T_DONE",
            "D;JLT",
            "@rem_val",
            "M=D",
            "@R5",
            "M=M+1",
            "@DS_T",
            "0;JMP",
            "(DS_T_DONE)",
            # Draw hundreds at col 24 (16384 + 140*32 + 24 = 20888)
            "@R4",
            "D=M",
            "@digit_val",
            "M=D",
            "@20888",
            "D=A",
            "@digit_col",
            "M=D",
        )
        self.call("DRAW_DIGIT", "digit_ret")
        # Draw tens at col 25 (20889)
        self.emit(
            "@R5",
            "D=M",
            "@digit_val",
            "M=D",
            "@20889",
            "D=A",
            "@digit_col",
            "M=D",
        )
        self.call("DRAW_DIGIT", "digit_ret")
        # Draw ones at col 26 (20890)
        self.emit(
            "@rem_val",
            "D=M",
            "@digit_val",
            "M=D",
            "@20890",
            "D=A",
            "@digit_col",
            "M=D",
        )
        self.call("DRAW_DIGIT", "digit_ret")
        self.emit("@score_ret", "A=M", "0;JMP")

        # ------------------------------------------------------------
        # DRAW_DIGIT(digit_val, digit_col = top word addr)
        # ------------------------------------------------------------
        self.emit(
            "(DRAW_DIGIT)",
            # Clear 28 scanlines at digit_col
            "@digit_col",
            "D=M",
            "@tmp_addr",
            "M=D",
            "@28",
            "D=A",
            "@R1",
            "M=D",
            "(DD_CLR)",
            "@tmp_addr",
            "A=M",
            "M=0",
            "@32",
            "D=A",
            "@tmp_addr",
            "M=D+M",
            "@R1",
            "MD=M-1",
            "@DD_CLR",
            "D;JGT",
            # Load seg_mask = SEG_BASE[digit_val] into R6
            "@digit_val",
            "D=M",
            f"@{SEG_BASE}",
            "A=D+A",
            "D=M",
            "@R6",
            "M=D",
        )
        # Emit helper for 7 segments
        segments = [
            (1, 0, 3, 16380),    # a: top (y+0..2)
            (2, 2, 12, 12288),   # b: top-right (y+2..13)
            (4, 14, 12, 12288),  # c: bottom-right (y+14..25)
            (8, 25, 3, 16380),   # d: bottom (y+25..27)
            (16, 14, 12, 12),    # e: bottom-left (y+14..25)
            (32, 2, 12, 12),     # f: top-left (y+2..13)
            (64, 13, 3, 16380),  # g: middle (y+13..15)
        ]
        for bit_mask, y_off, height, pat in segments:
            skip_lbl = self.label("SEG_SKIP")
            loop_lbl = self.label("SEG_LOOP")
            self.emit(
                "@R6",
                "D=M",
                f"@{bit_mask}",
                "D=D&A",
                f"@{skip_lbl}",
                "D;JEQ",
                f"@{y_off * 32}",
                "D=A",
                "@digit_col",
                "D=D+M",
                "@tmp_addr",
                "M=D",
                f"@{height}",
                "D=A",
                "@R1",
                "M=D",
                f"({loop_lbl})",
                f"@{pat}",
                "D=A",
                "@tmp_addr",
                "A=M",
                "M=D|M",
                "@32",
                "D=A",
                "@tmp_addr",
                "M=D+M",
                "@R1",
                "MD=M-1",
                f"@{loop_lbl}",
                "D;JGT",
                f"({skip_lbl})",
            )
        self.emit("@digit_ret", "A=M", "0;JMP")

        # ------------------------------------------------------------
        # PRINT_CHAR(print_arg) -> sends byte over UART, returns to uart_ret
        # ------------------------------------------------------------
        self.emit(
            "(PRINT_CHAR)",
            "@UART_STAT",
            "D=M",
            "@PRINT_CHAR",
            "D;JNE",
            "@print_arg",
            "D=M",
            "@UART_DATA",
            "M=D",
            "@uart_ret",
            "A=M",
            "0;JMP",
        )

        return "\n".join(self.lines) + "\n"


def main() -> None:
    out_path = Path(__file__).resolve().parent.parent / "tetris.asm"
    asm_text = AsmBuilder().build()
    out_path.write_text(asm_text, encoding="utf-8")
    print(f"Generated {out_path} ({len(asm_text.splitlines())} lines)")


if __name__ == "__main__":
    main()
