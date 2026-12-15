// SPDX-License-Identifier: GPL-3.0-or-later
// Replacement for the upstream single-port Altera color-RAM wrapper.
module sram #(parameter DATAWIDTH=8, parameter ADDRWIDTH=10)(
    input clock_a, input [ADDRWIDTH-1:0] address_a,
    input [DATAWIDTH-1:0] data_a, input wren_a, output reg [DATAWIDTH-1:0] q_a);
    (* ram_style="block" *) reg [DATAWIDTH-1:0] mem [0:(1<<ADDRWIDTH)-1];
    always @(posedge clock_a) begin
        if(wren_a) mem[address_a]<=data_a;
        q_a<=mem[address_a];
    end
endmodule
