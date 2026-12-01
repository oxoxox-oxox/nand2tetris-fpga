module hack_cpu (
    input  wire         clk,
    input  wire         rst,
    input  wire [15:0]  instr,     // instruction from hack_rom 
    input  wire [15:0]  inM,       // read 16 bit data from RAM/MMIO
    output wire [14:0]  pc,        // address of the instruction send to the hack_rom
    output wire [14:0]  addressM,  // address of the data send to the RAM/MMIO
    output wire [15:0]  outM,      // data of write send to the RAM/MMIO
    output wire         writeM,    // write enable
    output wire         readM      // read enable
);

    // set basic data

    reg [15:0] reg_a;
    reg [15:0] reg_d;
    reg [14:0] reg_pc;
    reg        state;

    localparam S_FETCH = 1'b0;
    localparam S_EXEC  = 1'b1;

    // get the instruction

    wire is_c_inst = instr[15];
    wire is_a_inst = ~instr[15];
    wire a_bit = instr[12];
    wire dest_a = is_c_inst & instr[5];
    wire dest_d = is_c_inst & instr[4];
    wire dest_m = is_c_inst & instr[3];
    wire j1 = instr[2];
    wire j2 = instr[1];
    wire j3 = instr[0];

    // load alu

    wire [15:0] alu_y = a_bit ? inM : reg_a;
    wire [15:0] alu_out;
    wire        alu_zr, alu_ng;

    hack_alu u_alu (
        .zx  (instr[11]),
        .nx  (instr[10]),
        .zy  (instr[9]),
        .ny  (instr[8]),
        .f   (instr[7]),
        .no  (instr[6]),
        .x   (reg_d),
        .y   (alu_y),
        .out (alu_out),
        .zr  (alu_zr),
        .ng  (alu_ng)
    );


    // judge jump

    wire do_jump = is_c_inst & ((j1 & alu_ng) | (j2 & alu_zr) | (j3 & ~alu_ng & ~alu_zr));

    // link out

    assign pc       =   reg_pc;
    assign addressM =   reg_a[14:0];
    assign outM     =   alu_out;
    assign writeM   =   (state == S_EXEC) & dest_m;
    assign readM    =   (state == S_EXEC) & is_c_inst & a_bit;

    always @(posedge clk) begin
        if (rst) begin
            state  <= S_FETCH;
            reg_a  <= 16'b0;
            reg_d  <= 16'b0;
            reg_pc <= 15'b0;
        end else if (state == S_FETCH) begin
            state  <= S_EXEC;
        end else if (state == S_EXEC) begin
            if (is_a_inst) begin
                reg_a <= instr;
            end else if (dest_a) begin
                reg_a <= alu_out;
            end
            if (dest_d) begin
                reg_d <= alu_out;
            end
            reg_pc <= do_jump ? reg_a[14:0] : (reg_pc + 15'b1);
            state  <= S_FETCH;
        end
    end

endmodule