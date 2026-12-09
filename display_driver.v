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
    output reg  [9:0] LEDR,
    output reg  [6:0] HEX0,
    output reg  [6:0] HEX1,
    output reg  [6:0] HEX2,
    output reg  [6:0] HEX3,
    output reg  [6:0] HEX4,
    output reg  [6:0] HEX5
);

    // Active-low 7-segment character encodings (gfedcba)
    localparam [6:0] SEG_BLANK = 7'b111_1111,
                     SEG_DASH  = 7'b011_1111,
                     SEG_F     = 7'b000_1110,
                     SEG_U     = 7'b100_0001,
                     SEG_L     = 7'b100_0111,
                     SEG_E     = 7'b000_0110,
                     SEG_O     = 7'b010_0011,
                     SEG_A     = 7'b000_1000;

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
            4'd10:   seg_hex = 7'b000_1000; // 'A' for 10
            default: seg_hex = SEG_DASH;
        endcase
    endfunction

    wire [3:0] fee_tens = (fee_rm >= 5'd10) ? 4'd1 : 4'd0;
    wire [3:0] fee_ones = (fee_rm >= 5'd10) ? (fee_rm - 5'd10) : fee_rm[3:0];

    always @(*) begin
        if (standby_en) begin
            // Hardware Power-Saving Standby: blank all 42 HEX segments & idle LEDs
            HEX0 = SEG_BLANK;
            HEX1 = SEG_BLANK;
            HEX2 = SEG_BLANK;
            HEX3 = SEG_BLANK;
            HEX4 = SEG_BLANK;
            HEX5 = SEG_BLANK;
            LEDR = 10'b00_0000_0000;
        end else begin
            HEX0 = seg_hex(gate_timer);

            if (alarm_trig)
                HEX1 = SEG_A;
            else if (entry_open)
                HEX1 = SEG_E;
            else if (exit_open)
                HEX1 = SEG_O;
            else
                HEX1 = SEG_DASH;

            if (is_full && !exit_open) begin
                // Spell "FULL" across HEX5..HEX2 when visitor lot is full
                HEX5 = SEG_F;
                HEX4 = SEG_U;
                HEX3 = SEG_L;
                HEX2 = SEG_L;
            end else begin
                HEX5 = seg_hex(vis_bays);
                HEX4 = seg_hex(vip_bays);
                HEX3 = seg_hex(fee_tens);
                HEX2 = seg_hex(fee_ones);
            end

            LEDR[0]   = entry_open;
            LEDR[1]   = ~entry_open;
            LEDR[2]   = exit_open;
            LEDR[3]   = ~exit_open;
            LEDR[4]   = warn_amber;
            LEDR[5]   = is_full;
            LEDR[6]   = alarm_trig;
            LEDR[9:7] = fsm_state;
        end
    end

endmodule