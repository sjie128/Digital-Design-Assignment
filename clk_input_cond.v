`timescale 1ns / 1ps

module clk_input_cond #(
    parameter SIM_MODE = 0
)(
    input  wire clk_50m,
    input  wire rst_n,
    input  wire key_entry_n,
    input  wire key_exit_n,
    input  wire key_clr_n,
    input  wire sw_tailgate,
    output reg  tick_1hz,
    output reg  tick_1khz,
    output wire entry_pulse,
    output wire exit_pulse,
    output wire alarm_clr_pulse,
    output wire tailgate_pulse
);

    localparam [15:0] KHZ_MAX = (SIM_MODE == 1) ? 1  : 49_999;
    // 1000 logical milliseconds per logical second, even in simulation.
    localparam [9:0] HZ_MAX  = 999;
    localparam [4:0]   DB_MS   = (SIM_MODE == 1) ? 5'd2 : 5'd20;

    reg [15:0] khz_cnt;
    reg [9:0]  hz_cnt;

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            khz_cnt   <= 16'd0;
            hz_cnt    <= 10'd0;
            tick_1khz <= 1'b0;
            tick_1hz  <= 1'b0;
        end else begin
            if (khz_cnt >= KHZ_MAX) begin
                khz_cnt   <= 16'd0;
                tick_1khz <= 1'b1;
                if (hz_cnt >= HZ_MAX) begin
                    hz_cnt   <= 10'd0;
                    tick_1hz <= 1'b1;
                end else begin
                    hz_cnt   <= hz_cnt + 10'd1;
                    tick_1hz <= 1'b0;
                end
            end else begin
                khz_cnt   <= khz_cnt + 16'd1;
                tick_1khz <= 1'b0;
                tick_1hz  <= 1'b0;
            end
        end
    end

    reg [1:0] sync_entry, sync_exit, sync_clr, sync_tail;
    reg [4:0] db_entry_cnt, db_exit_cnt, db_clr_cnt;
    reg       entry_clean, exit_clean, clr_clean;
    reg       entry_d, exit_d, clr_d, tail_d;

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            sync_entry   <= 2'b00;
            sync_exit    <= 2'b00;
            sync_clr     <= 2'b00;
            sync_tail    <= 2'b00;
            db_entry_cnt <= 5'd0;
            db_exit_cnt  <= 5'd0;
            db_clr_cnt   <= 5'd0;
            entry_clean  <= 1'b0;
            exit_clean   <= 1'b0;
            clr_clean    <= 1'b0;
            entry_d      <= 1'b0;
            exit_d       <= 1'b0;
            clr_d        <= 1'b0;
            tail_d       <= 1'b0;
        end else begin
            sync_entry <= {sync_entry[0], ~key_entry_n};
            sync_exit  <= {sync_exit[0],  ~key_exit_n};
            sync_clr   <= {sync_clr[0],   ~key_clr_n};
            sync_tail  <= {sync_tail[0],   sw_tailgate};

            if (tick_1khz) begin
                if (sync_entry[1] == entry_clean)
                    db_entry_cnt <= 5'd0;
                else if (db_entry_cnt >= DB_MS - 1) begin
                    entry_clean  <= sync_entry[1];
                    db_entry_cnt <= 5'd0;
                end else
                    db_entry_cnt <= db_entry_cnt + 5'd1;

                if (sync_exit[1] == exit_clean)
                    db_exit_cnt <= 5'd0;
                else if (db_exit_cnt >= DB_MS - 1) begin
                    exit_clean  <= sync_exit[1];
                    db_exit_cnt <= 5'd0;
                end else
                    db_exit_cnt <= db_exit_cnt + 5'd1;

                if (sync_clr[1] == clr_clean)
                    db_clr_cnt <= 5'd0;
                else if (db_clr_cnt >= DB_MS - 1) begin
                    clr_clean  <= sync_clr[1];
                    db_clr_cnt <= 5'd0;
                end else
                    db_clr_cnt <= db_clr_cnt + 5'd1;
            end

            entry_d <= entry_clean;
            exit_d  <= exit_clean;
            clr_d   <= clr_clean;
            tail_d  <= sync_tail[1];
        end
    end

    assign entry_pulse     = entry_clean  & ~entry_d;
    assign exit_pulse      = exit_clean   & ~exit_d;
    assign alarm_clr_pulse = clr_clean    & ~clr_d;
    assign tailgate_pulse  = sync_tail[1] & ~tail_d;

endmodule
