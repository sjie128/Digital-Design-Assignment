`timescale 1ns / 1ps

module tb_top_carpark;

    reg         CLOCK_50 = 1'b0;
    reg  [3:0]  KEY      = 4'b1111; // Active-low push buttons
    reg  [9:0]  SW       = 10'd0;
    wire [9:0]  LEDR;
    wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire [35:0] GPIO_0;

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

    task press_key(input integer idx);
        begin
            KEY[idx] = 1'b0;
            repeat(8) @(posedge CLOCK_50);
            KEY[idx] = 1'b1;
            repeat(6) @(posedge CLOCK_50);
        end
    endtask

    integer i;
    initial begin
        $dumpfile("carpark_sim.vcd");
        $dumpvars(0, tb_top_carpark);

        // 1. Reset (KEY[0] active-low)
        KEY[0] = 1'b0; #100; KEY[0] = 1'b1; #100;

        // 2. Fill all 10 visitor bays -> enters S_FULL_LOCK
        for (i = 0; i < 10; i = i + 1) begin
            press_key(1);
            #1000;
        end

        // 3. Verify FULL_LOCK rejects 11th visitor
        press_key(1); #300;

        // 4. Verify VIP Priority (SW[0] = 1) enters while FULL
        SW[0] = 1'b1;
        press_key(1); #1000;
        SW[0] = 1'b0;

        // 5. Verify Exit (KEY[2]) frees bay & latches RM fee
        press_key(2); #1000;

        // 6. Verify Anti-Tailgating Alarm (Entry + SW[1]) & Clear (KEY[3])
        press_key(1); #150;
        SW[1] = 1'b1; #100; SW[1] = 1'b0; #300;
        press_key(3); #200;

        // 7. Verify Energy-Saving STANDBY (HEX blanks to 7'h7F) & Wake
        #3000;
        press_key(2); #1000;

        // 8. Verify Emergency Override (SW[9] = 1)
        SW[9] = 1'b1; #400; SW[9] = 1'b0; #200;

        $finish;
    end

endmodule