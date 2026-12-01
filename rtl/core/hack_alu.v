module hack_alu(
    input wire zx,
    input wire nx,
    input wire zy,
    input wire ny,
    input wire f,
    input wire no,
    input wire [15:0] x,
    input wire [15:0] y,
    output wire [15:0] out,
    output wire zr,
    output wire ng
);

    wire [15:0] calc_xz;
    wire [15:0] calc_xn;
    wire [15:0] calc_yz;
    wire [15:0] calc_yn;
    wire [15:0] calc_out;

    assign calc_xz = zx ? 16'b0 : x;
    assign calc_xn = nx ? ~calc_xz : calc_xz;
    assign calc_yz = zy ? 16'b0 : y;
    assign calc_yn = ny ? ~calc_yz : calc_yz;

    assign calc_out = f ? calc_xn + calc_yn : calc_xn & calc_yn;
    assign out = no ? ~calc_out : calc_out;

    assign zr = (out == 16'd0);
    assign ng = out[15];

endmodule