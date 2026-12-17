module fpga_top_sysgen (
    input  wire clk,
    input  wire ce,           // Required by System Generator / Model Composer
    input  wire rst,
    input  wire valid_in,
    input  wire serial_in,
    output wire tx_valid,
    output wire rx_valid,
    output wire recovered_bit
);

    fpga_top u_dut (
        .clk          (clk),
        .rst          (rst),
        .valid_in     (valid_in & ce),
        .serial_in    (serial_in),
        .tx_valid     (tx_valid),
        .rx_valid     (rx_valid),
        .recovered_bit(recovered_bit)
    );

endmodule