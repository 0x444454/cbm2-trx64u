// SPDX-License-Identifier: GPL-3.0-or-later
// C64U held matrix -> CBM-II set-2 events. See REVISION_0.1.4.md.
// Matrix index is column*8+row. Modifiers: Alt, C=, Ctrl, Shift.
module cbm2_keys(input clk, input reset, input [63:0] keys, input restore,
    output reg [10:0] ps2_key = 0);
    (* ASYNC_REG = "TRUE" *) reg [63:0] k1=0,k2=0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] fn_sync=0;
    reg [63:0] fn_consumed=0;
    wire shift = (k2[15] & ~fn_consumed[15]) | (k2[52] & ~fn_consumed[52]);
    wire ctrl = k2[58] & ~fn_consumed[58];
    wire cbm = k2[61] & ~fn_consumed[61];
    wire fn = fn_sync[1];
    function [8:0] base_code(input [5:0] j);
      begin
        case(j)
          6'd0: base_code=9'h066;
          6'd1: base_code=9'h05a;
          6'd2: base_code=9'h174;
          6'd3: base_code=9'h083;
          6'd4: base_code=9'h005;
          6'd5: base_code=9'h004;
          6'd6: base_code=9'h003;
          6'd7: base_code=9'h172;
          6'd8: base_code=9'h026;
          6'd9: base_code=9'h01d;
          6'd10: base_code=9'h01c;
          6'd11: base_code=9'h025;
          6'd12: base_code=9'h01a;
          6'd13: base_code=9'h01b;
          6'd14: base_code=9'h024;
          6'd16: base_code=9'h02e;
          6'd17: base_code=9'h02d;
          6'd18: base_code=9'h023;
          6'd19: base_code=9'h036;
          6'd20: base_code=9'h021;
          6'd21: base_code=9'h02b;
          6'd22: base_code=9'h02c;
          6'd23: base_code=9'h022;
          6'd24: base_code=9'h03d;
          6'd25: base_code=9'h035;
          6'd26: base_code=9'h034;
          6'd27: base_code=9'h03e;
          6'd28: base_code=9'h032;
          6'd29: base_code=9'h033;
          6'd30: base_code=9'h03c;
          6'd31: base_code=9'h02a;
          6'd32: base_code=9'h046;
          6'd33: base_code=9'h043;
          6'd34: base_code=9'h03b;
          6'd35: base_code=9'h045;
          6'd36: base_code=9'h03a;
          6'd37: base_code=9'h042;
          6'd38: base_code=9'h044;
          6'd39: base_code=9'h031;
          6'd40: base_code=9'h055;
          6'd41: base_code=9'h04d;
          6'd42: base_code=9'h04b;
          6'd43: base_code=9'h04e;
          6'd44: base_code=9'h049;
          6'd45: base_code=9'h04c;
          6'd46: base_code=9'h01e;
          6'd47: base_code=9'h041;
          6'd48: base_code=9'h00e;
          6'd49: base_code=9'h03e;
          6'd50: base_code=9'h04c;
          6'd51: base_code=9'h16c;
          6'd53: base_code=9'h055;
          6'd54: base_code=9'h036;
          6'd55: base_code=9'h04a;
          6'd56: base_code=9'h016;
          6'd57: base_code=9'h00e;
          6'd59: base_code=9'h01e;
          6'd60: base_code=9'h029;
          6'd62: base_code=9'h015;
          6'd63: base_code=9'h169;
          default: base_code=0;
        endcase
      end
    endfunction
    function [12:0] translate(input [5:0] j, input fn, input shift, input ctrl, input cbm);
      begin
        translate={1'b0,cbm,ctrl,shift,base_code(j)};
        if (fn) begin
          case(j)
            6'd8: translate = {4'h0,9'h004};
            6'd11: translate = {4'h0,9'h00c};
            6'd16: translate = {4'h0,9'h003};
            6'd17: translate = {4'h0,9'h17d};
            6'd19: translate = {4'h0,9'h00b};
            6'd24: translate = {4'h0,9'h083};
            6'd26: translate = {4'h0,9'h17a};
            6'd27: translate = {4'h0,9'h00a};
            6'd32: translate = {4'h0,9'h001};
            6'd35: translate = {4'h0,9'h009};
            6'd38: translate = {4'h1,9'h17d};
            6'd39: translate = {4'h1,9'h17a};
            6'd56: translate = {4'h0,9'h005};
            6'd57: translate = {4'h0,9'h076};
            6'd58: translate = {4'h0,9'h00d};
            6'd59: translate = {4'h0,9'h006};
            default: translate=0;
          endcase
        end else if (cbm && !ctrl) begin
          case(j)
            6'd0: translate = {4'h1,9'h066};
            6'd2: translate = {4'h0,9'h16b};
            6'd7: translate = {4'h0,9'h175};
            6'd9: translate = {4'h2,9'h074};
            6'd10: translate = {4'h2,9'h069};
            6'd12: translate = {4'h2,9'h070};
            6'd13: translate = {4'h2,9'h072};
            6'd14: translate = {4'h2,9'h06b};
            6'd17: translate = {4'h2,9'h073};
            6'd18: translate = {4'h2,9'h045};
            6'd20: translate = {4'h2,9'h04e};
            6'd21: translate = {4'h2,9'h03e};
            6'd22: translate = {4'h2,9'h026};
            6'd23: translate = {4'h2,9'h071};
            6'd25: translate = {4'ha,9'h14a};
            6'd26: translate = {4'h2,9'h02e};
            6'd28: translate = {4'h2,9'h046};
            6'd29: translate = {4'h2,9'h06c};
            6'd30: translate = {4'h2,9'h171};
            6'd31: translate = {4'h2,9'h03d};
            6'd33: translate = {4'h2,9'h01e};
            6'd34: translate = {4'h2,9'h075};
            6'd36: translate = {4'h2,9'h036};
            6'd37: translate = {4'h2,9'h016};
            6'd38: translate = {4'h2,9'h07c};
            6'd39: translate = {4'h2,9'h07b};
            6'd40: translate = {4'h2,9'h05d};
            6'd41: translate = {4'h2,9'h14a};
            6'd42: translate = {4'h2,9'h07d};
            6'd43: translate = {4'h2,9'h04c};
            6'd45: translate = {4'h0,9'h054};
            6'd46: translate = {4'h2,9'h025};
            6'd48: translate = {4'h2,9'h052};
            6'd49: translate = {4'h2,9'h00e};
            6'd50: translate = {4'h0,9'h05b};
            6'd51: translate = {4'h1,9'h16c};
            6'd54: translate = {4'h0,9'h05d};
            6'd57: translate = {4'h0,9'h00e};
            6'd60: translate = {4'h1,9'h029};
            6'd62: translate = {4'h2,9'h079};
            6'd56,6'd59,6'd8,6'd11,6'd16,6'd19,6'd24,6'd27: translate=0;
            6'd32: translate = {4'h1,9'h045};
            6'd35: translate = {4'h0,9'h045};
            6'd53: translate = {4'h0,9'h055};
            default: ;
          endcase
        end else if (shift && !ctrl) begin
          case(j)
            6'd2: translate = {4'h0,9'h16b};
            6'd3: translate = {4'h0,9'h00a};
            6'd4: translate = {4'h0,9'h006};
            6'd5: translate = {4'h0,9'h00c};
            6'd6: translate = {4'h0,9'h00b};
            6'd7: translate = {4'h0,9'h175};
            6'd19: translate = {4'h1,9'h03d};
            6'd24: translate = {4'h0,9'h052};
            6'd27: translate = {4'h1,9'h046};
            6'd32: translate = {4'h1,9'h045};
            6'd40: translate = {4'h2,9'h07a};
            6'd43: translate = {4'h4,9'h031};
            6'd45: translate = {4'h0,9'h054};
            6'd46: translate = {4'h2,9'h05b};
            6'd48: translate = {4'h2,9'h055};
            6'd49: translate = {4'h4,9'h021};
            6'd50: translate = {4'h0,9'h05b};
            6'd54: translate = {4'h0,9'h05d};
            6'd57: translate = {4'h0,9'h00e};
            6'd59: translate = {4'h1,9'h052};
            6'd35: translate = {4'h0,9'h045};
            6'd53: translate = {4'h0,9'h055};
            default: ;
          endcase
        end else if (ctrl && !cbm) begin
          case(j)
            6'd45: translate = {4'h0,9'h076}; // CTRL+: ESC
            6'd33: translate = {4'h0,9'h00d}; // CTRL+I TAB
            default: ;
          endcase
        end else if (!shift && !ctrl && !cbm) begin
          case(j)
            6'd40: translate = {4'h1,9'h055};
            6'd45: translate = {4'h1,9'h04c};
            6'd46: translate = {4'h1,9'h01e};
            6'd48: translate = {4'h1,9'h00e};
            6'd49: translate = {4'h1,9'h03e};
            6'd54: translate = {4'h1,9'h036};
            default: ;
          endcase
        end
      end
    endfunction
    // The CBM-II has a single set of physical modifier lines. If two held
    // chords require incompatible modifiers, prioritize translated chords,
    // then the lowest matrix index; never emit an incorrect mixed chord.
    // One lookup, scanned in two passes to avoid replicating the translator
    // 64 times. Snapshot input for coherent modifier selection and key events.
    reg [511:0] desired=0, seen=0, work=0;
    reg [63:0] sample_keys=0;
    reg sf=0, ss=0, sc=0, sm=0;
    reg [3:0] mods=0, default_mods=0;
    reg [5:0] key_scan=0;
    reg [1:0] phase=0;
    reg found=0, override_found=0;
    wire [12:0] tr=translate(key_scan,sf,ss,sc,sm);
    wire valid=sample_keys[key_scan] && tr[8:0]!=0;
    always @(posedge clk) begin
        if(reset) begin
            desired<=0; work<=0; phase<=0; key_scan<=0;
            mods<=0; default_mods<=0; found<=0; override_found<=0;
        end else case(phase)
          0: begin
              sample_keys<=k2 & (fn ? 64'hFFFFFFFFFFFFFFFF : ~fn_consumed);
              sf<=fn; ss<=shift; sc<=ctrl; sm<=cbm;
              default_mods<=fn ? 4'd0 : {1'b0,cbm,ctrl,shift};
              mods<=fn ? 4'd0 : {1'b0,cbm,ctrl,shift};
              found<=0; override_found<=0; key_scan<=0; work<=0; phase<=1;
          end
          1: begin
              if(valid && (!found || (!override_found && tr[12:9]!=default_mods))) begin
                  mods<=tr[12:9]; found<=1;
                  override_found<=(tr[12:9]!=default_mods);
              end
              if(key_scan==63) begin key_scan<=0; phase<=2; end
              else key_scan<=key_scan+1'b1;
          end
          2: begin
              if(valid && tr[12:9]==mods) work[tr[8:0]]<=1'b1;
              if(key_scan==63) phase<=3;
              else key_scan<=key_scan+1'b1;
          end
          3: begin
              desired<=work | (mods[0] ? (512'd1<<9'h012) : 512'd0)
                            | (mods[1] ? (512'd1<<9'h014) : 512'd0)
                            | (mods[2] ? (512'd1<<9'h078) : 512'd0)
                            | (mods[3] ? (512'd1<<9'h011) : 512'd0);
              phase<=0;
          end
        endcase
    end
    // Break ordinary keys before changing modifiers; make modifiers before
    // ordinary keys. This avoids emitting the wrong symbol on a chord change.
    localparam [511:0] MODMASK=(512'd1<<9'h012)|(512'd1<<9'h014)|(512'd1<<9'h078)|(512'd1<<9'h011);
    reg [511:0] target;
    wire mod_change = ((desired ^ seen) & MODMASK)!=0;
    always @* begin
        if(mod_change && (seen & ~MODMASK)!=0) target=seen & MODMASK;
        else if(mod_change) target=desired & MODMASK;
        else target=desired;
    end
    reg [8:0] scan=0;
    reg gap=0;
    always @(posedge clk) begin
        k1<=keys; k2<=k1; fn_sync<={fn_sync[0],restore};
        // A key used in an FN chord must not type its normal character
        // if RESTORE is released first. Release each latch with its key.
        fn_consumed <= k2 & (fn_consumed | {64{fn}});
        if(reset) begin seen<=0; ps2_key<=0; scan<=0; gap<=0; fn_consumed<=0; end
        else if(gap) gap<=0;
        else if(target[scan]!=seen[scan]) begin
            seen[scan]<=target[scan];
            ps2_key<={~ps2_key[10],target[scan],scan}; gap<=1;
        end else scan<=scan+1'b1;
    end
endmodule
