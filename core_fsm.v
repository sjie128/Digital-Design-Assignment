`timescale 1ns / 1ps
// Single gate FSM, one opposite-lane pending request, passage verification.
module core_fsm #(
    parameter [3:0] GATE_TIME = 4'd5,
    parameter [3:0] AMBER_THRESH = 4'd2,
    parameter [4:0] IDLE_TIMEOUT = 5'd15,
    parameter [13:0] CLOSE_SETTLE_MS = 14'd500
)(
    input wire clk_50m, rst_n, tick_1khz, tick_1hz,
    input wire entry_pulse, exit_pulse, alarm_clr_pulse,
    input wire vip_sw, tailgate_pulse, emerg_sw,
    input wire [3:0] selected_id,
    input wire physical_mode,
    input wire s1, s2, s3, // conditioned 1 = occupied
    input wire [3:0] vis_bays, vip_bays, free_id,
    input wire [15:0] used_ids,
    input wire [47:0] now_ms,
    output wire request_vip,
    output reg [3:0] transaction_id,
    output reg [47:0] exit_request_ms,
    output reg entry_commit, exit_commit, fee_quote, fee_clear,
    output wire [3:0] gate_timer,
    output wire entry_open, exit_open, warn_amber, is_full,
    output wire alarm_trig, standby_en,
    output wire [2:0] fsm_state,
    output wire denied,
    output reg pending_valid
);
    localparam [2:0] S_IDLE=0, S_ENTRY=1, S_EXIT=2, S_FULL=3,
                     S_STANDBY=4, S_ALARM=5, S_EMERGENCY=6, S_RECOVERY=7;
    localparam [2:0] P_WAIT=0, P_FIRST=1, P_BOTH=2, P_SECOND=3, P_DONE=4;
    localparam [13:0] GATE_MS = GATE_TIME*1000;
    localparam [13:0] WARN_MS = AMBER_THRESH*1000;
    localparam [14:0] IDLE_MS = IDLE_TIMEOUT*1000;
    localparam [13:0] SETTLE_MS = CLOSE_SETTLE_MS;
    reg [2:0] state, passage;
    reg [13:0] remaining_ms, settle_ms;
    reg [14:0] idle_ms;
    reg [10:0] deny_ms;
    reg closing, confirmed, exit_seen;
    reg pending_exit, pending_vip;
    reg [3:0] pending_id;
    reg [47:0] pending_ms;
    reg alarm_exit, reconcile_required, recovery_closing;
    wire accept_state = state==S_IDLE || state==S_FULL || state==S_STANDBY;
    wire valid_selected = selected_id!=4'd15 && used_ids[selected_id];
    wire entry_clear = !physical_mode || (!s1 && !s2);
    wire exit_clear = !physical_mode || !s3;
    wire all_clear = entry_clear && exit_clear;
    wire alarm_clear_zone = alarm_exit ? exit_clear : entry_clear;
    wire want_exit = pending_valid ? pending_exit : (exit_pulse && valid_selected);
    wire want_entry = pending_valid ? !pending_exit : entry_pulse;
    wire [3:0] wanted_exit_id = pending_valid ? pending_id : selected_id;
    wire [47:0] wanted_exit_ms = pending_valid ? pending_ms : now_ms;
    wire valid_wanted_exit = wanted_exit_id!=4'd15 && used_ids[wanted_exit_id];
    assign request_vip = pending_valid && !pending_exit && accept_state ? pending_vip : vip_sw;
    assign is_full = vis_bays==0 && vip_bays==0;
    assign fsm_state = state;
    assign standby_en = state==S_STANDBY;
    assign denied = deny_ms!=0;
    wire [13:0] remaining_sec = (remaining_ms+14'd999)/14'd1000;
    assign gate_timer = remaining_sec[3:0];
    // Obstruction sensor overrides a close command while in a closing phase.
    // This is model logic, not physical servo position feedback.
    assign entry_open = emerg_sw || state==S_EMERGENCY ||
        (state==S_ENTRY && (!closing || !entry_clear)) ||
        (state==S_ALARM && !alarm_exit && !entry_clear) ||
        (state==S_RECOVERY && (!recovery_closing || !all_clear));
    assign exit_open = emerg_sw || state==S_EMERGENCY ||
        (state==S_EXIT && (!closing || !exit_clear)) ||
        (state==S_ALARM && alarm_exit && !exit_clear) ||
        (state==S_RECOVERY && (!recovery_closing || !all_clear));
    assign warn_amber = (state==S_ENTRY || state==S_EXIT) &&
                        !closing && remaining_ms<=WARN_MS;
    assign alarm_trig = emerg_sw || state==S_EMERGENCY || state==S_ALARM || state==S_RECOVERY;

    // A task is just a shared nonblocking assignment template, not a software thread.
    task start_operation;
        input is_exit;
        input [3:0] id;
        input [47:0] request_time;
        begin
            state <= is_exit ? S_EXIT : S_ENTRY;
            transaction_id <= id;
            exit_request_ms <= request_time;
            remaining_ms <= GATE_MS;
            settle_ms <= 0;
            idle_ms <= 0;
            deny_ms <= 0;
            closing <= 0;
            confirmed <= 0;
            passage <= P_WAIT;
            exit_seen <= 0;
            if (is_exit) fee_quote <= 1;
        end
    endtask
    task raise_alarm;
        input exit_lane;
        input uncertain;
        begin
            state <= S_ALARM;
            alarm_exit <= exit_lane;
            reconcile_required <= uncertain;
            pending_valid <= 0;
            remaining_ms <= 0;
            settle_ms <= 0;
            closing <= 0;
            fee_clear <= 1;
        end
    endtask

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; passage <= P_WAIT;
            remaining_ms <= 0; settle_ms <= 0; idle_ms <= 0; deny_ms <= 0;
            closing <= 0; confirmed <= 0; exit_seen <= 0;
            pending_valid <= 0; pending_exit <= 0; pending_vip <= 0;
            pending_id <= 15; pending_ms <= 0;
            transaction_id <= 15; exit_request_ms <= 0;
            entry_commit <= 0; exit_commit <= 0; fee_quote <= 0; fee_clear <= 0;
            alarm_exit <= 0; reconcile_required <= 0; recovery_closing <= 0;
        end else begin
            entry_commit <= 0; exit_commit <= 0; fee_quote <= 0; fee_clear <= 0;
            if (tick_1khz && deny_ms!=0) deny_ms <= deny_ms-1'b1;

            if (emerg_sw) begin
                state <= S_EMERGENCY;
                pending_valid <= 0;
                remaining_ms <= 0; idle_ms <= 0; settle_ms <= 0;
                closing <= 0; recovery_closing <= 0;
                reconcile_required <= 1;
                fee_clear <= 1;
            end else if (state==S_EMERGENCY) begin
                // Never auto-resume after emergency. Preserve every committed ID.
                state <= S_RECOVERY;
                recovery_closing <= 0; settle_ms <= 0;
                fee_clear <= 1;
            end else if (state==S_RECOVERY) begin
                // KEY3 is operator confirmation that the ledger matches real cars.
                // If not, reconcile physically or reset ONLY after verifying empty.
                if (!recovery_closing) begin
                    if (alarm_clr_pulse && all_clear) begin
                        recovery_closing <= 1;
                        settle_ms <= SETTLE_MS;
                    end else if (exit_pulse && all_clear) begin
                        // In recovery ONLY: operator verifies this ticket holder
                        // departed during emergency, then removes that ID without
                        // billing or an ordinary gate transaction.
                        if (valid_selected) begin
                            transaction_id <= selected_id;
                            exit_commit <= 1;
                            fee_clear <= 1;
                        end else deny_ms <= 1000;
                    end
                end else if (!all_clear) begin
                    // Reopen, require a fresh clearance confirmation.
                    recovery_closing <= 0; settle_ms <= 0;
                end else if (tick_1khz) begin
                    if (settle_ms>1) settle_ms <= settle_ms-1'b1;
                    else begin
                        state <= is_full ? S_FULL : S_IDLE;
                        recovery_closing <= 0; reconcile_required <= 0;
                        settle_ms <= 0; idle_ms <= 0; transaction_id <= 15;
                    end
                end
            end else if (state==S_ALARM) begin
                // Close command only after the affected gate's detection zone clears.
                if (!alarm_clear_zone) settle_ms <= 0;
                else if (tick_1khz && settle_ms<SETTLE_MS)
                    settle_ms <= settle_ms+1'b1;
                if (alarm_clr_pulse && alarm_clear_zone && settle_ms>=SETTLE_MS) begin
                    state <= reconcile_required ? S_RECOVERY : (is_full ? S_FULL : S_IDLE);
                    recovery_closing <= 0; settle_ms <= 0; idle_ms <= 0;
                    transaction_id <= 15;
                end
            end else if (accept_state) begin
                // One arbiter. Exit wins simultaneous valid direct requests.
                // When consuming pending request, do not silently overwrite it.
                if (pending_valid || entry_pulse || exit_pulse) begin
                    idle_ms <= 0;
                    if (pending_valid) pending_valid <= 0;
                    if (want_exit && valid_wanted_exit) begin
                        start_operation(1'b1,wanted_exit_id,wanted_exit_ms);
                        if (entry_pulse) begin
                            pending_valid <= 1; pending_exit <= 0; pending_vip <= vip_sw;
                        end
                    end else if (want_entry && free_id!=15) begin
                        start_operation(1'b0,free_id,now_ms);
                        // May queue a NEW opposite request when consuming pending entry.
                        if (pending_valid && exit_pulse && valid_selected) begin
                            pending_valid <= 1; pending_exit <= 1;
                            pending_id <= selected_id; pending_ms <= now_ms;
                        end
                    end else begin
                        state <= is_full ? S_FULL : S_IDLE;
                        deny_ms <= 1000;
                    end
                end else if (alarm_clr_pulse) begin
                    idle_ms <= 0; state <= is_full ? S_FULL : S_IDLE;
                end else if (state!=S_STANDBY && tick_1khz) begin
                    if (idle_ms>=IDLE_MS-1'b1) state <= S_STANDBY;
                    else begin
                        idle_ms <= idle_ms+1'b1;
                        state <= is_full ? S_FULL : S_IDLE;
                    end
                end
            end else if (state==S_ENTRY || state==S_EXIT) begin
                idle_ms <= 0;
                // One pending opposite-lane request. No queue for repeated same-lane keys.
                if (!pending_valid) begin
                    if (state==S_ENTRY && exit_pulse && valid_selected) begin
                        pending_valid <= 1; pending_exit <= 1;
                        pending_id <= selected_id; pending_ms <= now_ms;
                    end else if (state==S_EXIT && entry_pulse) begin
                        pending_valid <= 1; pending_exit <= 0; pending_vip <= vip_sw;
                    end
                end
                if (tick_1khz && remaining_ms!=0) remaining_ms <= remaining_ms-1'b1;

                // Track one directional entrance passage. Reversals before
                // completing the sequence undo intermediate stages.
                if (state==S_ENTRY && physical_mode && !confirmed) begin
                    case (passage)
                        P_WAIT: if (s1 && !s2) passage <= P_FIRST;
                        P_FIRST: if (s1 && s2) passage <= P_BOTH;
                                 else if (!s1 && !s2) passage <= P_WAIT;
                        P_BOTH: if (!s1 && s2) passage <= P_SECOND;
                                else if (s1 && !s2) passage <= P_FIRST;
                        P_SECOND: if (!s1 && !s2) begin
                                      passage <= P_DONE; confirmed <= 1; entry_commit <= 1;
                                  end else if (s1 && s2) passage <= P_BOTH;
                        default: ;
                    endcase
                end
                if (state==S_EXIT && physical_mode && !confirmed) begin
                    if (s3) exit_seen <= 1;
                    else if (exit_seen) begin
                        confirmed <= 1; exit_commit <= 1;
                    end
                end

                // Ambiguous ordering or a second crossing: stop normal transactions.
                // A manual SW1 alarm remains available for board-only testing.
                if (state==S_ENTRY && (tailgate_pulse ||
                    (physical_mode && ((confirmed && (s1||s2)) ||
                       (!confirmed && ((passage==P_WAIT && s2) ||
                                      (passage==P_FIRST && !s1 && s2) ||
                                      (passage==P_BOTH && !s1 && !s2) ||
                                      (passage==P_SECOND && s1 && !s2))))))) begin
                    raise_alarm(1'b0,physical_mode && (s1||s2||confirmed||passage!=P_WAIT));
                end else if (state==S_EXIT && physical_mode && confirmed && s3) begin
                    raise_alarm(1'b1,1'b1);
                end else if (closing) begin
                    if (state==S_ENTRY ? !entry_clear : !exit_clear) begin
                        closing <= 0; settle_ms <= 0;
                    end else if (tick_1khz) begin
                        if (settle_ms>1) settle_ms <= settle_ms-1'b1;
                        else begin
                            closing <= 0; settle_ms <= 0;
                            state <= is_full ? S_FULL : S_IDLE;
                            transaction_id <= 15;
                            if (state==S_EXIT) fee_clear <= 1;
                        end
                    end
                end else if (remaining_ms==0 && (state==S_ENTRY ? entry_clear : exit_clear)) begin
                    // In board-only mode, expiry simulates the authorised passage.
                    // In physical mode an incomplete cycle is cancelled, not counted.
                    if (!physical_mode && !confirmed) begin
                        confirmed <= 1;
                        if (state==S_ENTRY) entry_commit <= 1;
                        else exit_commit <= 1;
                    end
                    closing <= 1; settle_ms <= SETTLE_MS;
                end
            end else begin
                state <= S_IDLE; pending_valid <= 0; idle_ms <= 0;
            end
        end
    end
endmodule
