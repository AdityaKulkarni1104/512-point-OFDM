module fpga_top (
    input  wire clk,
    input  wire rst,
    input  wire valid_in,
    input  wire serial_in,
    output wire tx_valid,
    output wire rx_valid,
    output wire recovered_bit
);

    wire signed [15:0] tx_out_re, tx_out_im;

    transmitter_top #(.W(16)) TX_inst (
        .clk      (clk),
        .rst      (rst),
        .valid_in (valid_in),
        .data_in  (serial_in),
        .tx_out_re(tx_out_re),
        .tx_out_im(tx_out_im),
        .valid_out(tx_valid)
    );

    receiver_top #(.W(16)) RX_inst (
        .clk      (clk),
        .rst      (rst),
        .valid_in (tx_valid),
        .rx_in_re (tx_out_re),
        .rx_in_im (tx_out_im),
        .data_out (recovered_bit),
        .valid_out(rx_valid)
    );

endmodule