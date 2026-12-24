`timescale 1ns / 1ps
// Single authoritative ticket ledger. IDs 0..9 visitor, 10..14 VIP, 15 invalid.
module bay_counter #(
    parameter [3:0] MAX_VIS = 4'd10,
    parameter [3:0] MAX_VIP = 4'd5,
    parameter integer FEE_STEP_SEC = 10,
    parameter [4:0] BASE_FEE_RM = 5'd2,
    parameter [4:0] MAX_FEE_RM = 5'd15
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
    output reg [4:0] fee_rm,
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
    // Constant thresholds avoid a 48-bit general-purpose divider.
    function [4:0] calculate_fee;
        input [47:0] elapsed_ms;
        integer n;
        begin
            calculate_fee = BASE_FEE_RM;
            for (n=1; n<=({27'd0,MAX_FEE_RM}-{27'd0,BASE_FEE_RM}); n=n+1)
                if (elapsed_ms >= n*FEE_STEP_SEC*1000)
                    calculate_fee = BASE_FEE_RM + n[4:0];
        end
    endfunction

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            used_ids <= 16'd0;
            now_ms <= 48'd0;
            vis_bays <= MAX_VIS;
            vip_bays <= MAX_VIP;
            fee_rm <= 5'd0;
            fee_valid <= 1'b0;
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

            // Quote is frozen at the original valid exit request time, not
            // at the end of the gate cycle or after waiting in the pending slot.
            if (fee_clear) begin
                fee_rm <= 5'd0;
                fee_valid <= 1'b0;
            end else if (fee_quote && transaction_id < 4'd15 && used_ids[transaction_id]) begin
                fee_rm <= calculate_fee(exit_request_ms - entry_ms[transaction_id]);
                fee_valid <= 1'b1;
            end
        end
    end
endmodule
