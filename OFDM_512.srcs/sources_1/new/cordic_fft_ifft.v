`timescale 1ns / 1ps

module cordic_fft_ifft8 #(
    parameter W = 16  // 16-bit signed fixed-point
)(
    input  wire                 clk,
    input  wire                 ce,
    input  wire                 rst,
    input  wire                 valid_in,
    input  wire                 mode,       // 0 = FFT, 1 = IFFT (includes 1/8 scaling)

    // 8 Complex Inputs (Real & Imaginary)
    input  wire signed [W-1:0]  in_re0, in_im0,
    input  wire signed [W-1:0]  in_re1, in_im1,
    input  wire signed [W-1:0]  in_re2, in_im2,
    input  wire signed [W-1:0]  in_re3, in_im3,
    input  wire signed [W-1:0]  in_re4, in_im4,
    input  wire signed [W-1:0]  in_re5, in_im5,
    input  wire signed [W-1:0]  in_re6, in_im6,
    input  wire signed [W-1:0]  in_re7, in_im7,

    // 8 Complex Outputs (Real & Imaginary)
    output reg  signed [W-1:0]  out_re0, out_im0,
    output reg  signed [W-1:0]  out_re1, out_im1,
    output reg  signed [W-1:0]  out_re2, out_im2,
    output reg  signed [W-1:0]  out_re3, out_im3,
    output reg  signed [W-1:0]  out_re4, out_im4,
    output reg  signed [W-1:0]  out_re5, out_im5,
    output reg  signed [W-1:0]  out_re6, out_im6,
    output reg  signed [W-1:0]  out_re7, out_im7,

    output reg                  valid_out
);

    localparam CORDIC_LAT = 12; // 1 pre-rot + 10 stages + 1 output scaling

    // Stage 1 Registers (Bit-reversed input butterflies)
    reg signed [W-1:0] s1_re [0:7], s1_im [0:7];
    reg                v1;

    // Stage 2 Registers
    reg signed [W-1:0] s2_re [0:7], s2_im [0:7];
    reg                v2;

    // Delay lines to align non-CORDIC paths with 12-cycle CORDIC latency
    reg signed [W-1:0] d_re0 [0:CORDIC_LAT-1], d_im0 [0:CORDIC_LAT-1];
    reg signed [W-1:0] d_re1 [0:CORDIC_LAT-1], d_im1 [0:CORDIC_LAT-1];
    reg signed [W-1:0] d_re2 [0:CORDIC_LAT-1], d_im2 [0:CORDIC_LAT-1];
    reg signed [W-1:0] d_re3 [0:CORDIC_LAT-1], d_im3 [0:CORDIC_LAT-1];
    reg signed [W-1:0] d_re4 [0:CORDIC_LAT-1], d_im4 [0:CORDIC_LAT-1];
    reg signed [W-1:0] d_re6 [0:CORDIC_LAT-1], d_im6 [0:CORDIC_LAT-1];
    reg [CORDIC_LAT-1:0] v_pipe;

    // CORDIC Outputs for s2[5] (45 deg) and s2[7] (135 deg)
    wire signed [W-1:0] c5_re, c5_im;
    wire signed [W-1:0] c7_re, c7_im;

    // Angles: FFT uses negative angles (-45, -135), IFFT uses positive (+45, +135)
    wire signed [15:0] ang_45  = mode ?  16'sd8192  : -16'sd8192;
    wire signed [15:0] ang_135 = mode ?  16'sd24576 : -16'sd24576;

    // Instantiate 2 CORDIC Rotators (Zero DSP48 multipliers)
    cordic_rotator #(.WIDTH(W), .STAGES(10)) u_cordic_45 (
        .clk(clk), .rst(rst),
        .x_in(s2_re[5]), .y_in(s2_im[5]), .angle_in(ang_45),
        .x_out(c5_re),   .y_out(c5_im)
    );

    cordic_rotator #(.WIDTH(W), .STAGES(10)) u_cordic_135 (
        .clk(clk), .rst(rst),
        .x_in(s2_re[7]), .y_in(s2_im[7]), .angle_in(ang_135),
        .x_out(c7_re),   .y_out(c7_im)
    );

    // Helper wires for trivial +/- j multiplication in Stage 2
    // FFT (-j): (a + jb)*(-j) = (b - ja) | IFFT (+j): (a + jb)*(+j) = (-b + ja)
    wire signed [W-1:0] j_s1_3_re = mode ? -s1_im[3] :  s1_im[3];
    wire signed [W-1:0] j_s1_3_im = mode ?  s1_re[3] : -s1_re[3];
    wire signed [W-1:0] j_s1_7_re = mode ? -s1_im[7] :  s1_im[7];
    wire signed [W-1:0] j_s1_7_im = mode ?  s1_re[7] : -s1_re[7];

    // Trivial +/- j multiplication for s2[6] before delay line
    wire signed [W-1:0] j_s2_6_re = mode ? -s2_im[6] :  s2_im[6];
    wire signed [W-1:0] j_s2_6_im = mode ?  s2_re[6] : -s2_re[6];

    integer k;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            v1 <= 0; v2 <= 0; v_pipe <= 0; valid_out <= 0;
            out_re0 <= 0; out_im0 <= 0; out_re1 <= 0; out_im1 <= 0;
            out_re2 <= 0; out_im2 <= 0; out_re3 <= 0; out_im3 <= 0;
            out_re4 <= 0; out_im4 <= 0; out_re5 <= 0; out_im5 <= 0;
            out_re6 <= 0; out_im6 <= 0; out_re7 <= 0; out_im7 <= 0;
        end else if (ce) begin
            // ---------------- STAGE 1 (Bit-reversed pairs) ----------------
            v1 <= valid_in;
            s1_re[0] <= in_re0 + in_re4;  s1_im[0] <= in_im0 + in_im4;
            s1_re[1] <= in_re0 - in_re4;  s1_im[1] <= in_im0 - in_im4;
            s1_re[2] <= in_re2 + in_re6;  s1_im[2] <= in_im2 + in_im6;
            s1_re[3] <= in_re2 - in_re6;  s1_im[3] <= in_im2 - in_im6;
            s1_re[4] <= in_re1 + in_re5;  s1_im[4] <= in_im1 + in_im5;
            s1_re[5] <= in_re1 - in_re5;  s1_im[5] <= in_im1 - in_im5;
            s1_re[6] <= in_re3 + in_re7;  s1_im[6] <= in_im3 + in_im7;
            s1_re[7] <= in_re3 - in_re7;  s1_im[7] <= in_im3 - in_im7;

            // ---------------- STAGE 2 ----------------
            v2 <= v1;
            s2_re[0] <= s1_re[0] + s1_re[2];  s2_im[0] <= s1_im[0] + s1_im[2];
            s2_re[2] <= s1_re[0] - s1_re[2];  s2_im[2] <= s1_im[0] - s1_im[2];
            s2_re[1] <= s1_re[1] + j_s1_3_re; s2_im[1] <= s1_im[1] + j_s1_3_im;
            s2_re[3] <= s1_re[1] - j_s1_3_re; s2_im[3] <= s1_im[1] - j_s1_3_im;

            s2_re[4] <= s1_re[4] + s1_re[6];  s2_im[4] <= s1_im[4] + s1_im[6];
            s2_re[6] <= s1_re[4] - s1_re[6];  s2_im[6] <= s1_im[4] - s1_im[6];
            s2_re[5] <= s1_re[5] + j_s1_7_re; s2_im[5] <= s1_im[5] + j_s1_7_im;
            s2_re[7] <= s1_re[5] - j_s1_7_re; s2_im[7] <= s1_im[5] - j_s1_7_im;

            // ---------------- DELAY ALIGNMENT FOR CORDIC ----------------
            v_pipe <= {v_pipe[CORDIC_LAT-2:0], v2};
            d_re0[0] <= s2_re[0]; d_im0[0] <= s2_im[0];
            d_re1[0] <= s2_re[1]; d_im1[0] <= s2_im[1];
            d_re2[0] <= s2_re[2]; d_im2[0] <= s2_im[2];
            d_re3[0] <= s2_re[3]; d_im3[0] <= s2_im[3];
            d_re4[0] <= s2_re[4]; d_im4[0] <= s2_im[4];
            d_re6[0] <= j_s2_6_re; d_im6[0] <= j_s2_6_im;

            for (k = 1; k < CORDIC_LAT; k = k + 1) begin
                d_re0[k] <= d_re0[k-1]; d_im0[k] <= d_im0[k-1];
                d_re1[k] <= d_re1[k-1]; d_im1[k] <= d_im1[k-1];
                d_re2[k] <= d_re2[k-1]; d_im2[k] <= d_im2[k-1];
                d_re3[k] <= d_re3[k-1]; d_im3[k] <= d_im3[k-1];
                d_re4[k] <= d_re4[k-1]; d_im4[k] <= d_im4[k-1];
                d_re6[k] <= d_re6[k-1]; d_im6[k] <= d_im6[k-1];
            end

            // ---------------- STAGE 3 (Final Butterflies + IFFT 1/8 Scale) ----------------
            valid_out <= v_pipe[CORDIC_LAT-1];
            if (mode) begin // IFFT: Arithmetic right shift by 3 (divide by 8)
                out_re0 <= (d_re0[CORDIC_LAT-1] + d_re4[CORDIC_LAT-1]) >>> 3;
                out_im0 <= (d_im0[CORDIC_LAT-1] + d_im4[CORDIC_LAT-1]) >>> 3;
                out_re4 <= (d_re0[CORDIC_LAT-1] - d_re4[CORDIC_LAT-1]) >>> 3;
                out_im4 <= (d_im0[CORDIC_LAT-1] - d_im4[CORDIC_LAT-1]) >>> 3;

                out_re1 <= (d_re1[CORDIC_LAT-1] + c5_re) >>> 3;
                out_im1 <= (d_im1[CORDIC_LAT-1] + c5_im) >>> 3;
                out_re5 <= (d_re1[CORDIC_LAT-1] - c5_re) >>> 3;
                out_im5 <= (d_im1[CORDIC_LAT-1] - c5_im) >>> 3;

                out_re2 <= (d_re2[CORDIC_LAT-1] + d_re6[CORDIC_LAT-1]) >>> 3;
                out_im2 <= (d_im2[CORDIC_LAT-1] + d_im6[CORDIC_LAT-1]) >>> 3;
                out_re6 <= (d_re2[CORDIC_LAT-1] - d_re6[CORDIC_LAT-1]) >>> 3;
                out_im6 <= (d_im2[CORDIC_LAT-1] - d_im6[CORDIC_LAT-1]) >>> 3;

                out_re3 <= (d_re3[CORDIC_LAT-1] + c7_re) >>> 3;
                out_im3 <= (d_im3[CORDIC_LAT-1] + c7_im) >>> 3;
                out_re7 <= (d_re3[CORDIC_LAT-1] - c7_re) >>> 3;
                out_im7 <= (d_im3[CORDIC_LAT-1] - c7_im) >>> 3;
            end else begin // FFT: No scaling
                out_re0 <= d_re0[CORDIC_LAT-1] + d_re4[CORDIC_LAT-1];
                out_im0 <= d_im0[CORDIC_LAT-1] + d_im4[CORDIC_LAT-1];
                out_re4 <= d_re0[CORDIC_LAT-1] - d_re4[CORDIC_LAT-1];
                out_im4 <= d_im0[CORDIC_LAT-1] - d_im4[CORDIC_LAT-1];

                out_re1 <= d_re1[CORDIC_LAT-1] + c5_re;
                out_im1 <= d_im1[CORDIC_LAT-1] + c5_im;
                out_re5 <= d_re1[CORDIC_LAT-1] - c5_re;
                out_im5 <= d_im1[CORDIC_LAT-1] - c5_im;

                out_re2 <= d_re2[CORDIC_LAT-1] + d_re6[CORDIC_LAT-1];
                out_im2 <= d_im2[CORDIC_LAT-1] + d_im6[CORDIC_LAT-1];
                out_re6 <= d_re2[CORDIC_LAT-1] - d_re6[CORDIC_LAT-1];
                out_im6 <= d_im2[CORDIC_LAT-1] - d_im6[CORDIC_LAT-1];

                out_re3 <= d_re3[CORDIC_LAT-1] + c7_re;
                out_im3 <= d_im3[CORDIC_LAT-1] + c7_im;
                out_re7 <= d_re3[CORDIC_LAT-1] - c7_re;
                out_im7 <= d_im3[CORDIC_LAT-1] - c7_im;
            end
        end
    end

endmodule