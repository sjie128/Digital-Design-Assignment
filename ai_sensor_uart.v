`timescale 1ns / 1ps

module ai_sensor_uart #(
    parameter SIM_MODE = 0
)(
    input  wire       clk_50m,
    input  wire       rst_n,
    input  wire       active_en,     // High when at least one car is inside the lot
    output reg  [3:0] us_trig,       // GPIO_0[11,9,7,5] -> Ultrasonic TRIG[3:0]
    input  wire [3:0] us_echo,       // GPIO_0[12,10,8,6] <- Ultrasonic ECHO[3:0]
    output reg        uart_tx,       // GPIO_0[3] -> PC USB-TTL RX
    input  wire       uart_rx,       // GPIO_0[4] <- PC USB-TTL TX
    output reg        car_aligned,   // 1 = Centered ('A')
    output reg        misalign_warn  // 1 = Needs adjustment ('M')
);

    localparam integer CLKS_PER_BIT = (SIM_MODE == 1) ? 16   : 5208;      // 9600 baud @ 50 MHz
    localparam integer CM_CYCLES    = (SIM_MODE == 1) ? 4    : 2915;      // 58.3 us round-trip/cm
    localparam integer POLL_PERIOD  = (SIM_MODE == 1) ? 120  : 1_500_000; // 30 ms per sensor
    localparam integer TRIG_CYCLES  = (SIM_MODE == 1) ? 10   : 500;       // 10 us trigger pulse

    // =========================================================================
    // 1. Sequential 4-Sensor Ultrasonic Ranging (Division-Free BCD)
    // =========================================================================
    reg [1:0]  sens_idx;
    reg [20:0] poll_cnt;
    reg [11:0] cm_sub_cnt;
    reg [3:0]  echo_tens, echo_ones;
    reg        echo_prev;
    reg [7:0]  bcd_val [0:3]; // Packed {tens[3:0], ones[3:0]} for LF, LR, Right, Rear
    reg        send_packet;

    wire cur_echo = us_echo[sens_idx];

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            sens_idx    <= 2'd0;
            poll_cnt    <= 21'd0;
            us_trig     <= 4'b0000;
            cm_sub_cnt  <= 12'd0;
            echo_tens   <= 4'd0;
            echo_ones   <= 4'd0;
            echo_prev   <= 1'b0;
            send_packet <= 1'b0;
            bcd_val[0]  <= 8'h30;
            bcd_val[1]  <= 8'h30;
            bcd_val[2]  <= 8'h30;
            bcd_val[3]  <= 8'h22;
        end else begin
            echo_prev   <= cur_echo;
            send_packet <= 1'b0;

            if (poll_cnt < POLL_PERIOD) begin
                poll_cnt          <= poll_cnt + 21'd1;
                us_trig           <= 4'b0000;
                us_trig[sens_idx] <= (poll_cnt < TRIG_CYCLES);

                if (poll_cnt == 21'd0) begin
                    cm_sub_cnt <= 12'd0;
                    echo_tens  <= 4'd0;
                    echo_ones  <= 4'd0;
                end else if (cur_echo) begin
                    if (cm_sub_cnt >= (CM_CYCLES - 1)) begin
                        cm_sub_cnt <= 12'd0;
                        if (echo_ones == 4'd9) begin
                            if (echo_tens < 4'd9) begin
                                echo_ones <= 4'd0;
                                echo_tens <= echo_tens + 4'd1;
                            end
                        end else begin
                            echo_ones <= echo_ones + 4'd1;
                        end
                    end else begin
                        cm_sub_cnt <= cm_sub_cnt + 12'd1;
                    end
                end else if (echo_prev && !cur_echo) begin
                    bcd_val[sens_idx] <= {echo_tens, echo_ones};
                end
            end else begin
                poll_cnt <= 21'd0;
                if (sens_idx == 2'd3) begin
                    sens_idx    <= 2'd0;
                    send_packet <= active_en;
                end else begin
                    sens_idx <= sens_idx + 2'd1;
                end
            end
        end
    end

    // =========================================================================
    // 2. 14-Byte UART TX ("S,LF,LR,RI,RE\n") at 9600 Baud
    // =========================================================================
    reg [3:0]  tx_byte_idx;
    reg [3:0]  tx_bit_idx;
    reg [12:0] tx_clk_cnt;
    reg [9:0]  tx_frame;
    reg        tx_busy;
    reg [7:0]  tx_char;

    // Look ahead to the next byte index so tx_frame loads the exact next byte
    wire [3:0] next_byte_idx = tx_byte_idx + 4'd1;

    always @(*) begin
        case (next_byte_idx)
            4'd1:    tx_char = 8'h2C;                   // ','
            4'd2:    tx_char = 8'h30 + bcd_val[0][7:4]; // d_lf tens
            4'd3:    tx_char = 8'h30 + bcd_val[0][3:0]; // d_lf ones
            4'd4:    tx_char = 8'h2C;                   // ','
            4'd5:    tx_char = 8'h30 + bcd_val[1][7:4]; // d_lr tens
            4'd6:    tx_char = 8'h30 + bcd_val[1][3:0]; // d_lr ones
            4'd7:    tx_char = 8'h2C;                   // ','
            4'd8:    tx_char = 8'h30 + bcd_val[2][7:4]; // d_right tens
            4'd9:    tx_char = 8'h30 + bcd_val[2][3:0]; // d_right ones
            4'd10:   tx_char = 8'h2C;                   // ','
            4'd11:   tx_char = 8'h30 + bcd_val[3][7:4]; // d_rear tens
            4'd12:   tx_char = 8'h30 + bcd_val[3][3:0]; // d_rear ones
            default: tx_char = 8'h0A;                   // '\n' (when next_byte_idx == 13)
        endcase
    end

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            uart_tx     <= 1'b1;
            tx_busy     <= 1'b0;
            tx_byte_idx <= 4'd0;
            tx_bit_idx  <= 4'd0;
            tx_clk_cnt  <= 13'd0;
            tx_frame    <= 10'h3FF;
        end else if (!tx_busy) begin
            uart_tx <= 1'b1;
            if (send_packet) begin
                tx_busy     <= 1'b1;
                tx_byte_idx <= 4'd0;
                tx_bit_idx  <= 4'd0;
                tx_clk_cnt  <= 13'd0;
                tx_frame    <= {1'b1, 8'h53, 1'b0}; // Byte 0: Stop bit + 'S' + Start bit
            end
        end else begin
            uart_tx <= tx_frame[tx_bit_idx];
            if (tx_clk_cnt < CLKS_PER_BIT - 1) begin
                tx_clk_cnt <= tx_clk_cnt + 13'd1;
            end else begin
                tx_clk_cnt <= 13'd0;
                if (tx_bit_idx < 4'd9) begin
                    tx_bit_idx <= tx_bit_idx + 4'd1;
                end else if (tx_byte_idx < 4'd13) begin
                    tx_byte_idx <= next_byte_idx;
                    tx_bit_idx  <= 4'd0;
                    tx_frame    <= {1'b1, tx_char, 1'b0}; // Bytes 1..13: ',', digits, '\n'
                end else begin
                    tx_busy <= 1'b0;
                    uart_tx <= 1'b1;
                end
            end
        end
    end

    // =========================================================================
    // 3. UART RX Decoder ('A' = Aligned, 'M' = Misaligned)
    // =========================================================================
    reg [12:0] rx_cnt;
    reg [2:0]  rx_bit;
    reg [7:0]  rx_byte;
    reg [1:0]  rx_state, rx_sync;

    always @(posedge clk_50m or negedge rst_n) begin
        if (!rst_n) begin
            rx_state      <= 2'd0;
            rx_cnt        <= 13'd0;
            rx_bit        <= 3'd0;
            rx_byte       <= 8'd0;
            rx_sync       <= 2'b11;
            car_aligned   <= 1'b1;
            misalign_warn <= 1'b0;
        end else begin
            rx_sync <= {rx_sync[0], uart_rx};
            case (rx_state)
                2'd0: begin
                    rx_cnt <= 13'd0;
                    rx_bit <= 3'd0;
                    if (!rx_sync[1]) rx_state <= 2'd1;
                end
                2'd1: begin
                    if (rx_cnt == (CLKS_PER_BIT / 2) - 1) begin
                        rx_cnt   <= 13'd0;
                        rx_state <= (!rx_sync[1]) ? 2'd2 : 2'd0;
                    end else rx_cnt <= rx_cnt + 13'd1;
                end
                2'd2: begin
                    if (rx_cnt < CLKS_PER_BIT - 1) rx_cnt <= rx_cnt + 13'd1;
                    else begin
                        rx_cnt          <= 13'd0;
                        rx_byte[rx_bit] <= rx_sync[1];
                        if (rx_bit == 3'd7) rx_state <= 2'd3;
                        else rx_bit <= rx_bit + 3'd1;
                    end
                end
                2'd3: begin
                    if (rx_cnt < CLKS_PER_BIT - 1) rx_cnt <= rx_cnt + 13'd1;
                    else begin
                        if (rx_byte == 8'h41) begin      // ASCII 'A'
                            car_aligned   <= 1'b1;
                            misalign_warn <= 1'b0;
                        end else if (rx_byte == 8'h4D) begin // ASCII 'M'
                            car_aligned   <= 1'b0;
                            misalign_warn <= 1'b1;
                        end
                        rx_state <= 2'd0;
                    end
                end
            endcase
        end
    end

endmodule