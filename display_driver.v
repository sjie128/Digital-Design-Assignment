`timescale 1ns / 1ps

module display_driver (
    input  wire       clk_50m,
    input  wire       rst_n,
    input  wire       tick_1hz,
    input  wire [3:0] vis_bays,
    input  wire [3:0] vip_bays,
    input  wire [3:0] gate_timer,
    input  wire [4:0] fee_rm,
    input  wire       entry_open,
    input  wire       exit_open,
    input  wire       warn_amber,
    input  wire       is_full,
    input  wire       alarm_trig,
    input  wire       standby_en,
    input  wire [2:0] fsm_state,
    input  wire       misalign_warn,
    output reg  [9:0] LEDR,
    output reg  [6:0] HEX0,
    output reg  [6:0] HEX1,
    output reg  [6:0] HEX2,
    output reg  [6:0] HEX3,
    output reg  [6:0] HEX4,
    output reg  [6:0] HEX5
);

    localparam [6:0] SEG_BLANK = 7'b111_1111,
                     SEG_DASH  = 7'b011_1111,
                     SEG_F     = 7'b000_1110,
                     SEG_U     = 7'b100_0001,
                     SEG_L     = 7'b100_0111,
                     SEG_E     = 7'b000_0110,
                     SEG_O     = 7'b010_0011,
                     SEG_A     = 7'b000_1000;

    reg [24:0] blink_cnt;
    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n)
            blink_cnt <= 25'd0;
        else
            blink_cnt <= blink_cnt + 25'd1;
    end
    wire flash_pulse = blink_cnt[24];

    function [6:0] seg_hex(input [3:0] val);
        case (val)
            4'd0:    seg_hex = 7'b100_0000;
            4'd1:    seg_hex = 7'b111_1001;
            4'd2:    seg_hex = 7'b010_0100;
            4'd3:    seg_hex = 7'b011_0000;
            4'd4:    seg_hex = 7'b001_1001;
            4'd5:    seg_hex = 7'b001_0010;
            4'd6:    seg_hex = 7'b000_0010;
            4'd7:    seg_hex = 7'b111_1000;
            4'd8:    seg_hex = 7'b000_0000;
            4'd9:    seg_hex = 7'b001_0000;
            4'd10:   seg_hex = 7'b000_1000;
            default: seg_hex = SEG_DASH;
        endcase
    endfunction

    wire [3:0] fee_tens = (fee_rm >= 5'd10) ? 4'd1 : 4'd0;
    wire [3:0] fee_ones = (fee_rm >= 5'd10) ? (fee_rm - 5'd10) : fee_rm[3:0];

    always @(*) begin
        if (standby_en) begin
            HEX0 = SEG_BLANK;
            HEX1 = SEG_BLANK;
            HEX2 = SEG_BLANK;
            HEX3 = SEG_BLANK;
            HEX4 = SEG_BLANK;
            HEX5 = SEG_BLANK;
            LEDR = 10'b00_0000_0000;
        end else if (is_full && !entry_open && !exit_open) begin
            HEX5 = SEG_F;
            HEX4 = SEG_U;
            HEX3 = SEG_L;
            HEX2 = SEG_L;
            HEX1 = alarm_trig ? SEG_A : SEG_BLANK;
            HEX0 = SEG_BLANK;

            LEDR[0]   = 1'b0;
            LEDR[1]   = flash_pulse;
            LEDR[2]   = 1'b0;
            LEDR[3]   = 1'b1;
            LEDR[4]   = misalign_warn & flash_pulse;
            LEDR[5]   = flash_pulse;
            LEDR[6]   = alarm_trig;
            LEDR[9:7] = fsm_state;
        end else begin
            HEX0 = seg_hex(gate_timer);

            if (alarm_trig)      HEX1 = SEG_A;
            else if (entry_open) HEX1 = SEG_E;
            else if (exit_open)  HEX1 = SEG_O;
            else                 HEX1 = SEG_DASH;

            HEX5 = seg_hex(vis_bays);
            HEX4 = seg_hex(vip_bays);
            HEX3 = seg_hex(fee_tens);
            HEX2 = seg_hex(fee_ones);

            LEDR[0]   = entry_open;
            LEDR[1]   = ~entry_open;
            LEDR[2]   = exit_open;
            LEDR[3]   = ~exit_open;
            LEDR[4]   = warn_amber | (misalign_warn & flash_pulse);
            LEDR[5]   = is_full;
            LEDR[6]   = alarm_trig;
            LEDR[9:7] = fsm_state;
        end
    end

endmodule