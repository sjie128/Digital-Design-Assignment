module bay_counter #(
    parameter [3:0] MAX_VIS      = 4'd10,
    parameter [3:0] MAX_VIP      = 4'd5,
    parameter [3:0] FEE_STEP_SEC = 4'd10,
    parameter [4:0] BASE_FEE_RM  = 5'd2,
    parameter [4:0] MAX_FEE_RM   = 5'd15
)(
    input  wire       clk_50m,
    input  wire       rst_n,
    input  wire       tick_1hz,
    input  wire       standby_en,
    input  wire       vis_dec,
    input  wire       vis_inc,
    input  wire       vip_dec,
    input  wire       vip_inc,
    input  wire       fee_latch,

    output reg  [3:0] vis_bays,
    output reg  [3:0] vip_bays,
    output wire       vis_full,
    output wire       vip_full,
    output reg  [4:0] fee_rm
);

    reg [3:0] sec_sub_cnt;
    reg [4:0] acc_fee_rm;

    wire any_car_inside = (vis_bays < MAX_VIS) || (vip_bays < MAX_VIP);

    assign vis_full = (vis_bays == 4'd0);
    assign vip_full = (vip_bays == 4'd0);

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            vis_bays    <= MAX_VIS;
            vip_bays    <= MAX_VIP;
            sec_sub_cnt <= 4'd0;
            acc_fee_rm  <= BASE_FEE_RM;
            fee_rm      <= 5'd0;
        end else begin
            // Visitor bay counter with underflow/overflow protection
            if (vis_dec && (vis_bays > 4'd0))
                vis_bays <= vis_bays - 4'd1;
            else if (vis_inc && (vis_bays < MAX_VIS))
                vis_bays <= vis_bays + 4'd1;

            // VIP bay counter with underflow/overflow protection
            if (vip_dec && (vip_bays > 4'd0))
                vip_bays <= vip_bays - 4'd1;
            else if (vip_inc && (vip_bays < MAX_VIP))
                vip_bays <= vip_bays + 4'd1;

            // Division-free fee timer (clock-enable gated during STANDBY)
            if (!any_car_inside) begin
                sec_sub_cnt <= 4'd0;
                acc_fee_rm  <= BASE_FEE_RM;
            end else if (tick_1hz && !standby_en) begin
                if (sec_sub_cnt >= (FEE_STEP_SEC - 4'd1)) begin
                    sec_sub_cnt <= 4'd0;
                    if (acc_fee_rm < MAX_FEE_RM)
                        acc_fee_rm <= acc_fee_rm + 5'd1;
                end else begin
                    sec_sub_cnt <= sec_sub_cnt + 4'd1;
                end
            end

            if (fee_latch)
                fee_rm <= acc_fee_rm;
        end
    end

endmodule