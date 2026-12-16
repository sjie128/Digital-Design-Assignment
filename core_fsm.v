`timescale 1ns / 1ps

module core_fsm #(
    parameter [3:0] MAX_VIS      = 4'd10,
    parameter [3:0] MAX_VIP      = 4'd5,
    parameter [3:0] GATE_TIME    = 4'd5,
    parameter [3:0] AMBER_THRESH = 4'd2,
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

    input  wire [3:0] vis_bays,
    input  wire [3:0] vip_bays,
    input  wire       vis_full,
    input  wire       vip_full,

    output wire       vis_dec,
    output wire       vis_inc,
    output wire       vip_dec,
    output wire       vip_inc,
    output wire       fee_latch,

    output reg  [3:0] gate_timer,
    output wire       entry_open,
    output wire       exit_open,
    output wire       warn_amber,
    output wire       is_full,
    output wire       alarm_trig,
    output wire       standby_en,
    output wire [2:0] fsm_state
);

    localparam [2:0] S_IDLE       = 3'd0,
                     S_ENTRY_OPEN = 3'd1,
                     S_EXIT_OPEN  = 3'd2,
                     S_FULL_LOCK  = 3'd3,
                     S_STANDBY    = 3'd4,
                     S_ALARM      = 3'd5,
                     S_EMERGENCY  = 3'd6;

    reg [2:0] state, next_state;
    reg [4:0] idle_cnt;

    wire all_full      = vis_full && vip_full;

    wire can_vis_enter = (!vip_sw) && (!vis_full);
    wire can_vip_enter = ( vip_sw) && (!vip_full);
    wire can_vis_exit  = (!vip_sw) && (vis_bays < MAX_VIS);
    wire can_vip_exit  = ( vip_sw) && (vip_bays < MAX_VIP);

    wire accept_state  = (state == S_IDLE) || (state == S_FULL_LOCK) || (state == S_STANDBY);
    wire valid_entry   = accept_state && !emerg_sw && entry_pulse && (can_vis_enter || can_vip_enter);
    wire valid_exit    = accept_state && !emerg_sw && exit_pulse  && (can_vis_exit  || can_vip_exit);
    wire tailgate_hit  = (state == S_ENTRY_OPEN) &&
                         (tailgate_pulse || (entry_pulse && (gate_timer <= AMBER_THRESH)));

    assign vis_dec   = valid_entry && can_vis_enter;
    assign vip_dec   = valid_entry && can_vip_enter;
    assign vis_inc   = valid_exit  && can_vis_exit;
    assign vip_inc   = valid_exit  && can_vip_exit;
    assign fee_latch = valid_exit;

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            gate_timer <= 4'd0;
            idle_cnt   <= 5'd0;
        end else begin
            state <= next_state;

            if (emerg_sw) begin
                gate_timer <= 4'd0;
                idle_cnt   <= 5'd0;
            end else if (valid_entry || valid_exit) begin
                gate_timer <= GATE_TIME;
                idle_cnt   <= 5'd0;
            end else if (state == S_ENTRY_OPEN || state == S_EXIT_OPEN) begin
                idle_cnt <= 5'd0;
                if (tick_1hz && (gate_timer > 4'd0))
                    gate_timer <= gate_timer - 4'd1;
            end else if (state == S_IDLE || state == S_FULL_LOCK) begin
                gate_timer <= 4'd0;
                if (entry_pulse || exit_pulse)
                    idle_cnt <= 5'd0;
                else if (tick_1hz && (idle_cnt < IDLE_TIMEOUT))
                    idle_cnt <= idle_cnt + 5'd1;
            end else begin
                gate_timer <= 4'd0;
                idle_cnt   <= 5'd0;
            end
        end
    end

    always @(*) begin
        next_state = state;

        if (emerg_sw) begin
            next_state = S_EMERGENCY;
        end else begin
            case (state)
                S_IDLE: begin
                    if (valid_entry)                   next_state = S_ENTRY_OPEN;
                    else if (valid_exit)               next_state = S_EXIT_OPEN;
                    else if (idle_cnt >= IDLE_TIMEOUT) next_state = S_STANDBY;
                end

                S_ENTRY_OPEN: begin
                    if (tailgate_hit)            next_state = S_ALARM;
                    else if (gate_timer == 4'd0) next_state = all_full ? S_FULL_LOCK : S_IDLE;
                end

                S_EXIT_OPEN: begin
                    if (gate_timer == 4'd0) next_state = all_full ? S_FULL_LOCK : S_IDLE;
                end

                S_FULL_LOCK: begin
                    if (valid_exit)                    next_state = S_EXIT_OPEN;
                    else if (idle_cnt >= IDLE_TIMEOUT) next_state = S_STANDBY;
                end

                S_STANDBY: begin
                    if (valid_entry)                    next_state = S_ENTRY_OPEN;
                    else if (valid_exit)                next_state = S_EXIT_OPEN;
                    else if (entry_pulse || exit_pulse) next_state = all_full ? S_FULL_LOCK : S_IDLE;
                end

                S_ALARM: begin
                    if (alarm_clr_pulse) next_state = all_full ? S_FULL_LOCK : S_IDLE;
                end

                S_EMERGENCY: begin
                    if (!emerg_sw) next_state = all_full ? S_FULL_LOCK : S_IDLE;
                end

                default: next_state = S_IDLE;
            endcase
        end
    end

    assign entry_open = (state == S_ENTRY_OPEN) || (state == S_EMERGENCY);
    assign exit_open  = (state == S_EXIT_OPEN)  || (state == S_EMERGENCY);
    assign warn_amber = ((state == S_ENTRY_OPEN) || (state == S_EXIT_OPEN)) &&
                        (gate_timer <= AMBER_THRESH) && (gate_timer > 4'd0);
    assign is_full    = all_full;
    assign alarm_trig = (state == S_ALARM) || (state == S_EMERGENCY);
    assign standby_en = (state == S_STANDBY);
    assign fsm_state  = state;

endmodule