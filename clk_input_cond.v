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
    output wire entry_pulse,
    output wire exit_pulse,
    output wire alarm_clr_pulse,
    output wire tailgate_pulse
);

    localparam integer DIV_MAX = (SIM_MODE == 1) ? 4 : 49_999_999;
    localparam integer DB_MAX  = (SIM_MODE == 1) ? 2 : 999_999;

    reg [25:0] clk_cnt;

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            clk_cnt  <= 26'd0;
            tick_1hz <= 1'b0;
        end else if (clk_cnt >= DIV_MAX) begin
            clk_cnt  <= 26'd0;
            tick_1hz <= 1'b1;
        end else begin
            clk_cnt  <= clk_cnt + 26'd1;
            tick_1hz <= 1'b0;
        end
    end

    reg [1:0] sync_entry, sync_exit, sync_clr, sync_tail;
    reg [19:0] db_entry_cnt, db_exit_cnt, db_clr_cnt;
    reg entry_clean, exit_clean, clr_clean;
    reg entry_d, exit_d, clr_d, tail_d;

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            sync_entry   <= 2'b00;
            sync_exit    <= 2'b00;
            sync_clr     <= 2'b00;
            sync_tail    <= 2'b00;
            db_entry_cnt <= 20'd0;
            db_exit_cnt  <= 20'd0;
            db_clr_cnt   <= 20'd0;
            entry_clean  <= 1'b0;
            exit_clean   <= 1'b0;
            clr_clean    <= 1'b0;
            entry_d      <= 1'b0;
            exit_d       <= 1'b0;
            clr_d        <= 1'b0;
            tail_d       <= 1'b0;
        end else begin
            // Invert active-low keys to active-high internal signals
            sync_entry <= {sync_entry[0], ~key_entry_n};
            sync_exit  <= {sync_exit[0],  ~key_exit_n};
            sync_clr   <= {sync_clr[0],   ~key_clr_n};
            sync_tail  <= {sync_tail[0],   sw_tailgate};

            // Entry debouncer
            if (sync_entry[1] == entry_clean)
                db_entry_cnt <= 20'd0;
            else if (db_entry_cnt >= DB_MAX) begin
                entry_clean  <= sync_entry[1];
                db_entry_cnt <= 20'd0;
            end else
                db_entry_cnt <= db_entry_cnt + 20'd1;

            // Exit debouncer
            if (sync_exit[1] == exit_clean)
                db_exit_cnt <= 20'd0;
            else if (db_exit_cnt >= DB_MAX) begin
                exit_clean  <= sync_exit[1];
                db_exit_cnt <= 20'd0;
            end else
                db_exit_cnt <= db_exit_cnt + 20'd1;

            // Alarm clear debouncer
            if (sync_clr[1] == clr_clean)
                db_clr_cnt <= 20'd0;
            else if (db_clr_cnt >= DB_MAX) begin
                clr_clean  <= sync_clr[1];
                db_clr_cnt <= 20'd0;
            end else
                db_clr_cnt <= db_clr_cnt + 20'd1;

            // Edge-detection delay registers
            entry_d <= entry_clean;
            exit_d  <= exit_clean;
            clr_d   <= clr_clean;
            tail_d  <= sync_tail[1];
        end
    end

    // 1-cycle active-high rising-edge pulses
    assign entry_pulse     = entry_clean  & ~entry_d;
    assign exit_pulse      = exit_clean   & ~exit_d;
    assign alarm_clr_pulse = clr_clean    & ~clr_d;
    assign tailgate_pulse  = sync_tail[1] & ~tail_d;

endmodule