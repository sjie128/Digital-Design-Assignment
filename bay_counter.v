`timescale 1ns / 1ps
// Single authoritative ticket ledger. IDs 0..9 visitor, 10..14 VIP, 15 invalid.
module bay_counter #(
    parameter [3:0] MAX_VIS = 4'd10,
    parameter [3:0] MAX_VIP = 4'd5
)(
    input wire clk_50m, rst_n, tick_1khz,
    input wire request_vip,
    output reg [3:0] free_id,
    output reg [15:0] used_ids,
    output reg [47:0] now_ms,
    input wire [3:0] transaction_id,
    input wire [47:0] exit_request_ms,
    input wire entry_commit, exit_commit, fee_quote, fee_clear,
    output reg [3:0] vis_bays, vip_bays,
    output reg [47:0] fee_rm,
    output reg fee_valid
);
    reg [47:0] entry_ms [0:14];
    integer i, j;
    // First free ticket in appropriate class. Reservation held in the sole FSM.
    always @(*) begin
        free_id = 4'd15;
        for (i=0; i<15; i=i+1) begin
            if (free_id == 4'd15 && !used_ids[i] &&
                ((!request_vip && i<MAX_VIS) ||
                 (request_vip && i>=10 && i<32'd10+{28'd0,MAX_VIP})))
                free_id = i[3:0];
        end
    end
    // Option B (demo scale): 1000 ms = one parking hour.
    // RM2 for the first started hour, RM1 for each subsequent started hour,
    // max RM8 per rolling 24000 ms (24 parking hours), measured from entry.
    // The full fee is retained internally; the display can show RM00..99.
    // Serial unsigned division by 24000 takes 48 clock cycles (~0.96 us at 50 MHz).
    // Avoid a large combinational 48-bit divider on the FPGA.
    reg [47:0] div_work;
    reg [14:0] div_rem;
    reg [5:0] div_left;
    wire [15:0] trial_rem = {div_rem, div_work[47]};
    wire quotient_bit = trial_rem >= 16'd24000;
    wire [15:0] reduced_rem = quotient_bit ? trial_rem - 16'd24000 : trial_rem;
    wire [47:0] next_work = {div_work[46:0], quotient_bit};

    function [3:0] partial_day_fee;
        input [14:0] remaining_ms;
        begin
            if (remaining_ms == 0)         partial_day_fee = 4'd0;
            else if (remaining_ms <= 1000) partial_day_fee = 4'd2;
            else if (remaining_ms <= 2000) partial_day_fee = 4'd3;
            else if (remaining_ms <= 3000) partial_day_fee = 4'd4;
            else if (remaining_ms <= 4000) partial_day_fee = 4'd5;
            else if (remaining_ms <= 5000) partial_day_fee = 4'd6;
            else if (remaining_ms <= 6000) partial_day_fee = 4'd7;
            else                         partial_day_fee = 4'd8;
        end
    endfunction

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            used_ids <= 16'd0;
            now_ms <= 48'd0;
            vis_bays <= MAX_VIS;
            vip_bays <= MAX_VIP;
            fee_rm <= 48'd0;
            fee_valid <= 1'b0;
            div_work <= 48'd0;
            div_rem <= 15'd0;
            div_left <= 6'd0;
            for (j=0; j<15; j=j+1) entry_ms[j] <= 48'd0;
        end else begin
            if (tick_1khz) now_ms <= now_ms + 48'd1;

            if (transaction_id < 4'd15) begin
                if (entry_commit && !used_ids[transaction_id]) begin
                    if ((transaction_id < MAX_VIS && vis_bays != 0) ||
                        (transaction_id >= 10 && transaction_id < 10+MAX_VIP && vip_bays != 0)) begin
                        used_ids[transaction_id] <= 1'b1;
                        entry_ms[transaction_id] <= now_ms;
                        if (transaction_id < 10) vis_bays <= vis_bays - 4'd1;
                        else vip_bays <= vip_bays - 4'd1;
                    end
                end else if (exit_commit && used_ids[transaction_id]) begin
                    used_ids[transaction_id] <= 1'b0;
                    if (transaction_id < 10) vis_bays <= vis_bays + 4'd1;
                    else vip_bays <= vip_bays + 4'd1;
                end
            end

            // Freeze elapsed duration at the original exit REQUEST, not at
            // barrier closure, or after waiting for a pending opposite request.
            // fee_clear cancels a quote even if calculation is still in progress.
            // Recovery-only KEY2 asserts fee_clear, NOT fee_quote: fee waived.
            if (fee_clear) begin
                fee_rm <= 48'd0;
                fee_valid <= 1'b0;
                div_left <= 6'd0;
                div_work <= 48'd0;
                div_rem <= 15'd0;
            end else if (fee_quote && transaction_id < 4'd15 && used_ids[transaction_id]) begin
                div_work <= exit_request_ms - entry_ms[transaction_id];
                div_rem <= 15'd0;
                div_left <= 6'd48;
                fee_rm <= 48'd0;
                fee_valid <= 1'b0;
            end else if (div_left != 0) begin
                div_work <= next_work;
                div_rem <= reduced_rem[14:0];
                div_left <= div_left - 6'd1;
                if (div_left == 6'd1) begin
                    // Each complete rolling day contributes exactly RM8.
                    // Minimum RM2 for a zero-duration normal exit.
                    if (next_work == 0 && reduced_rem == 0)
                        fee_rm <= 48'd2;
                    else
                        fee_rm <= (next_work << 3) +
                                  {44'd0, partial_day_fee(reduced_rem[14:0])};
                    fee_valid <= 1'b1;
                end
            end
        end
    end
endmodule
