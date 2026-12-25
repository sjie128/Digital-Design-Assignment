`timescale 1ns / 1ps
module carpark_core #(
    parameter [3:0] MAX_VIS=4'd10,
    parameter [3:0] MAX_VIP=4'd5,
    parameter [3:0] GATE_TIME=4'd5,
    parameter [4:0] IDLE_TIMEOUT=5'd15,
    parameter [13:0] CLOSE_SETTLE_MS=14'd500
)(
    input wire clk_50m, rst_n, tick_1hz, tick_1khz,
    input wire entry_pulse, exit_pulse, alarm_clr_pulse,
    input wire vip_sw, tailgate_pulse, emerg_sw,
    input wire [3:0] selected_id,
    input wire physical_mode, s1, s2, s3,
    output wire [3:0] vis_bays, vip_bays, gate_timer,
    output wire [47:0] fee_rm,
    output wire fee_valid,
    output wire entry_open, exit_open, warn_amber, is_full, alarm_trig, standby_en,
    output wire [2:0] fsm_state,
    output wire [3:0] transaction_id,
    output wire denied, pending_valid
);
    wire [15:0] used_ids;
    wire [47:0] now_ms, exit_request_ms;
    wire [3:0] free_id;
    wire request_vip, entry_commit, exit_commit, fee_quote, fee_clear;

    bay_counter #(.MAX_VIS(MAX_VIS),.MAX_VIP(MAX_VIP)) u_bay_counter (
        .clk_50m(clk_50m),.rst_n(rst_n),.tick_1khz(tick_1khz),
        .request_vip(request_vip),.free_id(free_id),.used_ids(used_ids),.now_ms(now_ms),
        .transaction_id(transaction_id),.exit_request_ms(exit_request_ms),
        .entry_commit(entry_commit),.exit_commit(exit_commit),.fee_quote(fee_quote),
        .fee_clear(fee_clear),.vis_bays(vis_bays),.vip_bays(vip_bays),
        .fee_rm(fee_rm),.fee_valid(fee_valid)
    );

    core_fsm #(.GATE_TIME(GATE_TIME),.IDLE_TIMEOUT(IDLE_TIMEOUT),.CLOSE_SETTLE_MS(CLOSE_SETTLE_MS))
    u_core_fsm (
        .clk_50m(clk_50m),.rst_n(rst_n),.tick_1hz(tick_1hz),.tick_1khz(tick_1khz),
        .entry_pulse(entry_pulse),.exit_pulse(exit_pulse),.alarm_clr_pulse(alarm_clr_pulse),
        .vip_sw(vip_sw),.tailgate_pulse(tailgate_pulse),.emerg_sw(emerg_sw),
        .selected_id(selected_id),.physical_mode(physical_mode),.s1(s1),.s2(s2),.s3(s3),
        .vis_bays(vis_bays),.vip_bays(vip_bays),.free_id(free_id),.used_ids(used_ids),.now_ms(now_ms),
        .request_vip(request_vip),.transaction_id(transaction_id),.exit_request_ms(exit_request_ms),
        .entry_commit(entry_commit),.exit_commit(exit_commit),.fee_quote(fee_quote),.fee_clear(fee_clear),
        .gate_timer(gate_timer),.entry_open(entry_open),.exit_open(exit_open),
        .warn_amber(warn_amber),.is_full(is_full),.alarm_trig(alarm_trig),
        .standby_en(standby_en),.fsm_state(fsm_state),.denied(denied),.pending_valid(pending_valid)
    );
endmodule
