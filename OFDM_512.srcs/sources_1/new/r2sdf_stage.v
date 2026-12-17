module r2sdf_stage #(
    parameter WIDTH  = 16,
    parameter STAGE  = 0,  // 0 to 8 for 512-point
    parameter N_LOG2 = 9   // log2(512) = 9
)(
    input  wire                    clk,
    input  wire                    rst,
    input  wire                    inverse,   // 1 = IFFT, 0 = FFT
    input  wire                    valid_in,
    input  wire signed [WIDTH-1:0] in_re,
    input  wire signed [WIDTH-1:0] in_im,
    output wire                    valid_out,
    output wire signed [WIDTH-1:0] out_re,
    output wire signed [WIDTH-1:0] out_im
);

    localparam L     = 1 << (N_LOG2 - 1 - STAGE); // Delay length: 256, 128, ..., 1
    localparam CNT_W = N_LOG2 - STAGE;            // Counter width: 9, 8, ..., 1

    // Control counter & valid delay line (tracks L cycles to flush the last block)
    reg [CNT_W-1:0] cnt;
    reg [L-1:0]     valid_sr;

    wire valid_dly = valid_sr[L-1];
    wire active    = valid_in | valid_dly;
    wire bf_en     = cnt[CNT_W-1]; // 0: load/flush delay line, 1: compute butterfly

    always @(posedge clk) begin
        if (rst) begin
            cnt      <= 0;
            valid_sr <= 0;
        end else begin
            if (L == 1)
                valid_sr <= valid_in;
            else
                valid_sr <= {valid_sr[L-2:0], valid_in};

            if (active)
                cnt <= cnt + 1'b1;
            else
                cnt <= 0;
        end
    end

    // Circular Delay Buffer of depth L (Vivado infers SRL/BRAM automatically)
    reg signed [WIDTH-1:0] mem_re [0:L-1];
    reg signed [WIDTH-1:0] mem_im [0:L-1];

    wire [CNT_W-1:0] ptr = (L == 1) ? 0 : cnt[CNT_W-2:0];
    wire signed [WIDTH-1:0] d_re = mem_re[ptr];
    wire signed [WIDTH-1:0] d_im = mem_im[ptr];

    // Radix-2 DIF Butterfly with 1-bit right-shift scaling (prevents 9-bit overflow)
    wire signed [WIDTH:0] sum_re_ext  = d_re + in_re;
    wire signed [WIDTH:0] sum_im_ext  = d_im + in_im;
    wire signed [WIDTH:0] diff_re_ext = d_re - in_re;
    wire signed [WIDTH:0] diff_im_ext = d_im - in_im;

    wire signed [WIDTH-1:0] sum_re  = sum_re_ext[WIDTH:1];
    wire signed [WIDTH-1:0] sum_im  = sum_im_ext[WIDTH:1];
    wire signed [WIDTH-1:0] diff_re = diff_re_ext[WIDTH:1];
    wire signed [WIDTH-1:0] diff_im = diff_im_ext[WIDTH:1];

    // Write incoming sample (bf_en=0) or butterfly difference (bf_en=1) into delay buffer
    always @(posedge clk) begin
        if (active) begin
            mem_re[ptr] <= bf_en ? diff_re : in_re;
            mem_im[ptr] <= bf_en ? diff_im : in_im;
        end
    end

    // Butterfly output mux: sum (when bf_en=1) or delayed diff (when bf_en=0)
    wire signed [WIDTH-1:0] bf_out_re = bf_en ? sum_re : d_re;
    wire signed [WIDTH-1:0] bf_out_im = bf_en ? sum_im : d_im;

    // Stage 8 (L=1) has twiddle = 1 (angle = 0), so no CORDIC rotator is needed
    generate
        if (STAGE == N_LOG2 - 1) begin : gen_last_stage
            reg                    v_reg;
            reg signed [WIDTH-1:0] r_reg, i_reg;
            always @(posedge clk) begin
                if (rst) begin
                    v_reg <= 1'b0;
                    r_reg <= 0;
                    i_reg <= 0;
                end else begin
                    v_reg <= valid_dly;
                    r_reg <= bf_out_re;
                    i_reg <= bf_out_im;
                end
            end
            assign valid_out = v_reg;
            assign out_re    = r_reg;
            assign out_im    = i_reg;
        end else begin : gen_cordic_stage
            // ROM-less Twiddle Angle: mag = k * 2^(STAGE + 7)
            wire [15:0] angle_mag = {{(16-(CNT_W-1)){1'b0}}, cnt[CNT_W-2:0]} << (STAGE + 7);
            wire signed [15:0] tw_angle = bf_en   ? 16'sd0 :
                                          inverse ? $signed(angle_mag) : -$signed(angle_mag);

            // Match 12-cycle latency of cordic_rotator (1 pre + 10 stages + 1 scale)
            reg [11:0] v_pipe;
            always @(posedge clk) begin
                if (rst) v_pipe <= 12'd0;
                else     v_pipe <= {v_pipe[10:0], valid_dly};
            end
            assign valid_out = v_pipe[11];

            cordic_rotator #(
                .WIDTH (WIDTH),
                .STAGES(10)
            ) u_cordic (
                .clk      (clk),
                .rst      (rst),
                .x_in     (bf_out_re),
                .y_in     (bf_out_im),
                .angle_in (tw_angle),
                .x_out    (out_re),
                .y_out    (out_im)
            );
        end
    endgenerate

endmodule