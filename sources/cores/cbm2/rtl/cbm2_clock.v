// SPDX-License-Identifier: GPL-3.0-or-later
// 100 MHz host CPU clock -> 36 MHz CBM-II business system clock.
// Memory wait states gate the guest with BUFGCE, never with a fabric AND gate.
(* KEEP_HIERARCHY = "yes" *) module cbm2_clock(input cpu_clk, input rst, input run,
                  output root_clk, output guest_clk, output locked);
`ifdef CBM2_SIM
    assign root_clk = cpu_clk;
    assign locked = !rst;
    reg enable = 0;
    always @(negedge cpu_clk) enable <= run;
    assign guest_clk = cpu_clk & enable;
`else
    wire fb, fb_buf, raw;
    MMCME2_BASE #(.CLKIN1_PERIOD(10.0), .DIVCLK_DIVIDE(1),
        .CLKFBOUT_MULT_F(9.0), .CLKOUT0_DIVIDE_F(25.0)) pll (
        .CLKIN1(cpu_clk), .CLKFBIN(fb_buf), .CLKFBOUT(fb), .CLKOUT0(raw),
        .RST(rst), .PWRDWN(1'b0), .LOCKED(locked), .CLKFBOUTB(),
        .CLKOUT0B(), .CLKOUT1(), .CLKOUT1B(), .CLKOUT2(), .CLKOUT2B(),
        .CLKOUT3(), .CLKOUT3B(), .CLKOUT4(), .CLKOUT5(), .CLKOUT6());
    BUFG feedback(.I(fb), .O(fb_buf));
    BUFG root(.I(raw), .O(root_clk));
    BUFGCE guest(.I(raw), .CE(run), .O(guest_clk));
`endif
endmodule
