# nand2tetris-fpga

**English** | [简体中文](README_zh.md)

A Verilog implementation of the **Nand2Tetris Hack Computer** targeting the programmable logic (PL) side of an **ALIENTEK ZYNQ-7020** development board (50 MHz system clock).

This repository implements the Hack CPU, synchronous BRAM-backed instruction ROM and data RAM, memory-mapped peripherals (PL LEDs, push-button keys, millisecond timer, and UART TX), and a two-pass Python Hack assembler. An on-board demo (`sw/hello_led.asm`) cycles the 3 PL LEDs through a 3-bit binary counter every 500 ms (or 100 ms while holding `PL_KEY0`/`PL_KEY1`) and prints `Hello Hack! <num>` over UART at `115200 8N1`.

---

## Repository Structure

```text
nand2tetris-fpga/
├── rtl/
│   ├── core/
│   │   ├── hack_alu.v          # 16-bit Hack ALU
│   │   ├── hack_cpu.v          # 2-cycle (S_FETCH / S_EXEC) Hack CPU core
│   │   ├── hack_rom.v          # Synchronous-read instruction ROM
│   │   └── hack_ram.v          # Synchronous-read/write 16K x 16-bit data RAM
│   ├── periph/
│   │   ├── uart_tx.v           # Parameterized UART transmitter (115200 8N1)
│   │   └── mmio_bridge.v       # Memory map decoder + LED/KEY/UART/Timer MMIO
│   └── top/
│       ├── hack_soc.v          # Board-agnostic SoC top (ROM + CPU + MMIO)
│       └── zynq_pl_top.v       # ZYNQ-7020 PL top (POR, 2-FF input sync)
├── sim/
│   ├── tb_hack_alu.v           # ALU testbench (18 ops + boundary cases)
│   ├── tb_hack_cpu.v           # CPU + ROM + RAM testbench (sum 1..10 = 55)
│   └── tb_hack_soc.v           # Full SoC testbench (LED + UART decoding)
├── sw/
│   ├── tools/
│   │   └── hack_asm.py         # Two-pass Hack assembler with MMIO symbols
│   ├── hello_led.asm           # On-board LED counter & UART print demo
│   └── build/
│       ├── hello_led.hack
│       ├── soc_test.hack
│       └── sum10.hack
└── constraints/
    └── zynq_pl.xdc             # ZYNQ-7020 PL pinout & 50 MHz clock constraint
```

---

## Architecture & Memory Map

- **2-Cycle Execution (`S_FETCH` / `S_EXEC`)**: Xilinx Block RAM (BRAM) has 1-cycle synchronous read latency. `hack_cpu` executes each Hack instruction in 2 clock cycles (25 MIPS @ 50 MHz): `S_FETCH` issues `pc` and `addressM` to latch `instr` and `inM`; `S_EXEC` runs the ALU, updates `A`/`D`/`PC`, and asserts single-cycle `writeM` / `readM` strobes.

### Instruction Format (`instr[15:0]`)

- **A-Instruction (`instr[15] == 0`)**: `0 vvvvvvvvvvvvvvv` — loads the 15-bit unsigned constant `instr[14:0]` into the `A` register (`reg_a <= instr`).
- **C-Instruction (`instr[15] == 1`)**: `111 a c1c2c3c4c5c6 d1d2d3 j1j2j3`

| Bit(s) | Field | Description |
| :--- | :---: | :--- |
| `instr[15]` | Opcode | `0` = A-instruction, `1` = C-instruction |
| `instr[14:13]` | Reserved | Fixed `11` for C-instructions (unused by hardware) |
| `instr[12]` | `a` | ALU `y` operand select: `0` = `A`, `1` = `M` (`inM`); ALU `x` is always `D` |
| `instr[11:6]` | `c1`–`c6` | ALU control bits `{zx, nx, zy, ny, f, no}` |
| `instr[5:3]` | `d1`–`d3` | Destination write enables `{A, D, M}` |
| `instr[2:0]` | `j1`–`j3` | Jump conditions `{< 0 (ng), == 0 (zr), > 0 (~ng & ~zr)}` |

### 15-bit Data Address Space (`addressM[14:0]`)

| Address (Hex / Dec) | Symbol | Access | Description |
| :--- | :--- | :---: | :--- |
| `0x0000`–`0x3FFF` (`0`–`16383`) | — | R/W | 16K × 16-bit data RAM (`hack_ram`) |
| `0x4000` (`16384`) | `LED` | R/W | `bit[2:0]` drives `{PL_LED, PL_LED1, PL_LED0}` (active-high) |
| `0x4001` (`16385`) | `KEY` | R | `bit[1:0]` reads `{PL_KEY1, PL_KEY0}` (synchronized, pressed = `1`) |
| `0x4002` (`16386`) | `UART_STAT` | R | `bit[0]` = `tx_busy` (`1` = transmitting, `0` = ready) |
| `0x4003` (`16387`) | `UART_DATA` | W | Writing `wdata[7:0]` triggers a 1-byte UART transmission |
| `0x4004` (`16388`) | `TIMER_MS` | R | 16-bit free-running millisecond counter (1 kHz) |

---

## Simulation (`iverilog`) & Assembler

Run the unit and system simulations with Icarus Verilog:

```powershell
# 1. ALU testbench
iverilog -o tb_hack_alu.vvp rtl/core/hack_alu.v sim/tb_hack_alu.v
vvp tb_hack_alu.vvp

# 2. CPU + ROM + RAM testbench (computes 1+2+...+10 = 55)
iverilog -o tb_hack_cpu.vvp rtl/core/hack_alu.v rtl/core/hack_rom.v rtl/core/hack_ram.v rtl/core/hack_cpu.v sim/tb_hack_cpu.v
vvp tb_hack_cpu.vvp

# 3. Full SoC testbench (verifies LED = 3'b101 and UART output "Hi")
iverilog -o tb_hack_soc.vvp rtl/core/hack_alu.v rtl/core/hack_rom.v rtl/core/hack_ram.v rtl/core/hack_cpu.v rtl/periph/uart_tx.v rtl/periph/mmio_bridge.v rtl/top/hack_soc.v sim/tb_hack_soc.v
vvp tb_hack_soc.vvp
```

Assemble Hack assembly programs into `.hack` machine code:

```powershell
python sw/tools/hack_asm.py sw/hello_led.asm sw/build/hello_led.hack
```

---

## Running on Hardware (ALIENTEK ZYNQ-7020 / Vivado)

### PL Pinout (`constraints/zynq_pl.xdc`, `LVCMOS33`)

| Signal | Pin | Direction | Notes |
| :--- | :---: | :---: | :--- |
| `sys_clk` | `U18` | Input | 50 MHz PL oscillator (`PL_GCLK`) |
| `pl_rst_n` | `K16` | Input | `PL_RESET` button (active-low) |
| `pl_key_n[0]` / `[1]` | `L14` / `N16` | Input | `PL_KEY0` / `PL_KEY1` (active-low) |
| `pl_led[0]` / `[1]` / `[2]` | `H15` / `L15` / `J16` | Output | `PL_LED0` / `PL_LED1` / core-board `PL_LED` (active-high) |
| `uart3_tx` | `J15` | Output | `UART3_TX` routed through header `P5` |

### Board & Vivado Flow

1. **Board Jumpers**:
   - Move the two jumpers on header **`P5` (`UART1/UART3`)** to **`UART3`** (short pins **3-5** and **4-6**) so the onboard USB-UART (CH340C) connects to the PL pins.
   - Set **`BOOT_CFG`** switches to **JTAG** mode (`ON` / `ON`).
2. **Vivado Project**:
   - Select your ZYNQ-7020 device (e.g., `xc7z020clg400-2` or `-1` matching the chip silkscreen).
   - Add all 8 `.v` files under `rtl/`, `constraints/zynq_pl.xdc`, and `sw/build/hello_led.hack` as Design Sources.
   - In **Source File Properties** for `hello_led.hack`, set **Type** to **`Memory Initialization Files`** (enabled for Synthesis).
   - Set `zynq_pl_top` as the top module, click **Generate Bitstream**, and program the FPGA via **Hardware Manager**.
3. **Verify**:
   - Watch the 3 PL LEDs cycle through `1`–`7`–`0` every 500 ms (hold `PL_KEY0` or `PL_KEY1` to speed up to 100 ms).
   - Open a serial terminal on the CH340 COM port at **`115200 8N1`** to see `Hello Hack! <num>` printed each cycle.
