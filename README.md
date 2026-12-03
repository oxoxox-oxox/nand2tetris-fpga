# nand2tetris-fpga

**English** | [简体中文](README_zh.md)

A Verilog implementation of the **Nand2Tetris Hack Computer** targeting the programmable logic (PL) side of an **ALIENTEK ZYNQ-7020** development board, upgraded with **HDMI 640×480@60Hz video output** (`512×256` Hack Screen) and **PC UART keyboard input** to run a playable **Tetris** game directly on FPGA hardware.

---

## Repository Structure

```text
nand2tetris-fpga/
├── rtl/
│   ├── core/
│   │   ├── hack_alu.v          # 16-bit Hack ALU (combinational)
│   │   ├── hack_cpu.v          # 2-cycle (S_FETCH / S_EXEC) Hack CPU core
│   │   ├── hack_rom.v          # Synchronous-read instruction ROM ($readmemb)
│   │   └── hack_ram.v          # Synchronous-read/write 16K x 16-bit data RAM
│   ├── periph/
│   │   ├── uart_tx.v           # Parameterized UART transmitter (115200 8N1)
│   │   ├── uart_rx.v           # Parameterized UART receiver (2-FF sync, 115200 8N1)
│   │   ├── hack_screen_ram.v   # 8K x 16-bit Dual-Port BRAM (512x256 monochrome VRAM)
│   │   └── mmio_bridge.v       # Memory map decoder (RAM / Screen / KBD / Periph)
│   ├── video/
│   │   ├── hack_video_ctrl.v   # 640x480@60Hz timing & centered 512x256 scanout
│   │   ├── tmds_encoder.v      # DVI 1.0 8b/10b TMDS encoder
│   │   └── hdmi_phy_7series.v  # 7-series MMCM (25MHz/125MHz) + OSERDESE2 + OBUFDS
│   └── top/
│       ├── hack_soc.v          # Board-agnostic SoC top (ROM + CPU + MMIO + Video)
│       └── zynq_pl_top.v       # ZYNQ-7020 PL top (MMCM, POR, 2-FF input sync)
├── sim/
│   ├── tb_hack_alu.v           # ALU testbench (18 ops + boundary cases)
│   ├── tb_hack_cpu.v           # CPU + ROM + RAM testbench (sum 1..10 = 55)
│   ├── tb_uart.v               # UART TX -> RX loopback testbench
│   ├── tb_hdmi.v               # 640x480 timing, VRAM alignment & TMDS testbench
│   ├── tb_hack_soc.v           # Full SoC testbench (LED + VRAM + UART TX/RX + KBD)
│   └── tb_tetris.v             # End-to-end Tetris boot, VRAM & KBD testbench
├── sw/
│   ├── tools/
│   │   ├── hack_asm.py         # Two-pass Hack assembler with MMIO symbols
│   │   ├── gen_tetris.py       # Generator for playable Tetris (sw/tetris.asm)
│   │   └── kbd_bridge.ps1      # Windows PC keyboard -> UART3 bridge for Tetris
│   ├── hello_led.asm           # LED binary counter & UART print demo
│   ├── soc_test.asm            # SoC integration test source
│   ├── tetris.asm              # Generated Hack assembly source for Tetris
│   └── build/
│       ├── hello_led.hack
│       ├── soc_test.hack
│       ├── sum10.hack
│       └── tetris.hack
└── constraints/
    └── zynq_pl.xdc             # ZYNQ-7020 PL pinout (Clock, UART3, LEDs, Keys, HDMI)
```

---

## Architecture & Memory Map

- **Single-Clock 25 MHz SoC + Video Domain**: An on-chip `MMCME2_BASE` converts the 50 MHz PL oscillator (`U18`) into a synchronized **25 MHz** pixel/CPU clock (12.5 MIPS @ 2 cycles/instruction) and a **125 MHz** 5× DDR TMDS serializer clock.
- **2-Cycle Execution (`S_FETCH` / `S_EXEC`)**: Matches the 1-cycle synchronous read latency of Xilinx BRAMs across instruction ROM, data RAM, and dual-port Screen VRAM.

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
| `0x4000`–`0x5FFF` (`16384`–`24575`) | `SCREEN` | R/W | 8K × 16-bit Dual-Port Screen VRAM (`512×256` monochrome) |
| `0x6000` (`24576`) | `KBD` | R | Hack keyboard register `{8'd0, kbd_code}` fed by `UART3_RX` (auto-clears after 150 ms if no `0x00` release byte arrives) |
| `0x7000` (`28672`) | `LED` | R/W | `bit[2:0]` drives `{PL_LED, PL_LED1, PL_LED0}` (active-high) |
| `0x7001` (`28673`) | `KEY` | R | `bit[1:0]` reads `{PL_KEY1, PL_KEY0}` (synchronized, pressed = `1`) |
| `0x7002` (`28674`) | `UART_STAT` | R | `bit[0]` = `tx_busy` (`1` = transmitting, `0` = ready) |
| `0x7003` (`28675`) | `UART_DATA` | W | Writing `wdata[7:0]` triggers a 1-byte UART transmission |
| `0x7004` (`28676`) | `TIMER_MS` | R | 16-bit free-running millisecond counter (1 kHz) |

---

## Simulation (`iverilog`) & Software Tools

Run all 6 unit and system testbenches with Icarus Verilog:

```powershell
# 1. ALU testbench
iverilog -o tb_hack_alu.vvp rtl/core/hack_alu.v sim/tb_hack_alu.v
vvp tb_hack_alu.vvp

# 2. CPU + ROM + RAM testbench (computes 1+2+...+10 = 55)
iverilog -o tb_hack_cpu.vvp rtl/core/hack_alu.v rtl/core/hack_rom.v rtl/core/hack_ram.v rtl/core/hack_cpu.v sim/tb_hack_cpu.v
vvp tb_hack_cpu.vvp

# 3. UART TX/RX loopback testbench
iverilog -o tb_uart.vvp rtl/periph/uart_tx.v rtl/periph/uart_rx.v sim/tb_uart.v
vvp tb_uart.vvp

# 4. HDMI timing, VRAM scanout alignment & TMDS encoder testbench
iverilog -o tb_hdmi.vvp rtl/periph/hack_screen_ram.v rtl/video/hack_video_ctrl.v rtl/video/tmds_encoder.v sim/tb_hdmi.v
vvp tb_hdmi.vvp

# 5. Full SoC integration testbench
iverilog -o tb_hack_soc.vvp rtl/core/hack_alu.v rtl/core/hack_rom.v rtl/core/hack_ram.v rtl/core/hack_cpu.v rtl/periph/uart_tx.v rtl/periph/uart_rx.v rtl/periph/hack_screen_ram.v rtl/video/hack_video_ctrl.v rtl/periph/mmio_bridge.v rtl/top/hack_soc.v sim/tb_hack_soc.v
vvp tb_hack_soc.vvp

# 6. End-to-end Tetris simulation
iverilog -o tb_tetris.vvp rtl/core/hack_alu.v rtl/core/hack_rom.v rtl/core/hack_ram.v rtl/core/hack_cpu.v rtl/periph/uart_tx.v rtl/periph/uart_rx.v rtl/periph/hack_screen_ram.v rtl/video/hack_video_ctrl.v rtl/periph/mmio_bridge.v rtl/top/hack_soc.v sim/tb_tetris.v
vvp tb_tetris.vvp
```

Regenerate and assemble Tetris ROM:

```powershell
python sw/tools/gen_tetris.py
python sw/tools/hack_asm.py sw/tetris.asm sw/build/tetris.hack
```

---

## Running Tetris on Hardware (ALIENTEK ZYNQ-7020 / Vivado)

### PL Pinout (`constraints/zynq_pl.xdc`)

| Signal | Pin(s) | I/O Standard | Notes |
| :--- | :---: | :---: | :--- |
| `sys_clk` | `U18` | `LVCMOS33` | 50 MHz PL oscillator (`PL_GCLK`) |
| `pl_rst_n` | `K16` | `LVCMOS33` | `PL_RESET` button (active-low) |
| `pl_key_n[0]` / `[1]` | `L14` / `N16` | `LVCMOS33` | `PL_KEY0` / `PL_KEY1` (active-low) |
| `pl_led[0]` / `[1]` / `[2]` | `H15` / `L15` / `J16` | `LVCMOS33` | `PL_LED0` / `PL_LED1` / `PL_LED` (displays `score[2:0]`) |
| `uart3_tx` / `uart3_rx` | `J15` / `T19` | `LVCMOS33` | `UART3` routed through header `P5` |
| `hdmi_clk_p` / `_n` | `J18` / `H18` | `TMDS_33` | HDMI TMDS clock pair |
| `hdmi_d_p[2:0]` / `_n[2:0]` | `J20/H20`, `K19/J19`, `G19/G20` | `TMDS_33` | HDMI TMDS data pairs (R, G, B) |

### Board Setup & Vivado Flow

1. **Board Connections**:
   - Move both jumpers on header **`P5` (`UART1/UART3`)** to **`UART3`** (short **3-5** and **4-6**).
   - Set **`BOOT_CFG`** switches to **JTAG** mode (`ON` / `ON`).
   - Connect an HDMI monitor to the board's **HDMI** port, and connect **`USB_UART`** (Type-C) + JTAG to your PC.
2. **Vivado Project**:
   - Add all **13 `.v` files** under `rtl/` (`core/`, `periph/`, `video/`, `top/`), `constraints/zynq_pl.xdc`, and `sw/build/tetris.hack` as Design Sources.
   - In **Source File Properties** for `tetris.hack`, set **Type** to **`Memory Initialization Files`** (enabled for Synthesis).
   - Set `zynq_pl_top` as Top, run **Generate Bitstream**, and program the FPGA via **Hardware Manager**.
3. **Play Tetris!**:
   - Launch the PowerShell keyboard bridge on your PC (replace `COM3` with your CH340 port):
     ```powershell
     .\sw\tools\kbd_bridge.ps1 -Port COM3
     ```
   - Controls (keep the PowerShell window focused):
     - **Move Left / Right**: `←` / `→` or `A` / `D`
     - **Rotate**: `↑`, `W`, or `Space`
     - **Soft Drop**: `↓` or `S`
     - **Restart**: `R` or `Enter`
   - The 7-segment scoreboard and next-piece preview render live over HDMI, while `TETRIS START`, `LINE! Score: X`, and `GAME OVER` print in the terminal.
