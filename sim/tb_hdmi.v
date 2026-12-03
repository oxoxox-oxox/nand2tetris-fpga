`timescale 1ns/1ps

module tb_hdmi;

    reg         clk = 1'b0;
    reg         rst;
    reg         we_a;
    reg  [12:0] addr_a;
    reg  [15:0] wdata_a;
    wire [15:0] rdata_a;

    wire [12:0] vram_addr;
    wire [15:0] vram_rdata;
    wire [7:0]  rgb_r, rgb_g, rgb_b;
    wire        de, hsync, vsync;
    wire [9:0]  tmds_b, tmds_g, tmds_r;

    always #20 clk = ~clk; // 25 MHz pixel clock

    hack_screen_ram u_vram (
        .clk     (clk),
        .we_a    (we_a),
        .addr_a  (addr_a),
        .wdata_a (wdata_a),
        .rdata_a (rdata_a),
        .addr_b  (vram_addr),
        .rdata_b (vram_rdata)
    );

    hack_video_ctrl u_vid (
        .clk        (clk),
        .rst        (rst),
        .vram_addr  (vram_addr),
        .vram_rdata (vram_rdata),
        .rgb_r      (rgb_r),
        .rgb_g      (rgb_g),
        .rgb_b      (rgb_b),
        .de         (de),
        .hsync      (hsync),
        .vsync      (vsync)
    );

    tmds_encoder u_enc_b (.clk(clk), .rst(rst), .din(rgb_b), .c0(hsync), .c1(vsync), .de(de), .q_out(tmds_b));
    tmds_encoder u_enc_g (.clk(clk), .rst(rst), .din(rgb_g), .c0(1'b0),  .c1(1'b0),  .de(de), .q_out(tmds_g));
    tmds_encoder u_enc_r (.clk(clk), .rst(rst), .din(rgb_r), .c0(1'b0),  .c1(1'b0),  .de(de), .q_out(tmds_r));

    integer active_px     = 0;
    integer hsync_low_cnt = 0;
    integer vsync_low_cnt = 0;
    integer err_cnt       = 0;
    integer x_pos         = 0;
    integer y_pos         = 0;
    integer checked_ink   = 0;
    integer checked_paper = 0;
    integer cyc;

    initial begin
        rst     = 1'b1;
        we_a    = 1'b0;
        addr_a  = 13'd0;
        wdata_a = 16'd0;
        repeat (4) @(posedge clk);

        // Write pixel (0,0) = 1 (LSB of word 0) and (1,0) = 0 on negedge to avoid posedge race
        @(negedge clk);
        we_a    = 1'b1;
        addr_a  = 13'd0;
        wdata_a = 16'h0001;
        @(posedge clk);
        @(negedge clk);
        we_a    = 1'b0;
        rst     = 1'b0;

        // Run 1 full 800x525 frame (420,000 clocks)
        for (cyc = 0; cyc < 420000; cyc = cyc + 1) begin
            @(posedge clk);
            #1;
            if (de) begin
                active_px = active_px + 1;
                if (x_pos == 64 && y_pos == 112) begin
                    checked_ink = 1;
                    if ({rgb_r, rgb_g, rgb_b} !== 24'h0F172A) begin
                        $display("[FAIL] Pixel (64,112) expected ink 0F172A, got %06h", {rgb_r, rgb_g, rgb_b});
                        err_cnt = err_cnt + 1;
                    end
                end
                if (x_pos == 65 && y_pos == 112) begin
                    checked_paper = 1;
                    if ({rgb_r, rgb_g, rgb_b} !== 24'hF8FAFC) begin
                        $display("[FAIL] Pixel (65,112) expected paper F8FAFC, got %06h", {rgb_r, rgb_g, rgb_b});
                        err_cnt = err_cnt + 1;
                    end
                end
                if (x_pos == 639) begin
                    x_pos = 0;
                    y_pos = y_pos + 1;
                end else begin
                    x_pos = x_pos + 1;
                end
            end
            if (!hsync) hsync_low_cnt = hsync_low_cnt + 1;
            if (!vsync) vsync_low_cnt = vsync_low_cnt + 1;

            if (u_enc_r.cnt > 5'sd6 || u_enc_r.cnt < -5'sd6) begin
                $display("[FAIL] TMDS disparity out of bounds: %0d", u_enc_r.cnt);
                err_cnt = err_cnt + 1;
            end
        end

        // Expected in 1 frame: active_px = 307200, hsync_low = 96*525 = 50400, vsync_low = 2*800 = 1600
        if (active_px === 307200 && hsync_low_cnt === 50400 && vsync_low_cnt === 1600 &&
            checked_ink === 1 && checked_paper === 1 && err_cnt === 0) begin
            $display("==== [PASS] HDMI 640x480@60Hz timing, VRAM alignment, and TMDS verified! ====");
        end else begin
            $display("==== [FAIL] active=%0d hsync=%0d vsync=%0d ink=%0d paper=%0d err=%0d ====",
                     active_px, hsync_low_cnt, vsync_low_cnt, checked_ink, checked_paper, err_cnt);
            $fatal(1);
        end

        $finish;
    end

endmodule
