`timescale 1ns/1ps

module tb_tetris;

    // Scaled clock (50 kHz -> 50 clocks per ms) for fast simulation of timers & UART
    localparam CLK_FREQ     = 50_000;
    localparam BAUD_RATE    = 5_000;
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD_RATE; // = 10

    reg        clk = 1'b0;
    reg        rst;
    reg  [1:0] keys;
    reg        uart_rx_i;
    wire [2:0] leds;
    wire       uart_tx_o;
    wire [7:0] vid_r, vid_g, vid_b;
    wire       vid_de, vid_hsync, vid_vsync;

    always #10 clk = ~clk;

    hack_soc #(
        .CLK_FREQ       (CLK_FREQ),
        .BAUD_RATE      (BAUD_RATE),
        .ROM_DEPTH      (4096),
        .RAM_DEPTH      (1024),
        .KBD_TIMEOUT_MS (150),
        .ROM_INIT       ("sw/build/tetris.hack")
    ) dut (
        .clk       (clk),
        .rst       (rst),
        .keys      (keys),
        .leds      (leds),
        .uart_tx_o (uart_tx_o),
        .uart_rx_i (uart_rx_i),
        .vid_r     (vid_r),
        .vid_g     (vid_g),
        .vid_b     (vid_b),
        .vid_de    (vid_de),
        .vid_hsync (vid_hsync),
        .vid_vsync (vid_vsync)
    );

    task recv_uart_byte(output [7:0] rx_byte);
        integer b;
    begin
        @(negedge uart_tx_o);
        repeat (CLKS_PER_BIT / 2) @(posedge clk);
        for (b = 0; b < 8; b = b + 1) begin
            repeat (CLKS_PER_BIT) @(posedge clk);
            rx_byte[b] = uart_tx_o;
        end
        repeat (CLKS_PER_BIT) @(posedge clk);
        if (uart_tx_o !== 1'b1) begin
            $display("[FAIL] UART stop bit error!");
            $fatal(1);
        end
    end
    endtask

    task send_uart_byte(input [7:0] tx_byte);
        integer b;
    begin
        uart_rx_i = 1'b0;
        repeat (CLKS_PER_BIT) @(posedge clk);
        for (b = 0; b < 8; b = b + 1) begin
            uart_rx_i = tx_byte[b];
            repeat (CLKS_PER_BIT) @(posedge clk);
        end
        uart_rx_i = 1'b1;
        repeat (CLKS_PER_BIT) @(posedge clk);
    end
    endtask

    // Receive "TETRIS START\r\n" (14 bytes)
    reg [8*14-1:0] banner;
    reg [7:0]      ch;
    integer        i;

    // Inspect Tetris variables in RAM (see order in sw/tetris.asm)
    // cur_piece=RAM[19], cur_rot=RAM[20], cur_r=RAM[21], cur_c=RAM[22]
    // Wait: better to verify by checking VRAM and KBD register + relative changes!
    reg [15:0] vram_wall_l, vram_wall_b;
    reg [15:0] before_vram [0:10*48-1];
    integer    non_zero_vram;
    integer    k, idx_v, vram_diff;

    initial begin
        rst       = 1'b1;
        keys      = 2'b00;
        uart_rx_i = 1'b1;
        repeat (5) @(posedge clk);
        rst = 1'b0;

        for (i = 0; i < 14; i = i + 1) begin
            recv_uart_byte(ch);
            banner = {banner[8*13-1:0], ch};
        end
        $display("[UART] Banner: %s", banner);

        if (banner !== {"TETRIS START", 8'h0d, 8'h0a}) begin
            $display("[FAIL] Unexpected UART startup banner!");
            $fatal(1);
        end

        // Verify playfield left border (y=5, col=10 -> 170) and bottom bar (y=248, col=11 -> 7947)
        vram_wall_l = dut.u_mmio_bridge.u_screen_ram.mem[5 * 32 + 10];
        vram_wall_b = dut.u_mmio_bridge.u_screen_ram.mem[248 * 32 + 11];
        if (vram_wall_l !== 16'hE000 || vram_wall_b !== 16'hFFFF) begin
            $display("[FAIL] Frame border mismatch: left=0x%h bottom=0x%h", vram_wall_l, vram_wall_b);
            $fatal(1);
        end

        // Count active pixels drawn in top 4 rows of playfield (y=9..50, cols 11..20)
        non_zero_vram = 0;
        for (k = 9; k < 56; k = k + 1) begin
            for (i = 11; i <= 20; i = i + 1) begin
                if (dut.u_mmio_bridge.u_screen_ram.mem[k * 32 + i] !== 16'h0000)
                    non_zero_vram = non_zero_vram + 1;
            end
        end
        if (non_zero_vram == 0) begin
            $display("[FAIL] Initial tetromino was not drawn in playfield VRAM!");
            $fatal(1);
        end
        $display("[PASS] Frame borders and initial tetromino drawn (%0d active tile words)", non_zero_vram);

        // Snapshot playfield VRAM before Left key, then send Left (130) and confirm VRAM updates!
        idx_v = 0;
        for (k = 9; k < 56; k = k + 1) begin
            for (i = 11; i <= 20; i = i + 1) begin
                before_vram[idx_v] = dut.u_mmio_bridge.u_screen_ram.mem[k * 32 + i];
                idx_v = idx_v + 1;
            end
        end

        send_uart_byte(8'd130);
        repeat (800) @(posedge clk);
        if (dut.u_mmio_bridge.kbd_reg !== 8'd130) begin
            $display("[FAIL] KBD register did not latch 130, got %0d", dut.u_mmio_bridge.kbd_reg);
            $fatal(1);
        end
        send_uart_byte(8'd0);
        repeat (800) @(posedge clk);

        vram_diff = 0;
        idx_v = 0;
        for (k = 9; k < 56; k = k + 1) begin
            for (i = 11; i <= 20; i = i + 1) begin
                if (dut.u_mmio_bridge.u_screen_ram.mem[k * 32 + i] !== before_vram[idx_v])
                    vram_diff = vram_diff + 1;
                idx_v = idx_v + 1;
            end
        end
        if (vram_diff == 0) begin
            $display("[FAIL] Playfield VRAM did not change after Left Arrow!");
            $fatal(1);
        end
        $display("[PASS] Left Arrow moved active tetromino (%0d VRAM words updated)", vram_diff);

        send_uart_byte(8'd131);
        repeat (800) @(posedge clk);
        send_uart_byte(8'd0);
        repeat (800) @(posedge clk);

        send_uart_byte(8'd133);
        repeat (800) @(posedge clk);
        send_uart_byte(8'd0);
        repeat (800) @(posedge clk);

        $display("==== [PASS] Tetris boot, VRAM rendering, UART banner, and KBD input verified! ====");
        $finish;
    end

    initial begin
        #15000000;
        $display("[FAIL] Tetris simulation TIMEOUT!");
        $fatal(1);
    end

endmodule
