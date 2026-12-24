`timescale 1ns / 1ps
// Simulation only; select top_carpark for FPGA compilation.
// Simulation command: verilator --binary --timing --top-module tb_top_carpark
module tb_top_carpark;
    reg CLOCK_50=0;
    reg [3:0] KEY=4'b1111;
    reg [9:0] SW=0;
    wire [9:0] LEDR;
    wire [6:0] HEX0,HEX1,HEX2,HEX3,HEX4,HEX5;
    wire [35:0] GPIO_0;
    reg uart_rx=1;
    reg [3:0] echo=0;
    reg [2:0] blocked=0;
    assign GPIO_0[4]=uart_rx;
    assign GPIO_0[6]=echo[0];
    assign GPIO_0[8]=echo[1];
    assign GPIO_0[10]=echo[2];
    assign GPIO_0[12]=echo[3];
    assign GPIO_0[15:13]=~blocked; // default active-low physical sensors
    top_carpark #(.SIM_MODE(1)) dut (
        .CLOCK_50(CLOCK_50),.KEY(KEY),.SW(SW),.LEDR(LEDR),
        .HEX0(HEX0),.HEX1(HEX1),.HEX2(HEX2),.HEX3(HEX3),.HEX4(HEX4),.HEX5(HEX5),.GPIO_0(GPIO_0)
    );
    always #10 CLOCK_50=~CLOCK_50;
    localparam IDLE=3'd0, ENTRY=3'd1, EXIT=3'd2, FULL=3'd3,
               STANDBY=3'd4, ALARM=3'd5, EMERGENCY=3'd6, RECOVERY=3'd7;
    integer checks=0;
    integer packets=0;
    integer i;
    reg [47:0] begin_ms, old_entry;
    task check;
        input condition;
        input [8*128-1:0] label_text;
        begin
            if (!condition) begin
                $display("FAIL: %0s (state=%0d vis=%0d vip=%0d id=%0d t=%0d)",label_text,
                    dut.fsm_state,dut.vis_bays,dut.vip_bays,dut.transaction_id,dut.u_core.now_ms);
                $fatal(1,"Test failed");
            end
            checks=checks+1;
            $display("PASS: %0s",label_text);
        end
    endtask
    task cycles(input integer n);
        begin repeat(n) @(negedge CLOCK_50); end
    endtask
    task ms(input integer n);
        begin cycles(n*2); end // SIM_MODE=1: two 50MHz cycles per logical millisecond
    endtask
    task press(input integer key_id);
        begin
            @(negedge CLOCK_50); KEY[key_id]=0; cycles(14);
            KEY[key_id]=1; cycles(14);
        end
    endtask
    task both_requests;
        begin
            @(negedge CLOCK_50); KEY[2:1]=2'b00; cycles(14);
            KEY[2:1]=2'b11; cycles(14);
        end
    endtask
    task select_id(input [3:0] id_value);
        begin SW[5:2]=id_value; cycles(12); end
    endtask
    task reset_system(input mode);
        begin
            @(negedge CLOCK_50); KEY=4'b1111; SW=0; SW[8]=mode; blocked=0;
            KEY[0]=0; cycles(8); KEY[0]=1; cycles(40);
            check(dut.vis_bays==10 && dut.vip_bays==5 && dut.u_core.used_ids==0 &&
                  dut.physical_mode==mode && !dut.entry_open && !dut.exit_open,
                  "Reset capacity, empty ticket ledger, and selected sensor mode");
        end
    endtask
    task wait_state(input [2:0] expected);
        integer timeout;
        begin
            timeout=0;
            while(dut.fsm_state!=expected && timeout<50000) begin cycles(1); timeout=timeout+1; end
            if(dut.fsm_state!=expected) $fatal(1,"Timed out waiting for state %0d, got %0d",expected,dut.fsm_state);
        end
    endtask
    task wait_end;
        integer timeout;
        begin
            timeout=0;
            while(dut.fsm_state!=IDLE && dut.fsm_state!=FULL && dut.fsm_state!=STANDBY && timeout<60000) begin
                cycles(1); timeout=timeout+1;
            end
            if(timeout>=60000) $fatal(1,"Timed out waiting for transaction to complete");
            cycles(6);
        end
    endtask
    task set_sensors(input [2:0] values);
        begin blocked=values; ms(12); end
    endtask
    task send_uart(input [7:0] value);
        integer bit_no;
        begin uart_rx=0; cycles(16);
            for(bit_no=0;bit_no<8;bit_no=bit_no+1) begin uart_rx=value[bit_no]; cycles(16); end
            uart_rx=1; cycles(24);
        end
    endtask
    // Decode genuine TX data without modifying the AI module.
    reg [7:0] uart_byte;
    integer ub, packet_index=0;
    reg [111:0] rx_packet;
    always @(negedge GPIO_0[3]) begin
        if (KEY[0]) begin
            cycles(8);
            if (!GPIO_0[3]) begin
                for(ub=0;ub<8;ub=ub+1) begin cycles(16); uart_byte[ub]=GPIO_0[3]; end
                cycles(16);
                if (uart_byte==8'h53) begin
                    packet_index=1; rx_packet={104'd0,uart_byte};
                end else if(packet_index>0) begin
                    rx_packet={rx_packet[103:0],uart_byte}; packet_index=packet_index+1;
                    if(packet_index==14) begin
                        if(rx_packet=="S,30,30,30,22\n") packets=packets+1;
                        packet_index=0;
                    end
                end
            end
        end
    end

    // Independent fast-PWM and buzzer test instance.
    reg act_reset=0,act_open=0,act_alarm=0,act_warn=0,act_emerg=0;
    wire act_servo,act_servo2,act_buzz;
    ext_actuators #(.SIM_MODE(1)) test_act (
        .clk_50m(CLOCK_50),.rst_n(act_reset),.tick_1khz(1'b1),
        .entry_open(act_open),.exit_open(1'b0),
        .alarm_trig(act_alarm),.warn_amber(act_warn),.emergency(act_emerg),
        .servo_entry(act_servo),.servo_exit(act_servo2),.buzzer_out(act_buzz)
    );
    // In normal transactions neither lane may receive an open command concurrently.
    always @(negedge CLOCK_50) begin
        if(KEY[0] && dut.mode_ready) begin
            if(dut.entry_open && dut.exit_open && !dut.sw_sync[9] &&
               dut.fsm_state!=EMERGENCY && dut.fsm_state!=RECOVERY)
                $fatal(1,"Two ordinary gates opened together");
            if(dut.vis_bays>10 || dut.vip_bays>5 || dut.u_core.used_ids[15])
                $fatal(1,"Capacity or ticket invariant broken");
            if(dut.u_core.entry_commit && dut.u_core.exit_commit)
                $fatal(1,"Both ledger mutations asserted together");
        end
    end

    initial begin
        // PWM: reset, command change mid-frame, complete next frame.
        cycles(5); check(!act_servo && !act_servo2,"PWM outputs low during reset");
        act_reset=1; cycles(4);
        act_open=1; cycles(4);
        check(!test_act.entry_latched && !act_servo,"Mid-frame command does not alter current pulse");
        while(test_act.pwm_cnt!=0) cycles(1);
        check(test_act.entry_latched && act_servo,"New command latched at next PWM frame");
        cycles(4); check(!act_servo,"Open pulse completes at configured width");
        act_warn=1; cycles(5); check(test_act.mode==1 && test_act.sound_enable,"Closing warning cadence");
        cycles(210); check(!test_act.sound_enable,"Closing warning has silent interval");
        act_alarm=1; cycles(5); check(test_act.mode==2 && test_act.sound_enable,"Alarm cadence priority");
        cycles(130); check(!test_act.sound_enable,"Rapid alarm has silent interval");
        act_emerg=1; cycles(5); check(test_act.mode==3 && test_act.sound_enable,"Emergency continuous carrier priority");
        act_reset=0; cycles(2);

        reset_system(0);
        select_id(15); press(2);
        check(dut.denied && !dut.exit_open,"Invalid ticket 15 rejected");
        select_id(0); press(2);
        check(dut.denied && !dut.exit_open,"Unused ticket rejected");
        press(1);
        check(dut.fsm_state==ENTRY && dut.transaction_id==0 && dut.vis_bays==10,
              "Ticket 0 reserved on entry grant; not counted prematurely");
        begin_ms=dut.u_core.now_ms;
        // At the point the open command falls, the virtual passage is confirmed.
        while(dut.entry_open) cycles(1);
        check(dut.u_core.now_ms-begin_ms>=4980 && dut.u_core.now_ms-begin_ms<=5002,
              "Five-second relative gate timer (accounting for key task delay)");
        wait_end();
        check(dut.vis_bays==9 && dut.u_core.used_ids[0],"Visitor entry committed exactly once");
        // Exact fee thresholds (same function used during transactions).
        check(dut.u_core.u_bay_counter.calculate_fee(48'd9999)==2 &&
              dut.u_core.u_bay_counter.calculate_fee(48'd10000)==3 &&
              dut.u_core.u_bay_counter.calculate_fee(48'd135000)==15,
              "Fee boundary and RM15 cap at 135 seconds");
        ms(130000);
        check(dut.standby_en && dut.u_core.used_ids[0],"Standby preserves ticket history");
        old_entry=dut.u_core.u_bay_counter.entry_ms[0];
        press(1); check(dut.transaction_id==1,"Second vehicle receives different ticket");
        wait_end();
        select_id(1); press(2);
        check(dut.fee_valid && dut.fee_rm==2 && dut.vis_bays==8,"Recent car fee differs from long-stay car");
        wait_end();
        check(!dut.fee_valid && dut.fee_rm==0 && !dut.u_core.used_ids[1] &&
              dut.vis_bays==9 && HEX3==7'b1111111 && HEX2==7'b1111111,
              "Exit releases ID and clears fee display");
        check(dut.u_core.u_bay_counter.entry_ms[0]==old_entry && dut.u_core.now_ms-old_entry>=135000,
              "First vehicle timestamp continues through standby");
        select_id(0); press(2);
        check(dut.fee_rm==15,"Long-stay car fee RM15");
        wait_end();
        press(1); check(dut.transaction_id==0,"Released ticket ID automatically reused");
        wait_end();
        send_uart(8'h4D); check(dut.misalign_warn && !dut.car_aligned,"Original AI UART receives M");
        send_uart(8'h41); check(!dut.misalign_warn && dut.car_aligned,"Original AI UART receives A");
        check(packets>0,"Unchanged AI UART emits full expected 14-byte default-reading packet");

        reset_system(0);
        press(1); wait_end(); select_id(0);
        SW[0]=1; cycles(8); both_requests();
        check(dut.fsm_state==EXIT && dut.pending_valid && !dut.entry_open,"Simultaneous requests: exit priority, entry retained");
        SW[0]=0; cycles(10);
        wait_state(ENTRY); check(dut.transaction_id==10,"Pending VIP class captured despite switch change");
        wait_end();
        check(dut.vis_bays==10 && dut.vip_bays==4,"Sequential simultaneous transactions correct counts");
        press(1); select_id(10); press(2); check(dut.pending_valid,"Exit request retained while entry busy");
        select_id(15); press(1); wait_state(EXIT); cycles(3);
        check(dut.transaction_id==10 && dut.fee_valid,"Pending exit retains original ID; same-lane repeat not queued");
        wait_end();
        check(dut.vis_bays==9 && dut.vip_bays==5 && dut.u_core.used_ids==16'h0001,"Pending exit updates correct class only");

        // Emergency cancels pending and uncompleted transactions but preserves committed records.
        press(1); select_id(0); press(2); SW[9]=1; cycles(16);
        check(dut.fsm_state==EMERGENCY && dut.entry_open && dut.exit_open && !dut.pending_valid,
              "Emergency override opens both and discards pending");
        SW[9]=0; cycles(16);
        check(dut.fsm_state==RECOVERY && dut.u_core.used_ids==1,"Emergency requires recovery; ledger preserved");
        press(1); check(dut.fsm_state==RECOVERY,"Normal requests blocked in recovery");
        press(3); wait_end();
        check(dut.u_core.used_ids==1 && dut.vis_bays==9,"Operator confirms reconciled records without reset");
        SW[9]=1; cycles(16); SW[9]=0; wait_state(RECOVERY);
        select_id(0); press(2);
        check(dut.u_core.used_ids==0 && dut.vis_bays==10 && !dut.fee_valid &&
              dut.fsm_state==RECOVERY,"Recovery-only KEY2 removes a verified departed ID without billing");
        press(3); wait_end();

        reset_system(0);
        for(i=0;i<10;i=i+1) begin
            press(1);
            if(dut.transaction_id!=i[3:0]) $fatal(1,"Wrong visitor ID");
            wait_end();
        end
        press(1);
        check(dut.denied && dut.vis_bays==0 && dut.vip_bays==5,"Visitor capacity independently enforced");
        SW[0]=1; cycles(8);
        for(i=10;i<15;i=i+1) begin
            press(1);
            if(dut.transaction_id!=i[3:0]) $fatal(1,"Wrong VIP ID");
            wait_end();
        end
        check(dut.is_full && LEDR[5] && dut.u_core.used_ids==16'h7fff,"All 15 tickets used; FULL indicated");
        press(1); check(dut.denied && dut.is_full,"Full car park rejects entry");
        ms(15100);
        check(dut.standby_en && LEDR[5] && HEX5==7'b1111111 && HEX0==7'b1111111,
              "FULL LED remains lit during standby");
        select_id(0); press(2); wait_end();
        check(!dut.is_full && !LEDR[5] && dut.vis_bays==1,"Exit wakes full standby and releases visitor bay");
        SW[0]=0; cycles(8); press(1); SW[1]=1; cycles(15); SW[1]=0; ms(600);
        check(dut.fsm_state==ALARM && LEDR[6],"SW1 manual alarm remains functional");
        press(3); wait_end();
        check(dut.vis_bays==1 && !dut.u_core.used_ids[0],"Alarm cancels uncompleted virtual entry");

        reset_system(1);
        press(1); ms(5600); wait_end();
        check(dut.vis_bays==10 && dut.u_core.used_ids==0,"Physical no-passage timeout cancels reservation");
        press(1); set_sensors(3'b001); set_sensors(3'b000); ms(5600); wait_end();
        check(dut.vis_bays==10 && dut.u_core.used_ids==0,"Partial entry reversing before passage does not count");
        press(1); set_sensors(3'b001); ms(5100);
        check(dut.entry_open && dut.gate_timer==0 && dut.vis_bays==10,"Entry obstruction holds gate after timer expiry");
        set_sensors(3'b011); set_sensors(3'b010);
        check(dut.vis_bays==10,"No commit until both beams clear");
        set_sensors(3'b000); wait_end();
        check(dut.vis_bays==9 && dut.u_core.used_ids==1,"Valid directional entrance passage commits once");

        select_id(0); press(2);
        ms(5600); wait_end();
        check(dut.vis_bays==9 && dut.u_core.used_ids==1 && !dut.fee_valid,"Physical exit cancellation keeps ticket and clears quote");
        select_id(0); press(2); set_sensors(3'b100); ms(5100);
        check(dut.exit_open && dut.u_core.used_ids==1,"Exit obstruction holds gate and retains ticket");
        set_sensors(3'b000); wait_end();
        check(dut.vis_bays==10 && dut.u_core.used_ids==0,"Exit beam block-clear releases ticket (direction not measured)");

        // A physically completed first passage followed by a second vehicle.
        press(1); set_sensors(3'b001); set_sensors(3'b011); set_sensors(3'b010); set_sensors(3'b000);
        check(dut.u_core.used_ids==1,"First authorised vehicle committed");
        set_sensors(3'b001);
        check(dut.fsm_state==ALARM && dut.entry_open && LEDR[6],"Second entrance-zone occupation raises tailgate alarm and holds barrier");
        press(3);
        check(dut.fsm_state==ALARM,"Cannot clear alarm while obstruction remains");
        set_sensors(3'b000); ms(550); press(3); wait_state(RECOVERY);
        check(dut.u_core.used_ids==1,"Possible unauthorised passage requires reconciliation");
        // Recovery: outstanding obstruction prevents closure.
        set_sensors(3'b100); press(3);
        check(dut.fsm_state==RECOVERY && dut.exit_open,"Recovery cannot close while sensor obstructed");
        set_sensors(3'b000); press(3); wait_end();
        check(dut.u_core.used_ids==1,"Recovery confirmation preserves authorised ticket");
        $display("ALL CHECKS PASSED: %0d",checks);
        $finish;
    end
    initial begin
        #100000000; $fatal(1,"Global timeout");
    end
endmodule
