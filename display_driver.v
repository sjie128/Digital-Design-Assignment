`timescale 1ns / 1ps
module display_driver (
    input wire clk_50m, rst_n, tick_1hz,
    input wire [3:0] vis_bays, vip_bays, gate_timer,
    input wire [47:0] fee_rm,
    input wire fee_valid,
    input wire entry_open, exit_open, warn_amber, is_full, alarm_trig, standby_en,
    input wire [2:0] fsm_state,
    input wire misalign_warn,
    input wire [3:0] transaction_id, selected_id,
    input wire preview_id, denied,
    output reg [9:0] LEDR,
    output reg [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
);
    localparam [6:0] BLANK=7'b1111111, DASH=7'b0111111,
        SEG_F=7'b0001110, SEG_U=7'b1000001, SEG_L=7'b1000111,
        SEG_E=7'b0000110, SEG_O=7'b0100011, SEG_A=7'b0001000,
        SEG_r=7'b0101111, SEG_d=7'b0100001, SEG_t=7'b0000111,
        SEG_H=7'b0001001, SEG_I=7'b1111001;
    reg [24:0] blink_cnt;
    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) blink_cnt <= 0;
        else blink_cnt <= blink_cnt+1'b1;
    end
    wire flash_pulse=blink_cnt[24];
    function [6:0] seg_hex;
        input [3:0] val;
        case(val)
            0:seg_hex=7'b1000000; 1:seg_hex=7'b1111001;
            2:seg_hex=7'b0100100; 3:seg_hex=7'b0110000;
            4:seg_hex=7'b0011001; 5:seg_hex=7'b0010010;
            6:seg_hex=7'b0000010; 7:seg_hex=7'b1111000;
            8:seg_hex=7'b0000000; 9:seg_hex=7'b0010000;
            10:seg_hex=7'b0001000;
            default:seg_hex=DASH;
        endcase
    endfunction
    // The two fee/ticket digits can display all decimal values 00..99.
    // This function is only called with a value within that range.
    function [3:0] tens_digit;
        input [6:0] value;
        integer n;
        begin
            tens_digit=0;
            for (n=1; n<=9; n=n+1)
                if ({25'd0,value}>=n*32'd10) tens_digit=n[3:0];
        end
    endfunction
    function [6:0] decimal_tens;
        input [6:0] value;
        begin decimal_tens=seg_hex(tens_digit(value)); end
    endfunction
    function [6:0] decimal_ones;
        input [6:0] value;
        reg [6:0] ones;
        begin
            ones=value-({3'd0,tens_digit(value)}*7'd10);
            decimal_ones=seg_hex(ones[3:0]);
        end
    endfunction
    always @(*) begin
        HEX5=seg_hex(vis_bays); HEX4=seg_hex(vip_bays);
        HEX3=BLANK; HEX2=BLANK; HEX1=DASH; HEX0=BLANK;
        LEDR=10'd0;
        // Preserve existing LED assignments, including shared AI/closing LED4.
        LEDR[0]=entry_open; LEDR[1]=!entry_open;
        LEDR[2]=exit_open; LEDR[3]=!exit_open;
        LEDR[4]=warn_amber | (misalign_warn & flash_pulse);
        LEDR[5]=is_full; LEDR[6]=alarm_trig; LEDR[9:7]=fsm_state;
        if (standby_en) begin
            HEX5=BLANK; HEX4=BLANK; HEX3=BLANK; HEX2=BLANK; HEX1=BLANK; HEX0=BLANK;
            LEDR=10'd0;
            LEDR[5]=is_full; LEDR[6]=alarm_trig;
        end else if (fsm_state==3'd7) begin
            HEX1=SEG_r; // operator reconciliation required
        end else if (alarm_trig) begin
            HEX1=SEG_A;
        end else if (fsm_state==3'd1) begin
            HEX1=SEG_E; HEX0=seg_hex(gate_timer);
            HEX3=decimal_tens({3'b000,transaction_id}); HEX2=decimal_ones({3'b000,transaction_id});
        end else if (fsm_state==3'd2) begin
            HEX1=SEG_O; HEX0=seg_hex(gate_timer);
            if (fee_valid) begin
                if (fee_rm > 48'd99) begin
                    // Two displays cannot show a three-digit fee. Do not
                    // wrap or falsely cap it at 99; show HI (approx. H1).
                    HEX3=SEG_H; HEX2=SEG_I;
                end else begin
                    HEX3=decimal_tens(fee_rm[6:0]);
                    HEX2=decimal_ones(fee_rm[6:0]);
                end
            end
        end else if (denied) begin
            HEX1=SEG_d;
        end else if (preview_id) begin
            HEX1=SEG_t;
            if (selected_id!=15) begin
                HEX3=decimal_tens({3'b000,selected_id}); HEX2=decimal_ones({3'b000,selected_id});
            end else begin HEX3=DASH; HEX2=DASH; end
        end else if (is_full) begin
            HEX5=SEG_F; HEX4=SEG_U; HEX3=SEG_L; HEX2=SEG_L; HEX1=BLANK;
        end
    end
endmodule
