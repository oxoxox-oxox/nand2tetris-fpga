`timescale 1ns/1ps

module tb_hack_alu;

    reg [15:0] x, y;
    reg        zx, nx, zy, ny, f, no;
    wire [15:0] out;
    wire       zr, ng;

    integer err_cnt;

    hack_alu dut (
        .zx(zx), .nx(nx), .zy(zy), .ny(ny), .f(f), .no(no),
        .x(x), .y(y),
        .out(out), .zr(zr), .ng(ng)
    );

        task check_alu(
        input [15:0] in_x,
        input [15:0] in_y,
        input [5:0]  ctrl,      // 把 6 个控制位拼成 6-bit
        input [15:0] exp_out,
        input        exp_zr,
        input        exp_ng
    );
    begin
        x = in_x;
        y = in_y;
        {zx, nx, zy, ny, f, no} = ctrl;

        #10;

        if (out !== exp_out || zr !== exp_zr || ng !== exp_ng) begin
            $display("[FAIL] ctrl=%b x=%h y=%h | got out=%h zr=%b ng=%b | exp out=%h zr=%b ng=%b",
                     ctrl, in_x, in_y, out, zr, ng, exp_out, exp_zr, exp_ng);
            err_cnt = err_cnt + 1;
        end else begin
            $display("[PASS] ctrl=%b x=%h y=%h -> out=%h zr=%b ng=%b",
                     ctrl, in_x, in_y, out, zr, ng);
        end
    end
    endtask

    initial begin
        $dumpfile("tb_hack_alu.vcd");
        $dumpvars(0, tb_hack_alu);

        err_cnt = 0;

        // 18 standard Nand2Tetris Hack ALU operations
        check_alu(16'h1234, 16'h5678, 6'b101010, 16'h0000, 1'b1, 1'b0); // 0
        check_alu(16'h1234, 16'h5678, 6'b111111, 16'h0001, 1'b0, 1'b0); // 1
        check_alu(16'h1234, 16'h5678, 6'b111010, 16'hFFFF, 1'b0, 1'b1); // -1
        check_alu(16'h1234, 16'h5678, 6'b001100, 16'h1234, 1'b0, 1'b0); // x
        check_alu(16'h1234, 16'h5678, 6'b110000, 16'h5678, 1'b0, 1'b0); // y
        check_alu(16'h1234, 16'h5678, 6'b001101, 16'hEDCB, 1'b0, 1'b1); // !x
        check_alu(16'h1234, 16'h5678, 6'b110001, 16'hA987, 1'b0, 1'b1); // !y
        check_alu(16'h0005, 16'h0003, 6'b001111, 16'hFFFB, 1'b0, 1'b1); // -x
        check_alu(16'h0005, 16'h0003, 6'b110011, 16'hFFFD, 1'b0, 1'b1); // -y
        check_alu(16'h0005, 16'h0003, 6'b011111, 16'h0006, 1'b0, 1'b0); // x + 1
        check_alu(16'h0005, 16'h0003, 6'b110111, 16'h0004, 1'b0, 1'b0); // y + 1
        check_alu(16'h0005, 16'h0003, 6'b001110, 16'h0004, 1'b0, 1'b0); // x - 1
        check_alu(16'h0005, 16'h0003, 6'b110010, 16'h0002, 1'b0, 1'b0); // y - 1
        check_alu(16'h0005, 16'h0003, 6'b000010, 16'h0008, 1'b0, 1'b0); // x + y
        check_alu(16'h0003, 16'h0005, 6'b010011, 16'hFFFE, 1'b0, 1'b1); // x - y
        check_alu(16'h0003, 16'h0005, 6'b000111, 16'h0002, 1'b0, 1'b0); // y - x
        check_alu(16'h0F5A, 16'h33CC, 6'b000000, 16'h0348, 1'b0, 1'b0); // x & y
        check_alu(16'h0F5A, 16'h33CC, 6'b010101, 16'h3FDE, 1'b0, 1'b0); // x | y

        // Boundary / edge cases
        check_alu(16'h1234, 16'h1234, 6'b010011, 16'h0000, 1'b1, 1'b0); // x - y == 0
        check_alu(16'h0005, 16'hFFFB, 6'b000010, 16'h0000, 1'b1, 1'b0); // 5 + (-5) == 0
        check_alu(16'h7FFF, 16'h0000, 6'b011111, 16'h8000, 1'b0, 1'b1); // x + 1 overflow (32767 -> -32768)
        check_alu(16'hFFFF, 16'h0000, 6'b011111, 16'h0000, 1'b1, 1'b0); // x + 1 wrap (-1 -> 0)
        check_alu(16'h0000, 16'h0000, 6'b001110, 16'hFFFF, 1'b0, 1'b1); // x - 1 underflow (0 -> -1)
        check_alu(16'h8000, 16'h0000, 6'b001110, 16'h7FFF, 1'b0, 1'b0); // x - 1 underflow (-32768 -> 32767)
        check_alu(16'h0000, 16'h1234, 6'b001111, 16'h0000, 1'b1, 1'b0); // -x when x == 0
        check_alu(16'hAAAA, 16'h5555, 6'b000000, 16'h0000, 1'b1, 1'b0); // x & y == 0
        check_alu(16'hAAAA, 16'h5555, 6'b010101, 16'hFFFF, 1'b0, 1'b1); // x | y == FFFF

        if (err_cnt == 0)
            $display("All test passed");
        else
            $display("%0d test failed", err_cnt);
    
        $finish;
    end
endmodule