module hack_video_ctrl (
    input  wire        clk,        // 25 MHz pixel clock
    input  wire        rst,
    // Port B interface to hack_screen_ram (1-cycle synchronous read latency)
    output wire [12:0] vram_addr,
    input  wire [15:0] vram_rdata,
    // 24-bit RGB + VGA/DVI timing outputs
    output wire [7:0]  rgb_r,
    output wire [7:0]  rgb_g,
    output wire [7:0]  rgb_b,
    output wire        de,
    output wire        hsync,
    output wire        vsync
);

    // 640x480 @ 60Hz timing (25.175 MHz nominal, 25.000 MHz MMCM)
    localparam [9:0] H_ACTIVE = 10'd640;
    localparam [9:0] H_FP     = 10'd16;
    localparam [9:0] H_SYNC   = 10'd96;
    localparam [9:0] H_TOTAL  = 10'd800;

    localparam [9:0] V_ACTIVE = 10'd480;
    localparam [9:0] V_FP     = 10'd10;
    localparam [9:0] V_SYNC   = 10'd2;
    localparam [9:0] V_TOTAL  = 10'd525;

    // Centered 512x256 Hack viewport
    localparam [9:0] HACK_X0  = 10'd64;
    localparam [9:0] HACK_X1  = 10'd576;
    localparam [9:0] HACK_Y0  = 10'd112;
    localparam [9:0] HACK_Y1  = 10'd368;

    reg [9:0] h_cnt;
    reg [9:0] v_cnt;

    always @(posedge clk) begin
        if (rst) begin
            h_cnt <= 10'd0;
            v_cnt <= 10'd0;
        end else if (h_cnt == H_TOTAL - 10'd1) begin
            h_cnt <= 10'd0;
            if (v_cnt == V_TOTAL - 10'd1) begin
                v_cnt <= 10'd0;
            end else begin
                v_cnt <= v_cnt + 10'd1;
            end
        end else begin
            h_cnt <= h_cnt + 10'd1;
        end
    end

    wire       in_hack_now  = (h_cnt >= HACK_X0) && (h_cnt < HACK_X1) &&
                              (v_cnt >= HACK_Y0) && (v_cnt < HACK_Y1);
    wire       in_frame_now = !in_hack_now &&
                              (h_cnt >= (HACK_X0 - 10'd2)) && (h_cnt < (HACK_X1 + 10'd2)) &&
                              (v_cnt >= (HACK_Y0 - 10'd2)) && (v_cnt < (HACK_Y1 + 10'd2));
    wire [9:0] hack_x       = h_cnt - HACK_X0;
    wire [9:0] hack_y       = v_cnt - HACK_Y0;

    // Issue VRAM word address on cycle T; BRAM returns vram_rdata on cycle T+1
    assign vram_addr = {hack_y[7:0], hack_x[8:4]};

    // Align timing and pixel-bit select with 1-cycle BRAM read latency
    reg       de_d1;
    reg       hsync_d1;
    reg       vsync_d1;
    reg       in_hack_d1;
    reg       in_frame_d1;
    reg [3:0] bit_sel_d1;

    always @(posedge clk) begin
        if (rst) begin
            de_d1       <= 1'b0;
            hsync_d1    <= 1'b1;
            vsync_d1    <= 1'b1;
            in_hack_d1  <= 1'b0;
            in_frame_d1 <= 1'b0;
            bit_sel_d1  <= 4'd0;
        end else begin
            de_d1       <= (h_cnt < H_ACTIVE) && (v_cnt < V_ACTIVE);
            hsync_d1    <= ~((h_cnt >= H_ACTIVE + H_FP) && (h_cnt < H_ACTIVE + H_FP + H_SYNC));
            vsync_d1    <= ~((v_cnt >= V_ACTIVE + V_FP) && (v_cnt < V_ACTIVE + V_FP + V_SYNC));
            in_hack_d1  <= in_hack_now;
            in_frame_d1 <= in_frame_now;
            bit_sel_d1  <= hack_x[3:0];
        end
    end

    wire pixel_on = vram_rdata[bit_sel_d1];

    // Dark ink (#0F172A) on bright paper (#F8FAFC), slate frame (#94A3B8), dark border (#1E293B)
    wire [23:0] active_rgb = in_hack_d1  ? (pixel_on ? 24'h0F172A : 24'hF8FAFC) :
                             in_frame_d1 ? 24'h94A3B8 :
                                           24'h1E293B;

    wire [23:0] out_rgb = de_d1 ? active_rgb : 24'h000000;

    assign rgb_r = out_rgb[23:16];
    assign rgb_g = out_rgb[15:8];
    assign rgb_b = out_rgb[7:0];
    assign de    = de_d1;
    assign hsync = hsync_d1;
    assign vsync = vsync_d1;

endmodule
