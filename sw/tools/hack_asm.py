#!/usr/bin/env python3
"""Two-pass Nand2Tetris Hack Assembler with project MMIO built-in symbols."""

import sys
from pathlib import Path

COMP_TABLE = {
    "0":   "0101010",
    "1":   "0111111",
    "-1":  "0111010",
    "D":   "0001100",
    "A":   "0110000",
    "!D":  "0001101",
    "!A":  "0110001",
    "-D":  "0001111",
    "-A":  "0110011",
    "D+1": "0011111",
    "A+1": "0110111",
    "D-1": "0001110",
    "A-1": "0110010",
    "D+A": "0000010",
    "D-A": "0010011",
    "A-D": "0000111",
    "D&A": "0000000",
    "D|A": "0010101",
    "M":   "1110000",
    "!M":  "1110001",
    "-M":  "1110011",
    "M+1": "1110111",
    "M-1": "1110010",
    "D+M": "1000010",
    "D-M": "1010011",
    "M-D": "1000111",
    "D&M": "1000000",
    "D|M": "1010101",
}

JUMP_TABLE = {
    "":    "000",
    "JGT": "001",
    "JEQ": "010",
    "JGE": "011",
    "JLT": "100",
    "JNE": "101",
    "JLE": "110",
    "JMP": "111",
}


def build_symbol_table() -> dict[str, int]:
    """Initialize standard Hack and MMIO built-in symbols."""
    symbols = {
        "SP": 0,
        "LCL": 1,
        "ARG": 2,
        "THIS": 3,
        "THAT": 4,
        "SCREEN": 16384,
        "KBD": 24576,
        "LED": 16384,
        "KEY": 16385,
        "UART_STAT": 16386,
        "UART_DATA": 16387,
        "TIMER_MS": 16388,
    }
    for i in range(16):
        symbols[f"R{i}"] = i
    return symbols


def strip_line(raw: str) -> str:
    """Remove // comments and all whitespace from a source line."""
    no_comment = raw.split("//", 1)[0]
    return "".join(no_comment.split())


def encode_dest(dest: str, line_no: int) -> str:
    """Encode dest field (A->bit5, D->bit4, M->bit3)."""
    if not set(dest).issubset({"A", "D", "M"}):
        raise ValueError(f"Line {line_no}: invalid dest '{dest}'")
    if len(set(dest)) != len(dest):
        raise ValueError(f"Line {line_no}: duplicate register in dest '{dest}'")
    a_bit = "1" if "A" in dest else "0"
    d_bit = "1" if "D" in dest else "0"
    m_bit = "1" if "M" in dest else "0"
    return a_bit + d_bit + m_bit


def assemble(lines: list[str]) -> list[str]:
    """Assemble Hack assembly source lines into 16-bit binary strings."""
    symbols = build_symbol_table()
    instructions: list[tuple[int, str]] = []

    # Pass 1: strip comments/whitespace and record (LABEL) -> ROM address
    rom_addr = 0
    for line_no, raw in enumerate(lines, start=1):
        clean = strip_line(raw)
        if not clean:
            continue
        if clean.startswith("(") and clean.endswith(")"):
            label = clean[1:-1]
            if not label:
                raise ValueError(f"Line {line_no}: empty label '()'")
            if label in symbols:
                raise ValueError(f"Line {line_no}: duplicate or reserved label '{label}'")
            symbols[label] = rom_addr
        else:
            instructions.append((line_no, clean))
            rom_addr += 1

    # Pass 2: encode A-instructions and C-instructions
    next_var_addr = 16
    output: list[str] = []

    for line_no, inst in instructions:
        if inst.startswith("@"):
            sym = inst[1:]
            if not sym:
                raise ValueError(f"Line {line_no}: missing symbol/value after '@'")
            if sym.isdigit():
                val = int(sym, 10)
                if not (0 <= val <= 32767):
                    raise ValueError(f"Line {line_no}: A-instruction constant {val} out of range [0, 32767]")
            else:
                if sym not in symbols:
                    symbols[sym] = next_var_addr
                    next_var_addr += 1
                val = symbols[sym]
            output.append(f"0{val:015b}")
        else:
            dest = ""
            rest = inst
            if "=" in rest:
                dest, rest = rest.split("=", 1)
                if not dest:
                    raise ValueError(f"Line {line_no}: empty dest before '=' in '{inst}'")
            if ";" in rest:
                comp, jump = rest.split(";", 1)
                if not jump:
                    raise ValueError(f"Line {line_no}: empty jump after ';' in '{inst}'")
            else:
                comp, jump = rest, ""

            if comp not in COMP_TABLE:
                raise ValueError(f"Line {line_no}: unknown comp mnemonic '{comp}' in '{inst}'")
            if jump not in JUMP_TABLE:
                raise ValueError(f"Line {line_no}: unknown jump mnemonic '{jump}' in '{inst}'")

            dest_bits = encode_dest(dest, line_no)
            output.append("111" + COMP_TABLE[comp] + dest_bits + JUMP_TABLE[jump])

    return output


def main() -> int:
    if len(sys.argv) != 3:
        print("Usage: python hack_asm.py <input.asm> <output.hack>", file=sys.stderr)
        return 1

    in_path = Path(sys.argv[1])
    out_path = Path(sys.argv[2])

    lines = in_path.read_text(encoding="utf-8").splitlines()
    machine_code = assemble(lines)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(machine_code) + "\n", encoding="utf-8")
    print(f"Assembled {len(machine_code)} instructions: {in_path} -> {out_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
