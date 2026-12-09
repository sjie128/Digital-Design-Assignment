module ext_actuators (
    input  wire clk_50m,
    input  wire rst_n,
    input  wire entry_open,
    input  wire exit_open,
    input  wire alarm_trig,
    input  wire warn_amber,
    output wire servo_entry,
    output wire servo_exit,
    output reg  buzzer_out
);

    localparam [19:0] PWM_PERIOD  = 20'd999_999;
    localparam [19:0] PULSE_CLOSE = 20'd50_000;  // 1.0 ms (0 deg)
    localparam [19:0] PULSE_OPEN  = 20'd100_000; // 2.0 ms (90 deg)

    reg [19:0] pwm_cnt;
    reg [13:0] buzz_cnt;

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            pwm_cnt    <= 20'd0;
            buzz_cnt   <= 14'd0;
            buzzer_out <= 1'b0;
        end else begin
            pwm_cnt <= (pwm_cnt >= PWM_PERIOD) ? 20'd0 : (pwm_cnt + 20'd1);

            // ~2 kHz acoustic alert tone during alarm or final 2s amber warning
            if (alarm_trig || warn_amber) begin
                if (buzz_cnt >= 14'd12_499) begin
                    buzz_cnt   <= 14'd0;
                    buzzer_out <= ~buzzer_out;
                end else begin
                    buzz_cnt <= buzz_cnt + 14'd1;
                end
            end else begin
                buzz_cnt   <= 14'd0;
                buzzer_out <= 1'b0;
            end
        end
    end

    assign servo_entry = (pwm_cnt < (entry_open ? PULSE_OPEN : PULSE_CLOSE));
    assign servo_exit  = (pwm_cnt < (exit_open  ? PULSE_OPEN : PULSE_CLOSE));

endmodule