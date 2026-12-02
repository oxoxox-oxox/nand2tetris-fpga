`timescale 1ns/1ps

module tb_hack_cpu;

    reg clk = 0;
    always #5 clk = ~clk;

    reg         rst;
    wire [15:0] instr, inM, outM;
    wire [14:0] pc, addressM;
    wire        writeM, readM;

    hack_rom #(
        .DEPTH(256),
        .INIT_FILE("sw/build/sum10.hack")
    ) u_rom(
        .clk    (clk),
        .addr   (pc),
        .rdata  (instr)
    );

    hack_ram #(
        .DEPTH(256)
    ) u_ram(
        .clk    (clk),
        .we     (writeM),
        .wdata  (outM),
        .addr   (addressM[13:0]),
        .rdata  (inM)
    );

    hack_cpu u_cpu (
        .clk      (clk),
        .rst      (rst),
        .instr    (instr),
        .inM      (inM),
        .pc       (pc),
        .addressM (addressM),
        .outM     (outM),
        .writeM   (writeM),
        .readM    (readM)
    );

    initial begin

    $dumpfile("tb_hack_cpu.vcd");
    $dumpvars(0, tb_hack_cpu);

    rst = 1'b1;
    repeat (3) @(posedge clk);

    rst = 1'b0;

    repeat (300) @(posedge clk);

    // check reslt here

    if (pc === 15'd16 && u_ram.mem[0] === 16'd0 && u_ram.mem[1] === 16'd55) begin
    $display("[PASS] PC=%0d, RAM[0]=%0d, RAM[1]=%0d (1+2+...+10 = 55!)",
             pc, u_ram.mem[0], u_ram.mem[1]);
    end else begin
        $display("[FAIL] PC=%0d, RAM[0]=%0d, RAM[1]=%0d (exp PC=16, RAM[0]=0, RAM[1]=55)",
                pc, u_ram.mem[0], u_ram.mem[1]);
    end

    $finish;
    end

endmodule