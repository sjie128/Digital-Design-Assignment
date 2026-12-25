`timescale 1ns / 1ps
module ext_actuators #(
    parameter SIM_MODE=0,
    parameter [19:0] FRAME_CYCLES=(SIM_MODE==1)?20'd40:20'd1000000,
    parameter [19:0] CLOSE_CYCLES=(SIM_MODE==1)?20'd2:20'd50000,
    parameter [19:0] OPEN_CYCLES=(SIM_MODE==1)?20'd4:20'd100000,
    parameter [13:0] BUZZ_HALF_CYCLES=(SIM_MODE==1)?4:12500,
    parameter BUZZER_ACTIVE=0,
    parameter [19:0] ENTRY_CLOSE_CYCLES=CLOSE_CYCLES,
    parameter [19:0] ENTRY_OPEN_CYCLES=OPEN_CYCLES,
    parameter [19:0] EXIT_CLOSE_CYCLES=CLOSE_CYCLES,
    parameter [19:0] EXIT_OPEN_CYCLES=OPEN_CYCLES
)(
    input wire clk_50m, rst_n, tick_1khz,
    input wire entry_open, exit_open, alarm_trig, warn_amber, emergency,
    output wire servo_entry, servo_exit,
    output reg buzzer_out
);
    reg [19:0] pwm_cnt;
    reg entry_latched, exit_latched, frame_valid;
    reg [13:0] buzz_cnt;
    reg [9:0] pattern_ms;
    reg [1:0] last_mode;
    wire [1:0] mode=emergency ? 2'd3 : alarm_trig ? 2'd2 : warn_amber ? 2'd1 : 2'd0;
    wire sound_enable=(mode==3) || (mode==2 && pattern_ms<125) ||
                      (mode==1 && pattern_ms<200);

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            pwm_cnt<=0; entry_latched<=0; exit_latched<=0; frame_valid<=0;
            buzz_cnt<=0; buzzer_out<=0; pattern_ms<=0; last_mode<=0;
        end else begin
            // Apply new position only between complete PWM frames.
            if (!frame_valid || pwm_cnt==FRAME_CYCLES-1'b1) begin
                pwm_cnt<=0; entry_latched<=entry_open; exit_latched<=exit_open; frame_valid<=1;
            end else pwm_cnt<=pwm_cnt+1'b1;

            last_mode<=mode;
            if (mode!=last_mode) begin
                pattern_ms<=0; buzz_cnt<=0; buzzer_out<=0;
            end else begin
                if (tick_1khz) begin
                    if ((mode==1 && pattern_ms<999) || (mode==2 && pattern_ms<249))
                        pattern_ms<=pattern_ms+1'b1;
                    else pattern_ms<=0;
                end
                if (!sound_enable) begin buzz_cnt<=0; buzzer_out<=0; end
                else if (BUZZER_ACTIVE!=0) begin buzz_cnt<=0; buzzer_out<=1; end
                else if (buzz_cnt>=BUZZ_HALF_CYCLES-1'b1) begin
                    buzz_cnt<=0; buzzer_out<=!buzzer_out;
                end else buzz_cnt<=buzz_cnt+1'b1;
            end
        end
    end
    // Reset explicitly disables the pulses; actual positions require calibration.
    assign servo_entry=rst_n && frame_valid && pwm_cnt<(entry_latched?ENTRY_OPEN_CYCLES:ENTRY_CLOSE_CYCLES);
    assign servo_exit =rst_n && frame_valid && pwm_cnt<(exit_latched ?EXIT_OPEN_CYCLES:EXIT_CLOSE_CYCLES);
endmodule
