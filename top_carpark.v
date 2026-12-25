`timescale 1ns / 1ps
module top_carpark #(
    parameter SIM_MODE=0, // real board MUST use 0
    parameter SENSOR_ACTIVE_LOW=1, // verify actual selected sensor module polarity
    parameter BUZZER_ACTIVE=0,     // 0 passive 2 kHz carrier; 1 rated active buzzer
    parameter [19:0] ENTRY_CLOSE_US=20'd1000,
    parameter [19:0] ENTRY_OPEN_US =20'd2000,
    parameter [19:0] EXIT_CLOSE_US =20'd1000,
    parameter [19:0] EXIT_OPEN_US  =20'd2000,
    parameter [13:0] CLOSE_SETTLE_MS=14'd500
)(
    input wire CLOCK_50,
    input wire [3:0] KEY,
    input wire [9:0] SW,
    output wire [9:0] LEDR,
    output wire [6:0] HEX0,HEX1,HEX2,HEX3,HEX4,HEX5,
    inout wire [35:0] GPIO_0
);
    wire rst_n=KEY[0];
    wire tick_1hz,tick_1khz,entry_pulse,exit_pulse,alarm_clr_pulse,tailgate_pulse;
    wire [3:0] vis_bays,vip_bays,gate_timer,transaction_id;
    wire [47:0] fee_rm;
    wire entry_open,exit_open,warn_amber,is_full,alarm_trig,standby_en,fee_valid,denied,pending_valid;
    wire [2:0] fsm_state;

    // Synchronise switches; ticket class/ID are sampled when a request is accepted.
    reg [9:0] sw_meta, sw_sync;
    // SW8 is latched once after reset; changing mode during a transaction is forbidden.
    reg [2:0] start_cnt;
    reg physical_mode, mode_ready;
    reg [2:0] sensor_meta,sensor_sync,sensor_filtered;
    reg [2:0] sensor_count [0:2];
    integer k;
    wire [2:0] raw_sensors=GPIO_0[15:13];
    wire [2:0] blocked_sync=SENSOR_ACTIVE_LOW ? ~sensor_sync : sensor_sync;
    localparam [2:0] SENSOR_DB=(SIM_MODE==1)?3'd2:3'd5;
    always @(posedge CLOCK_50 or negedge rst_n) begin
        if (!rst_n) begin
            sw_meta<=0; sw_sync<=0;
            start_cnt<=0; physical_mode<=0; mode_ready<=0;
            sensor_meta<=SENSOR_ACTIVE_LOW?3'b111:3'b000;
            sensor_sync<=SENSOR_ACTIVE_LOW?3'b111:3'b000;
            sensor_filtered<=0;
            for(k=0;k<3;k=k+1) sensor_count[k]<=0;
        end else begin
            sw_meta<=SW; sw_sync<=sw_meta;
            if (!mode_ready) begin
                if (start_cnt==3'd4) begin physical_mode<=sw_sync[8]; mode_ready<=1; end
                else start_cnt<=start_cnt+1'b1;
            end
            sensor_meta<=raw_sensors; sensor_sync<=sensor_meta;
            if (tick_1khz) begin
                for(k=0;k<3;k=k+1) begin
                    if (!physical_mode) begin sensor_count[k]<=0; sensor_filtered[k]<=0; end
                    else if (blocked_sync[k]==sensor_filtered[k]) sensor_count[k]<=0;
                    else if (sensor_count[k]>=SENSOR_DB-1'b1) begin
                        sensor_filtered[k]<=blocked_sync[k]; sensor_count[k]<=0;
                    end else sensor_count[k]<=sensor_count[k]+1'b1;
                end
            end
        end
    end

    clk_input_cond #(.SIM_MODE(SIM_MODE)) u_clk_input (
        .clk_50m(CLOCK_50),.rst_n(rst_n),
        .key_entry_n(KEY[1]),.key_exit_n(KEY[2]),.key_clr_n(KEY[3]),.sw_tailgate(SW[1]),
        .tick_1hz(tick_1hz),.tick_1khz(tick_1khz),
        .entry_pulse(entry_pulse),.exit_pulse(exit_pulse),
        .alarm_clr_pulse(alarm_clr_pulse),.tailgate_pulse(tailgate_pulse)
    );
    carpark_core #(.MAX_VIS(4'd10),.MAX_VIP(4'd5),.GATE_TIME(4'd5),.IDLE_TIMEOUT(5'd15),.CLOSE_SETTLE_MS(CLOSE_SETTLE_MS)) u_core (
        .clk_50m(CLOCK_50),.rst_n(rst_n),.tick_1hz(tick_1hz),.tick_1khz(tick_1khz),
        .entry_pulse(entry_pulse & mode_ready),.exit_pulse(exit_pulse & mode_ready),
        .alarm_clr_pulse(alarm_clr_pulse),.vip_sw(sw_sync[0]),.tailgate_pulse(tailgate_pulse),
        .emerg_sw(sw_sync[9]),.selected_id(sw_sync[5:2]),.physical_mode(physical_mode),
        .s1(sensor_filtered[0]),.s2(sensor_filtered[1]),.s3(sensor_filtered[2]),
        .vis_bays(vis_bays),.vip_bays(vip_bays),.gate_timer(gate_timer),.fee_rm(fee_rm),
        .fee_valid(fee_valid),.entry_open(entry_open),.exit_open(exit_open),.warn_amber(warn_amber),
        .is_full(is_full),.alarm_trig(alarm_trig),.standby_en(standby_en),.fsm_state(fsm_state),
        .transaction_id(transaction_id),.denied(denied),.pending_valid(pending_valid)
    );
    display_driver u_display (
        .clk_50m(CLOCK_50),.rst_n(rst_n),.tick_1hz(tick_1hz),
        .vis_bays(vis_bays),.vip_bays(vip_bays),.gate_timer(gate_timer),.fee_rm(fee_rm),.fee_valid(fee_valid),
        .entry_open(entry_open),.exit_open(exit_open),.warn_amber(warn_amber),
        .is_full(is_full),.alarm_trig(alarm_trig),.standby_en(standby_en),.fsm_state(fsm_state),
        .transaction_id(transaction_id),
        .selected_id(sw_sync[5:2]),.preview_id(sw_sync[6]),.denied(denied),
        .LEDR(LEDR),.HEX0(HEX0),.HEX1(HEX1),.HEX2(HEX2),.HEX3(HEX3),.HEX4(HEX4),.HEX5(HEX5)
    );
    ext_actuators #(
        .SIM_MODE(SIM_MODE),.BUZZER_ACTIVE(BUZZER_ACTIVE),
        .ENTRY_CLOSE_CYCLES(SIM_MODE==1 ? 20'd2 : ENTRY_CLOSE_US*20'd50),
        .ENTRY_OPEN_CYCLES (SIM_MODE==1 ? 20'd4 : ENTRY_OPEN_US *20'd50),
        .EXIT_CLOSE_CYCLES (SIM_MODE==1 ? 20'd2 : EXIT_CLOSE_US *20'd50),
        .EXIT_OPEN_CYCLES  (SIM_MODE==1 ? 20'd4 : EXIT_OPEN_US  *20'd50)
    ) u_mods_io (
        .clk_50m(CLOCK_50),.rst_n(rst_n),.tick_1khz(tick_1khz),
        .entry_open(entry_open),.exit_open(exit_open),.alarm_trig(alarm_trig),
        .warn_amber(warn_amber),.emergency(sw_sync[9]),
        .servo_entry(GPIO_0[0]),.servo_exit(GPIO_0[1]),.buzzer_out(GPIO_0[2])
    );

    // Six external model LEDs; active HIGH through individual series resistors.
    // These indicate commanded gate positions, not measured servo angles.
    // Keep red closed-gate lamps visible in standby; onboard display still sleeps.
    assign GPIO_0[16] = rst_n && entry_open;   // entry green
    assign GPIO_0[17] = !rst_n || !entry_open;  // entry red
    assign GPIO_0[18] = rst_n && exit_open;    // exit green
    assign GPIO_0[19] = !rst_n || !exit_open;   // exit red
    assign GPIO_0[20] = rst_n && warn_amber;   // common amber closing warning
    assign GPIO_0[21] = rst_n && alarm_trig;   // red alarm/recovery indicator

    // Reserve AI pins without driving them. 13..15 are IR inputs.
    assign GPIO_0[15:3] = 13'bz;
    assign GPIO_0[35:22] = 14'bz;
endmodule
