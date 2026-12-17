module cordic_rotator #(
    parameter WIDTH  = 16,
    parameter STAGES = 10
)(
    input  wire                    clk,
    input  wire                    rst,
    input  wire signed [WIDTH-1:0] x_in,
    input  wire signed [WIDTH-1:0] y_in,
    input  wire signed [15:0]      angle_in,  // [-pi, pi) mapped to [-32768, 32767]
    output reg  signed [WIDTH-1:0] x_out,
    output reg  signed [WIDTH-1:0] y_out
);

    // Pre-computed arctan(2^-i) scaled to 16-bit signed angle: round(atan(2^-i)/pi * 32768)
    wire signed [15:0] atan_lut [0:9];
    assign atan_lut[0] = 16'd8192; // 45.000 deg
    assign atan_lut[1] = 16'd4836; // 26.565 deg
    assign atan_lut[2] = 16'd2555; // 14.036 deg
    assign atan_lut[3] = 16'd1297; //  7.125 deg
    assign atan_lut[4] = 16'd651;  //  3.576 deg
    assign atan_lut[5] = 16'd326;  //  1.790 deg
    assign atan_lut[6] = 16'd163;  //  0.895 deg
    assign atan_lut[7] = 16'd81;   //  0.448 deg
    assign atan_lut[8] = 16'd41;   //  0.224 deg
    assign atan_lut[9] = 16'd20;   //  0.112 deg

    // Pipeline registers (extra 2 bits for internal overflow guard)
    reg signed [WIDTH+1:0] x [0:STAGES];
    reg signed [WIDTH+1:0] y [0:STAGES];
    reg signed [15:0]      z [0:STAGES];

    // Stage 0: Quadrant Pre-Rotation into [-pi/2, +pi/2]
    always @(posedge clk) begin
        if (rst) begin
            x[0] <= 0;
            y[0] <= 0;
            z[0] <= 0;
        end else begin
            // Check top 2 MSBs: 01 (+90 to +180) or 10 (-180 to -90)
            if (angle_in[15] ^ angle_in[14]) begin
                x[0] <= -{{2{x_in[WIDTH-1]}}, x_in};
                y[0] <= -{{2{y_in[WIDTH-1]}}, y_in};
                z[0] <= {~angle_in[15], angle_in[14:0]}; // Add/Sub pi
            end else begin
                x[0] <= {{2{x_in[WIDTH-1]}}, x_in};
                y[0] <= {{2{y_in[WIDTH-1]}}, y_in};
                z[0] <= angle_in;
            end
        end
    end

    // Stages 1 to STAGES: Unrolled Pipelined CORDIC Iterations
    genvar i;
    generate
        for (i = 0; i < STAGES; i = i + 1) begin : cordic_stage
            always @(posedge clk) begin
                if (rst) begin
                    x[i+1] <= 0;
                    y[i+1] <= 0;
                    z[i+1] <= 0;
                end else begin
                    if (z[i] >= 0) begin
                        x[i+1] <= x[i] - (y[i] >>> i);
                        y[i+1] <= y[i] + (x[i] >>> i);
                        z[i+1] <= z[i] - atan_lut[i];
                    end else begin
                        x[i+1] <= x[i] + (y[i] >>> i);
                        y[i+1] <= y[i] - (x[i] >>> i);
                        z[i+1] <= z[i] + atan_lut[i];
                    end
                end
            end
        end
    endgenerate

    // Output Scaling Compensation (Multiplierless CSD for K = 0.60742)
    wire signed [WIDTH+1:0] x_scaled = (x[STAGES] >>> 1) + (x[STAGES] >>> 3) 
                                     - (x[STAGES] >>> 6) - (x[STAGES] >>> 9);
    wire signed [WIDTH+1:0] y_scaled = (y[STAGES] >>> 1) + (y[STAGES] >>> 3) 
                                     - (y[STAGES] >>> 6) - (y[STAGES] >>> 9);

    always @(posedge clk) begin
        if (rst) begin
            x_out <= 0;
            y_out <= 0;
        end else begin
            x_out <= x_scaled[WIDTH-1:0];
            y_out <= y_scaled[WIDTH-1:0];
        end
    end

endmodule
