# nand2tetris-fpga

[English](README.md) | **简体中文**

基于 Verilog 实现的 **Nand2Tetris Hack 计算机**，运行于**正点原子（ALIENTEK）ZYNQ-7020** 开发板的 PL（可编程逻辑）端（50 MHz 系统时钟）。

本仓库实现了 Hack CPU、基于同步 BRAM 的指令 ROM 与数据 RAM、内存映射外设（PL LED、按键输入、毫秒定时器与 UART 串口发送），以及一个两遍扫描的 Python Hack 汇编器。内置的演示程序（`sw/hello_led.asm`）可使板载 3 颗 PL LED 每隔 500 ms 按 3 位二进制递增循环闪烁（按住 `PL_KEY0` 或 `PL_KEY1` 可加速至 100 ms），同时通过 UART 串口（`115200 8N1`）持续打印 `Hello Hack! <num>`。

---

## 仓库结构

```text
nand2tetris-fpga/
├── rtl/
│   ├── core/
│   │   ├── hack_alu.v          # 16 位 Hack ALU（纯组合逻辑）
│   │   ├── hack_cpu.v          # 2 拍状态机（S_FETCH / S_EXEC）Hack CPU 核心
│   │   ├── hack_rom.v          # 同步读指令 ROM（$readmemb 初始化）
│   │   └── hack_ram.v          # 同步读写 16K x 16-bit 数据 RAM
│   ├── periph/
│   │   ├── uart_tx.v           # 参数化 UART 发送模块（115200 8N1）
│   │   └── mmio_bridge.v       # 地址译码与 LED/KEY/UART/Timer 内存映射外设桥
│   └── top/
│       ├── hack_soc.v          # 板级无关的 SoC 顶层（ROM + CPU + MMIO）
│       └── zynq_pl_top.v       # ZYNQ-7020 PL 顶层（上电复位 POR、外部输入两级同步）
├── sim/
│   ├── tb_hack_alu.v           # ALU 单元测试（18 种标准运算 + 边界用例）
│   ├── tb_hack_cpu.v           # CPU + ROM + RAM 联合仿真（计算 1+2+...+10 = 55）
│   └── tb_hack_soc.v           # 整机 SoC 仿真（验证 LED 与 UART 字符解码）
├── sw/
│   ├── tools/
│   │   └── hack_asm.py         # 支持项目 MMIO 符号的两遍扫描 Hack 汇编器
│   ├── hello_led.asm           # 上板演示程序：LED 计数器与串口打印
│   └── build/
│       ├── hello_led.hack
│       ├── soc_test.hack
│       └── sum10.hack
└── constraints/
    └── zynq_pl.xdc             # ZYNQ-7020 PL 引脚约束与 50 MHz 时钟约束
```

---

## 架构与地址映射

- **2 拍执行机制（`S_FETCH` / `S_EXEC`）**：Xilinx 块 RAM（BRAM）具有 1 个时钟周期的同步读延迟。为此，`hack_cpu` 采用 2 拍状态机执行每条 Hack 指令（50 MHz 下为 25 MIPS）：`S_FETCH` 阶段输出 `pc` 和 `addressM` 以锁存 `instr` 与 `inM`；`S_EXEC` 阶段完成 ALU 运算、更新 `A`/`D`/`PC` 寄存器，并产生单周期宽的 `writeM` / `readM` 控制脉冲。

### 指令格式（`instr[15:0]`）

- **A 指令（`instr[15] == 0`）**：`0 vvvvvvvvvvvvvvv` —— 将 15 位无符号常数 `instr[14:0]` 装入 `A` 寄存器（`reg_a <= instr`）。
- **C 指令（`instr[15] == 1`）**：`111 a c1c2c3c4c5c6 d1d2d3 j1j2j3`

| 位段 | 字段 | 说明 |
| :--- | :---: | :--- |
| `instr[15]` | 操作码 | `0` = A 指令，`1` = C 指令 |
| `instr[14:13]` | 保留位 | C 指令固定为 `11`（硬件不使用） |
| `instr[12]` | `a` | ALU `y` 操作数选择：`0` = `A`，`1` = `M`（`inM`）；ALU `x` 固定为 `D` |
| `instr[11:6]` | `c1`–`c6` | ALU 控制位 `{zx, nx, zy, ny, f, no}` |
| `instr[5:3]` | `d1`–`d3` | 目标写使能 `{A, D, M}` |
| `instr[2:0]` | `j1`–`j3` | 跳转条件 `{< 0 (ng), == 0 (zr), > 0 (~ng & ~zr)}` |

### 15 位数据地址空间（`addressM[14:0]`）

| 地址（Hex / Dec） | 符号名 | 读写属性 | 说明 |
| :--- | :--- | :---: | :--- |
| `0x0000`–`0x3FFF`（`0`–`16383`） | — | R/W | 16K × 16-bit 数据 RAM（`hack_ram`） |
| `0x4000`（`16384`） | `LED` | R/W | `bit[2:0]` 控制 `{PL_LED, PL_LED1, PL_LED0}`（高电平点亮） |
| `0x4001`（`16385`） | `KEY` | R | `bit[1:0]` 读取 `{PL_KEY1, PL_KEY0}`（经同步消极性转换，按下 = `1`） |
| `0x4002`（`16386`） | `UART_STAT` | R | `bit[0]` = `tx_busy`（`1` = 发送中，`0` = 空闲可发送） |
| `0x4003`（`16387`） | `UART_DATA` | W | 写入 `wdata[7:0]` 触发发送 1 个 UART 字节 |
| `0x4004`（`16388`） | `TIMER_MS` | R | 16 位自由递增毫秒计数器（1 kHz） |

---

## 仿真（`iverilog`）与汇编器

使用 Icarus Verilog 运行各模块单元测试与整机仿真：

```powershell
# 1. ALU 单元测试
iverilog -o tb_hack_alu.vvp rtl/core/hack_alu.v sim/tb_hack_alu.v
vvp tb_hack_alu.vvp

# 2. CPU + ROM + RAM 联合仿真（计算 1+2+...+10 = 55）
iverilog -o tb_hack_cpu.vvp rtl/core/hack_alu.v rtl/core/hack_rom.v rtl/core/hack_ram.v rtl/core/hack_cpu.v sim/tb_hack_cpu.v
vvp tb_hack_cpu.vvp

# 3. 整机 SoC 仿真（验证 LED = 3'b101 且串口输出 "Hi"）
iverilog -o tb_hack_soc.vvp rtl/core/hack_alu.v rtl/core/hack_rom.v rtl/core/hack_ram.v rtl/core/hack_cpu.v rtl/periph/uart_tx.v rtl/periph/mmio_bridge.v rtl/top/hack_soc.v sim/tb_hack_soc.v
vvp tb_hack_soc.vvp
```

使用 Python 汇编器将 Hack 汇编代码编译为 `.hack` 机器码文件：

```powershell
python sw/tools/hack_asm.py sw/hello_led.asm sw/build/hello_led.hack
```

---

## 硬件上板指南（正点原子 ZYNQ-7020 / Vivado）

### PL 引脚分配（`constraints/zynq_pl.xdc`，`LVCMOS33`）

| 信号名 | 引脚 | 方向 | 说明 |
| :--- | :---: | :---: | :--- |
| `sys_clk` | `U18` | 输入 | 50 MHz PL 有源晶振（`PL_GCLK`） |
| `pl_rst_n` | `K16` | 输入 | `PL_RESET` 复位按键（低电平有效） |
| `pl_key_n[0]` / `[1]` | `L14` / `N16` | 输入 | `PL_KEY0` / `PL_KEY1` 用户按键（低电平有效） |
| `pl_led[0]` / `[1]` / `[2]` | `H15` / `L15` / `J16` | 输出 | `PL_LED0` / `PL_LED1` / 核心板 `PL_LED`（高电平点亮） |
| `uart3_tx` | `J15` | 输出 | `UART3_TX`，经底板 `P5` 排针连至板载串口 |

### 开发板设置与 Vivado 烧录流程

1. **开发板跳线与拨码**：
   - 将底板 **`P5`（`UART1/UART3`）** 排针上的两颗跳线帽拨到 **`UART3`** 侧（短接 **3-5** 与 **4-6**），使板载 USB-UART（CH340C）直连 FPGA PL 引脚。
   - 将 **`BOOT_CFG`** 拨码开关设为 **JTAG** 模式（`ON` / `ON`）。
2. **Vivado 工程配置**：
   - 按核心板芯片丝印选择对应的 ZYNQ-7020 型号（如 `xc7z020clg400-2` 或 `-1`）。
   - 将 `rtl/` 下的全部 8 个 `.v` 文件、`constraints/zynq_pl.xdc` 以及 `sw/build/hello_led.hack` 添加到工程源文件（Design Sources）中。
   - 在 `hello_led.hack` 的 **Source File Properties** 中，将 **Type** 修改为 **`Memory Initialization Files`**（并确认勾选用于 Synthesis）。
   - 将 `zynq_pl_top` 设为顶层模块（Top），点击 **Generate Bitstream** 生成比特流，并在 **Hardware Manager** 中烧录到 FPGA。
3. **上板验证**：
   - 观察板载 3 颗 PL LED 每 500 ms 按 `1`–`7`–`0` 循环闪烁（按住 `PL_KEY0` 或 `PL_KEY1` 可加速至每 100 ms 切换一次）。
   - 打开串口助手连接 CH340 对应的 COM 口，参数设为 **`115200 8N1`**，即可看到每个周期打印一行 `Hello Hack! <num>`。
