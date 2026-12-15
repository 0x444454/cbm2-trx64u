// SPDX-License-Identifier: GPL-3.0-or-later
// App byte aperture, cpu_clk -> always-running guest root clock.
// 100..102: 24-bit address; 104: data with auto increment after completion;
// 108: model bits [0] high profile [1] reserved [2] NTSC [3] 1MHz;
//      [4] P500 [5] cartridge enabled [6] color RAM clear [7] P500 joysticks.
// 125: extended config [1:0] RAM size, [3:2] Cxxx mode, [4] B-High GFX enable.
// 124: live/sticky drive LED status, write bit0 to start 2s lamp test.
// 109: ROM ready, default 0 keeps the guest reset until the app has loaded it.
// 110: drive control [0] enable [1]4040; 111: two mount toggles;
// 114..117,118..11B: image sizes. Drive images at DDR 01400000/01600000.
// 10A revision; 10B fatal aperture timeout; 10C hardware flags; 10D..10F exec address;
// 112 exec toggle / pending; 113 last opcode; 11C..11E last fetch address;
// 120..123 instruction fetch count. Host acknowledges mailbox timeout and holds reset.
module cbm2_loader(input clk, input we, input re, input [16:0] addr,
    input [7:0] wdata, output reg [7:0] rdata = 0, output reg ack = 0,
    output reg [7:0] cfg = 1, output reg [7:0] cfg_ext = 0, output reg ready = 0,
    output reg [7:0] drive_ctl = 0, output reg [1:0] mount_tgl = 0,
    output reg [63:0] drive_sizes = 0,
    input [7:0] diag_flags, input [1:0] drive_led, output reg led_test=0, input [31:0] diag_cpu, input [31:0] diag_steps,
    output reg [19:0] exec_target = 0, output reg exec_req = 0, input exec_done,
    output reg req = 0, output reg req_we = 0, output reg [23:0] req_addr = 0,
    output reg [7:0] req_data = 0, input done, input [7:0] done_data);
    reg [23:0] index = 0;
    reg pending = 0;
    reg fault = 0;
    reg [23:0] timeout_count = 0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] es = 0;
    reg [1:0] led_a=0,led_b=0,led_seen=0;
    reg [27:0] led_timer=0;
    reg [7:0] flags_a=0, flags_b=0, flags_q=0;
    reg [31:0] cpu_a=0,cpu_b=0,cpu_q=0, steps_a=0,steps_b=0,steps_q=0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] ds = 0;
    always @(posedge clk) begin
        led_a <= drive_led; led_b <= led_a; led_seen <= led_seen | led_b;
        if (led_timer != 0) led_timer <= led_timer - 1;
        led_test <= led_timer != 0;
        ds <= {ds[0],done}; es <= {es[0],exec_done}; ack <= 0;
        flags_a <= diag_flags; flags_b <= flags_a; if(flags_a==flags_b) flags_q<=flags_b;
        cpu_a <= diag_cpu; cpu_b <= cpu_a; if(cpu_a==cpu_b) cpu_q<=cpu_b;
        steps_a <= diag_steps; steps_b <= steps_a; if(steps_a==steps_b) steps_q<=steps_b;
        if (pending) begin
            if (ds[1] == req) begin
                rdata <= done_data; ack <= 1; pending <= 0; index <= index + 1;
            end else if (&timeout_count) begin
                // Return to host even if the root clock or DDR bridge failed.
                // Do not reuse a mailbox whose completion is unknown.
                fault <= 1; ready <= 0; ack <= 1; pending <= 0; rdata <= 8'hFF;
            end else timeout_count <= timeout_count + 1;
        end else if (we || re) begin
            ack <= 1; rdata <= 0;
            case (addr[7:0])
            8'h00,8'h01,8'h02: begin
                rdata <= index[8*addr[1:0] +: 8];
                if (we) index[8*addr[1:0] +: 8] <= wdata;
            end
            8'h04: begin
                if (fault) rdata <= 8'hFF;
                else begin
                    req_addr <= index; req_data <= wdata; req_we <= we; req <= ~req;
                    pending <= 1; ack <= 0; timeout_count <= 0;
                end
            end
            8'h08: begin rdata <= cfg; if (we) cfg <= wdata; end
            8'h09: begin rdata <= {7'd0,ready}; if (we) ready <= wdata[0] && !fault; end
            8'h0A: rdata <= 8'hB9; // application/RTL interface revision
            8'h0B: rdata <= {7'd0,fault};
            8'h0C: rdata <= flags_q;
            8'h0D,8'h0E,8'h0F: begin
                case(addr[1:0])
                1: rdata <= exec_target[7:0];
                2: rdata <= exec_target[15:8];
                3: rdata <= {4'd0,exec_target[19:16]};
                endcase
                if (we && es[1] == exec_req) begin
                    case(addr[1:0])
                    1: exec_target[7:0] <= wdata;
                    2: exec_target[15:8] <= wdata;
                    3: exec_target[19:16] <= wdata[3:0];
                    endcase
                end
            end
            8'h12: begin
                rdata <= {7'd0,(es[1] != exec_req)};
                if (we && wdata[0] && ready && !fault && es[1] == exec_req) exec_req <= ~exec_req;
            end
            8'h13: rdata <= cpu_q[7:0]; // last opcode
            8'h1C: rdata <= cpu_q[15:8];
            8'h1D: rdata <= cpu_q[23:16];
            8'h1E: rdata <= cpu_q[31:24];
            8'h1F: rdata <= steps_q[7:0];
            8'h20,8'h21,8'h22,8'h23: rdata <= steps_q[8*addr[1:0] +: 8];
            8'h24: begin
                rdata <= {3'b0,led_test,led_seen,led_b};
                if (we) begin led_seen <= led_b; if (wdata[0]) led_timer <= 28'd200000000; end
            end
            8'h25: begin rdata <= cfg_ext; if (we) cfg_ext <= wdata & 8'h1F; end
            8'h10: begin rdata <= drive_ctl; if (we) drive_ctl <= wdata & 3; end
            8'h11: begin rdata <= {6'd0,mount_tgl}; if (we) mount_tgl <= wdata[1:0]; end
            8'h14,8'h15,8'h16,8'h17,8'h18,8'h19,8'h1A,8'h1B: begin
                rdata <= drive_sizes[8*(addr[3:0]-4) +: 8];
                if (we) drive_sizes[8*(addr[3:0]-4) +: 8] <= wdata;
            end
            default: ;
            endcase
        end
    end
endmodule
