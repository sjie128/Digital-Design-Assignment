`timescale 1ns / 1ps

module tb_top_carpark;

    reg         CLOCK_50   = 1'b0;
    reg  [3:0]  KEY        = 4'b1111;
    reg  [9:0]  SW         = 10'd0;
    wire [9:0]  LEDR;
    wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire [35:0] GPIO_0;

    // External testbench drivers for GPIO_0 input pins (UART RX & Ultrasonic Echo)
    reg         tb_uart_rx = 1'b1;
    reg  [3:0]  tb_us_echo = 4'b0000;

    assign GPIO_0[4]  = tb_uart_rx;
    assign GPIO_0[6]  = tb_us_echo[0];
    assign GPIO_0[8]  = tb_us_echo[1];
    assign GPIO_0[10] = tb_us_echo[2];
    assign GPIO_0[12] = tb_us_echo[3];

    top_carpark #(
        .SIM_MODE (1)
    ) dut (
        .CLOCK_50 (CLOCK_50),
        .KEY      (KEY),
        .SW       (SW),
        .LEDR     (LEDR),
        .HEX0     (HEX0), .HEX1 (HEX1), .HEX2 (HEX2),
        .HEX3     (HEX3), .HEX4 (HEX4), .HEX5 (HEX5),
        .GPIO_0   (GPIO_0)
    );

    always #10 CLOCK_50 = ~CLOCK_50; // 50 MHz (20 ns period)

    // UART TX Monitor: decodes bytes transmitted by FPGA on GPIO_0[3] (16 clks/bit in SIM_MODE=1)
    reg [7:0] mon_byte;
    integer   mon_bit;
    initial begin
        @(posedge KEY[0]);
        forever begin
            @(negedge GPIO_0[3]); // Wait for start bit
            repeat(8) @(posedge CLOCK_50); // Sample mid-start bit
            if (GPIO_0[3] == 1'b0) begin
                for (mon_bit = 0; mon_bit < 8; mon_bit = mon_bit + 1) begin
                    repeat(16) @(posedge CLOCK_50);
                    mon_byte[mon_bit] = GPIO_0[3];
                end
                repeat(16) @(posedge CLOCK_50); // Stop bit
                if (mon_byte == 8'h53)
                    $write("[UART TX Packet]: S");
                else if (mon_byte == 8'h0A)
                    $display("<LF>");
                else
                    $write("%c", mon_byte);
            end
        end
    end

    task press_key(input integer idx);
        begin
            KEY[idx] = 1'b0;
            repeat(8) @(posedge CLOCK_50);
            KEY[idx] = 1'b1;
            repeat(6) @(posedge CLOCK_50);
        end
    endtask

    // Simulates Python AI sending 1 byte ('M' or 'A') over UART at SIM_MODE speed
    task send_uart_byte(input [7:0] data);
        integer b;
        begin
            tb_uart_rx = 1'b0; // Start bit
            repeat(16) @(posedge CLOCK_50);
            for (b = 0; b < 8; b = b + 1) begin
                tb_uart_rx = data[b];
                repeat(16) @(posedge CLOCK_50);
            end
            tb_uart_rx = 1'b1; // Stop bit
            repeat(16) @(posedge CLOCK_50);
        end
    endtask

    integer i;
    initial begin
        $dumpfile("carpark_sim.vcd");
        $dumpvars(0, tb_top_carpark);

        // 1. System Reset (KEY[0] active-low -> vis_bays = 10, vip_bays = 5)
        KEY[0] = 1'b0; #100; KEY[0] = 1'b1; #100;

        // 2. Fill all 10 Visitor bays (vis_bays: 10 -> 0)
        for (i = 0; i < 10; i = i + 1) begin
            press_key(1);
            #1000;
        end

        // 3. Verify 11th Visitor is rejected while VIP bays still have space
        press_key(1); #300;

        // 4. Fill all 5 VIP bays (SW[0] = 1 -> vip_bays: 5 -> 0 -> displays "FULL")
        SW[0] = 1'b1;
        for (i = 0; i < 5; i = i + 1) begin
            press_key(1);
            #1000;
        end

        // 5. Verify S_FULL_LOCK blocks both VIP and Visitor entries
        press_key(1); #300;
        SW[0] = 1'b0;
        press_key(1); #300;

        // 6. Verify Exit (KEY[2]) frees 1 bay, clears "FULL", and latches fee
        press_key(2); #1000;

        // 7. Verify Python AI UART feedback: 'M' (Misaligned) -> 'A' (Aligned)
        send_uart_byte(8'h4D); #400; // 'M' asserts misalign_warn
        send_uart_byte(8'h41); #400; // 'A' clears misalign_warn

        // 8. Verify Anti-Tailgating Alarm (Entry + SW[1]) & Clear (KEY[3])
        press_key(1); #150;
        SW[1] = 1'b1; #100; SW[1] = 1'b0; #300;
        press_key(3); #200;

        // 9. Verify Energy-Saving STANDBY (HEX blanks) & Wake
        #3000;
        press_key(2); #1000;

        // 10. Verify Emergency Override (SW[9] = 1)
        SW[9] = 1'b1; #400; SW[9] = 1'b0; #200;

        $finish;
    end

endmodule