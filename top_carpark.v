`timescale 1ns / 1ps

module top_carpark #(
    parameter SIM_MODE = 0 // 0 = 50 MHz DE1-SoC Board, 1 = Fast Simulation
)(
    input  wire        CLOCK_50,
    input  wire [3:0]  KEY,
    input  wire [9:0]  SW,
    output wire [9:0]  LEDR,
    output wire [6:0]  HEX0,
    output wire [6:0]  HEX1,
    output wire [6:0]  HEX2,
    output wire [6:0]  HEX3,
    output wire [6:0]  HEX4,
    output wire [6:0]  HEX5,
    inout  wire [35:0] GPIO_0
);

    wire       rst_n = KEY[0];
    wire       tick_1hz;
    wire       entry_pulse;
    wire       exit_pulse;
    wire       alarm_clr_pulse;
    wire       tailgate_pulse;

    wire [3:0] vis_bays;
    wire [3:0] vip_bays;
    wire [3:0] gate_timer;
    wire [4:0] fee_rm;
    wire       entry_open;
    wire       exit_open;
    wire       warn_amber;
    wire       is_full;
    wire       alarm_trig;
    wire       standby_en;
    wire [2:0] fsm_state;

    wire       car_aligned;
    wire       misalign_warn;

    clk_input_cond #(
        .SIM_MODE (SIM_MODE)
    ) u_clk_input (
        .clk_50m         (CLOCK_50),
        .rst_n           (rst_n),
        .key_entry_n     (KEY[1]),
        .key_exit_n      (KEY[2]),
        .key_clr_n       (KEY[3]),
        .sw_tailgate     (SW[1]),
        .tick_1hz        (tick_1hz),
        .entry_pulse     (entry_pulse),
        .exit_pulse      (exit_pulse),
        .alarm_clr_pulse (alarm_clr_pulse),
        .tailgate_pulse  (tailgate_pulse)
    );

    carpark_core #(
        .MAX_VIS      (4'd10),
        .MAX_VIP      (4'd5),
        .GATE_TIME    (4'd5),
        .IDLE_TIMEOUT (5'd15)
    ) u_core (
        .clk_50m         (CLOCK_50),
        .rst_n           (rst_n),
        .tick_1hz        (tick_1hz),
        .entry_pulse     (entry_pulse),
        .exit_pulse      (exit_pulse),
        .alarm_clr_pulse (alarm_clr_pulse),
        .vip_sw          (SW[0]),
        .tailgate_pulse  (tailgate_pulse),
        .emerg_sw        (SW[9]),
        .vis_bays        (vis_bays),
        .vip_bays        (vip_bays),
        .gate_timer      (gate_timer),
        .fee_rm          (fee_rm),
        .entry_open      (entry_open),
        .exit_open       (exit_open),
        .warn_amber      (warn_amber),
        .is_full         (is_full),
        .alarm_trig      (alarm_trig),
        .standby_en      (standby_en),
        .fsm_state       (fsm_state)
    );

    display_driver u_display (
        .clk_50m       (CLOCK_50),
        .rst_n         (rst_n),
        .tick_1hz      (tick_1hz),
        .vis_bays      (vis_bays),
        .vip_bays      (vip_bays),
        .gate_timer    (gate_timer),
        .fee_rm        (fee_rm),
        .entry_open    (entry_open),
        .exit_open     (exit_open),
        .warn_amber    (warn_amber),
        .is_full       (is_full),
        .alarm_trig    (alarm_trig),
        .standby_en    (standby_en),
        .fsm_state     (fsm_state),
        .misalign_warn (misalign_warn),
        .LEDR          (LEDR),
        .HEX0          (HEX0),
        .HEX1          (HEX1),
        .HEX2          (HEX2),
        .HEX3          (HEX3),
        .HEX4          (HEX4),
        .HEX5          (HEX5)
    );

    ext_actuators u_mods_io (
        .clk_50m     (CLOCK_50),
        .rst_n       (rst_n),
        .entry_open  (entry_open),
        .exit_open   (exit_open),
        .alarm_trig  (alarm_trig),
        .warn_amber  (warn_amber),
        .servo_entry (GPIO_0[0]),
        .servo_exit  (GPIO_0[1]),
        .buzzer_out  (GPIO_0[2])
    );

    // 4-Ultrasonic Sensor Polling + 9600-Baud UART Link to Python AI
    ai_sensor_uart #(
        .SIM_MODE (SIM_MODE)
    ) u_ai_link (
        .clk_50m       (CLOCK_50),
        .rst_n         (rst_n),
        .active_en     ((vis_bays < 4'd10) || (vip_bays < 4'd5)),
        .us_trig       ({GPIO_0[11], GPIO_0[9], GPIO_0[7], GPIO_0[5]}),
        .us_echo       ({GPIO_0[12], GPIO_0[10], GPIO_0[8], GPIO_0[6]}),
        .uart_tx       (GPIO_0[3]),
        .uart_rx       (GPIO_0[4]),
        .car_aligned   (car_aligned),
        .misalign_warn (misalign_warn)
    );

    assign GPIO_0[35:13] = 23'bz;

endmodule