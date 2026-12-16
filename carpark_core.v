`timescale 1ns / 1ps

module carpark_core #(
    parameter [3:0] MAX_VIS      = 4'd10,
    parameter [3:0] MAX_VIP      = 4'd5,
    parameter [3:0] GATE_TIME    = 4'd5,
    parameter [4:0] IDLE_TIMEOUT = 5'd15
)(
    input  wire       clk_50m,
    input  wire       rst_n,
    input  wire       tick_1hz,
    input  wire       entry_pulse,
    input  wire       exit_pulse,
    input  wire       alarm_clr_pulse,
    input  wire       vip_sw,
    input  wire       tailgate_pulse,
    input  wire       emerg_sw,

    output wire [3:0] vis_bays,
    output wire [3:0] vip_bays,
    output wire [3:0] gate_timer,
    output wire [4:0] fee_rm,
    output wire       entry_open,
    output wire       exit_open,
    output wire       warn_amber,
    output wire       is_full,
    output wire       alarm_trig,
    output wire       standby_en,
    output wire [2:0] fsm_state
);

    wire vis_dec, vis_inc, vip_dec, vip_inc, fee_latch;
    wire vis_full, vip_full;

    bay_counter #(
        .MAX_VIS (MAX_VIS),
        .MAX_VIP (MAX_VIP)
    ) u_bay_counter (
        .clk_50m    (clk_50m),
        .rst_n      (rst_n),
        .tick_1hz   (tick_1hz),
        .standby_en (standby_en),
        .vis_dec    (vis_dec),
        .vis_inc    (vis_inc),
        .vip_dec    (vip_dec),
        .vip_inc    (vip_inc),
        .fee_latch  (fee_latch),
        .vis_bays   (vis_bays),
        .vip_bays   (vip_bays),
        .vis_full   (vis_full),
        .vip_full   (vip_full),
        .fee_rm     (fee_rm)
    );

    core_fsm #(
        .MAX_VIS      (MAX_VIS),
        .MAX_VIP      (MAX_VIP),
        .GATE_TIME    (GATE_TIME),
        .IDLE_TIMEOUT (IDLE_TIMEOUT)
    ) u_core_fsm (
        .clk_50m         (clk_50m),
        .rst_n           (rst_n),
        .tick_1hz        (tick_1hz),
        .entry_pulse     (entry_pulse),
        .exit_pulse      (exit_pulse),
        .alarm_clr_pulse (alarm_clr_pulse),
        .vip_sw          (vip_sw),
        .tailgate_pulse  (tailgate_pulse),
        .emerg_sw        (emerg_sw),
        .vis_bays        (vis_bays),
        .vip_bays        (vip_bays),
        .vis_full        (vis_full),
        .vip_full        (vip_full),
        .vis_dec         (vis_dec),
        .vis_inc         (vis_inc),
        .vip_dec         (vip_dec),
        .vip_inc         (vip_inc),
        .fee_latch       (fee_latch),
        .gate_timer      (gate_timer),
        .entry_open      (entry_open),
        .exit_open       (exit_open),
        .warn_amber      (warn_amber),
        .is_full         (is_full),
        .alarm_trig      (alarm_trig),
        .standby_en      (standby_en),
        .fsm_state       (fsm_state)
    );

endmodule