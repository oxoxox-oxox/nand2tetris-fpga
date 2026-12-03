# nand2tetris-fpga

[English](README.md) | **简体中文**

基于 Verilog 实现的 **Nand2Tetris Hack 计算机**，运行于**正点原子（ALIENTEK）ZYNQ-7020** 开发板的 PL（可编程逻辑）端，已完整扩展 **HDMI 640×480@60Hz 视频输出**（`512×256` Hack 显存）与 **PC 串口键盘输入**，可在真实 FPGA 硬件上直接流畅游玩**俄罗斯方块（Tetris）**。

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
│   │   ├── uart_rx.v           # 参数化 UART 接收模块（两级同步，115200 8N1）
│   │   ├── hack_screen_ram.v   # 8K x 16-bit 双口 BRAM（512x256 单色显存）
│   │   └── mmio_bridge.v       # 地址译码（RAM / Screen / KBD / 外设寄存器）
│   ├── video/
│   │   ├── hack_video_ctrl.v   # 640x480@60Hz 时序与居中 512x256 显存扫描
│   │   ├── tmds_encoder.v      # DVI 1.0 8b/10b TMDS 编码器
│   │   └── hdmi_phy_7series.v  # 7 系列 MMCM (25MHz/125MHz) + OSERDESE2 + OBUFDS
│   └── top/
│       ├── hack_soc.v          # 板级无关的 SoC 顶层（ROM + CPU + MMIO + Video）
│       └── zynq_pl_top.v       # ZYNQ-7020 PL 顶层（MMCM、POR、输入两级同步）
├── sim/
│   ├── tb_hack_alu.v           # ALU 单元测试（18 种标准运算 + 边界用例）
│   ├── tb_hack_cpu.v           # CPU + ROM + RAM 联合仿真（计算 1+2+...+10 = 55）
│   ├── tb_uart.v               # UART TX -> RX 自环测试
│   ├── tb_hdmi.v               # 640x480 时序、VRAM 对齐与 TMDS 编码测试
│   ├── tb_hack_soc.v           # 整机 SoC 联调测试（LED + 显存 + 串口收发 + KBD）
│   └── tb_tetris.v             # 俄罗斯方块端到端启动、显存渲染与键盘移动测试
├── sw/
│   ├── tools/
│   │   ├── hack_asm.py         # 支持项目 MMIO 符号的两遍扫描 Hack 汇编器
│   │   ├── gen_tetris.py       # 俄罗斯方块汇编生成器（生成 sw/tetris.asm）
│   │   └── kbd_bridge.ps1      # Windows 电脑键盘 -> UART3 转发脚本
│   ├── hello_led.asm           # LED 二进制流水与串口打印演示程序
│   ├── soc_test.asm            # SoC 集成测试汇编源码
│   ├── tetris.asm              # 生成的俄罗斯方块 Hack 汇编源码
│   └── build/
│       ├── hello_led.hack
│       ├── soc_test.hack
│       ├── sum10.hack
│       └── tetris.hack
└── constraints/
    └── zynq_pl.xdc             # ZYNQ-7020 PL 引脚约束（时钟、串口、LED、按键、HDMI）
```

---

## 架构与地址映射

- **单时钟域 25 MHz 系统 + 视频设计**：片上 `MMCME2_BASE` 将 50 MHz PL 晶振（`U18`）转换为同步的 **25 MHz** 像素/CPU 主时钟（每条指令 2 拍，12.5 MIPS）和 **125 MHz** 5 倍频 DDR TMDS 串行发送时钟，彻底避免跨时钟域问题。
- **2 拍执行机制（`S_FETCH` / `S_EXEC`）**：完美匹配 Xilinx BRAM（指令 ROM、数据 RAM、双口显存）的 1 周期同步读延迟。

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
| `0x4000`–`0x5FFF`（`16384`–`24575`） | `SCREEN` | R/W | 8K × 16-bit 双口显存（`512×256` 单色屏幕） |
| `0x6000`（`24576`） | `KBD` | R | 标准 Hack 键盘寄存器 `{8'd0, kbd_code}`，由 `UART3_RX` 更新（无松键字节时 150 ms 自动清零） |
| `0x7000`（`28672`） | `LED` | R/W | `bit[2:0]` 控制 `{PL_LED, PL_LED1, PL_LED0}`（高电平点亮） |
| `0x7001`（`28673`） | `KEY` | R | `bit[1:0]` 读取 `{PL_KEY1, PL_KEY0}`（按下 = `1`） |
| `0x7002`（`28674`） | `UART_STAT` | R | `bit[0]` = `tx_busy`（`1` = 发送中，`0` = 空闲） |
| `0x7003`（`28675`） | `UART_DATA` | W | 写入 `wdata[7:0]` 触发发送 1 个 UART 字节 |
| `0x7004`（`28676`） | `TIMER_MS` | R | 16 位自由递增毫秒计数器（1 kHz） |

---

## 仿真（`iverilog`）与软件工具

使用 Icarus Verilog 运行全部 6 项单元测试与系统仿真：

```powershell
# 1. ALU 单元测试
iverilog -o tb_hack_alu.vvp rtl/core/hack_alu.v sim/tb_hack_alu.v
vvp tb_hack_alu.vvp

# 2. CPU + ROM + RAM 联合仿真（计算 1+2+...+10 = 55）
iverilog -o tb_hack_cpu.vvp rtl/core/hack_alu.v rtl/core/hack_rom.v rtl/core/hack_ram.v rtl/core/hack_cpu.v sim/tb_hack_cpu.v
vvp tb_hack_cpu.vvp

# 3. UART TX/RX 自环测试
iverilog -o tb_uart.vvp rtl/periph/uart_tx.v rtl/periph/uart_rx.v sim/tb_uart.v
vvp tb_uart.vvp

# 4. HDMI 640x480 时序、VRAM 对齐与 TMDS 编码测试
iverilog -o tb_hdmi.vvp rtl/periph/hack_screen_ram.v rtl/video/hack_video_ctrl.v rtl/video/tmds_encoder.v sim/tb_hdmi.v
vvp tb_hdmi.vvp

# 5. 整机 SoC 联调测试
iverilog -o tb_hack_soc.vvp rtl/core/hack_alu.v rtl/core/hack_rom.v rtl/core/hack_ram.v rtl/core/hack_cpu.v rtl/periph/uart_tx.v rtl/periph/uart_rx.v rtl/periph/hack_screen_ram.v rtl/video/hack_video_ctrl.v rtl/periph/mmio_bridge.v rtl/top/hack_soc.v sim/tb_hack_soc.v
vvp tb_hack_soc.vvp

# 6. 俄罗斯方块端到端仿真
iverilog -o tb_tetris.vvp rtl/core/hack_alu.v rtl/core/hack_rom.v rtl/core/hack_ram.v rtl/core/hack_cpu.v rtl/periph/uart_tx.v rtl/periph/uart_rx.v rtl/periph/hack_screen_ram.v rtl/video/hack_video_ctrl.v rtl/periph/mmio_bridge.v rtl/top/hack_soc.v sim/tb_tetris.v
vvp tb_tetris.vvp
```

重新生成并汇编俄罗斯方块 ROM：

```powershell
python sw/tools/gen_tetris.py
python sw/tools/hack_asm.py sw/tetris.asm sw/build/tetris.hack
```

---

## 硬件上板与游玩俄罗斯方块（正点原子 ZYNQ-7020 / Vivado）

### PL 引脚分配（`constraints/zynq_pl.xdc`）

| 信号名 | 引脚 | 电平标准 | 说明 |
| :--- | :---: | :---: | :--- |
| `sys_clk` | `U18` | `LVCMOS33` | 50 MHz PL 有源晶振（`PL_GCLK`） |
| `pl_rst_n` | `K16` | `LVCMOS33` | `PL_RESET` 复位按键（低电平有效） |
| `pl_key_n[0]` / `[1]` | `L14` / `N16` | `LVCMOS33` | `PL_KEY0` / `PL_KEY1` 用户按键（低电平有效） |
| `pl_led[0]` / `[1]` / `[2]` | `H15` / `L15` / `J16` | `LVCMOS33` | `PL_LED0` / `PL_LED1` / `PL_LED`（显示 `score[2:0]`） |
| `uart3_tx` / `uart3_rx` | `J15` / `T19` | `LVCMOS33` | `UART3` 收发引脚，经底板 `P5` 排针连至板载串口 |
| `hdmi_clk_p` / `_n` | `J18` / `H18` | `TMDS_33` | HDMI TMDS 差分时钟 |
| `hdmi_d_p[2:0]` / `_n[2:0]` | `J20/H20`, `K19/J19`, `G19/G20` | `TMDS_33` | HDMI TMDS 差分数据（R、G、B） |

### 接线、Vivado 烧录与键盘游玩步骤

1. **开发板准备**：
   - 将底板 **`P5`（`UART1/UART3`）** 排针上的两颗跳线帽拨到 **`UART3`** 侧（短接 **3-5** 与 **4-6**）。
   - 将 **`BOOT_CFG`** 拨码开关设为 **JTAG** 模式（`ON` / `ON`）。
   - 用 **HDMI 线**连接底板 HDMI 口与显示器，再连接 **`USB_UART`**（Type-C）和 JTAG 下载器到电脑。
2. **Vivado 工程配置**：
   - 将 `rtl/` 下（`core/`、`periph/`、`video/`、`top/`）的全部 **13 个 `.v` 文件**、`constraints/zynq_pl.xdc` 以及 `sw/build/tetris.hack` 加入 Design Sources。
   - 在 `tetris.hack` 的 **Source File Properties** 中将 **Type** 改为 **`Memory Initialization Files`**（并勾选用于 Synthesis）。
   - 将 `zynq_pl_top` 设为 Top，点击 **Generate Bitstream** 生成比特流并在 **Hardware Manager** 中烧录。
3. **开始游玩**：
   - 在电脑 PowerShell 中启动键盘转发脚本（将 `COM3` 替换为你的 CH340 端口号）：
     ```powershell
     .\sw\tools\kbd_bridge.ps1 -Port COM3
     ```
   - 保持 PowerShell 窗口处于焦点状态，直接用电脑键盘操作：
     - **左右移动**：`←` / `→` 或 `A` / `D`
     - **旋转**：`↑`、`W` 或 `空格`
     - **加速下落**：`↓` 或 `S`
     - **重新开始**：`R` 或 `回车`
   - 显示器上会实时显示游戏区域、下一个方块预览与 7 段数码管分数；PowerShell 终端同时打印 `TETRIS START`、`LINE! Score: X` 与 `GAME OVER` 日志。
