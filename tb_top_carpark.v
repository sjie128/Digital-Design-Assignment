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
    reg [2:0] blocked=0;
    assign GPIO_0[15:13]=~blocked; // default active-low physical sensors
    top_carpark #(.SIM_MODE(1)) dut (
        .CLOCK_50(CLOCK_50),.KEY(KEY),.SW(SW),.LEDR(LEDR),
        .HEX0(HEX0),.HEX1(HEX1),.HEX2(HEX2),.HEX3(HEX3),.HEX4(HEX4),.HEX5(HEX5),.GPIO_0(GPIO_0)
    );
    always #10 CLOCK_50=~CLOCK_50;
    localparam IDLE=3'd0, ENTRY=3'd1, EXIT=3'd2, FULL=3'd3,
               STANDBY=3'd4, ALARM=3'd5, EMERGENCY=3'd6, RECOVERY=3'd7;
    integer checks=0;
    integer i;
    reg [47:0] begin_ms, old_entry;
    // Independent ledger instance for exact millisecond boundary tests.
    // A ticket is committed at time 0, then explicit exit request times are quoted.
    reg fee_test_reset=0, fee_test_entry=0, fee_test_exit=0;
    reg fee_test_quote=0, fee_test_clear=0;
    reg [47:0] fee_test_request=0;
    wire [47:0] fee_test_amount;
    wire fee_test_valid;
    wire [15:0] fee_test_used;
    wire [6:0] fee_hex3, fee_hex2;
    bay_counter fee_test (
        .clk_50m(CLOCK_50),.rst_n(fee_test_reset),.tick_1khz(1'b0),
        .request_vip(1'b0),.free_id(),.used_ids(fee_test_used),.now_ms(),
        .transaction_id(4'd0),.exit_request_ms(fee_test_request),
        .entry_commit(fee_test_entry),.exit_commit(fee_test_exit),
        .fee_quote(fee_test_quote),.fee_clear(fee_test_clear),
        .vis_bays(),.vip_bays(),.fee_rm(fee_test_amount),.fee_valid(fee_test_valid)
    );
    display_driver fee_display (
        .clk_50m(CLOCK_50),.rst_n(fee_test_reset),.tick_1hz(1'b0),
        .vis_bays(4'd9),.vip_bays(4'd5),.gate_timer(4'd5),
        .fee_rm(fee_test_amount),.fee_valid(fee_test_valid),.entry_open(1'b0),
        .exit_open(1'b1),.warn_amber(1'b0),.is_full(1'b0),.alarm_trig(1'b0),
        .standby_en(1'b0),.fsm_state(3'd2),
        .transaction_id(4'd0),.selected_id(4'd0),.preview_id(1'b1),.denied(1'b0),
        .LEDR(),.HEX0(),.HEX1(),.HEX2(fee_hex2),.HEX3(fee_hex3),.HEX4(),.HEX5()
    );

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
    task quote_test;
        input [47:0] elapsed;
        input [47:0] amount;
        input [8*128-1:0] description;
        begin
            fee_test_request=elapsed; fee_test_quote=1; cycles(1);
            fee_test_quote=0;
            check(!fee_test_valid, "Fee quote invalid while divider is working");
            cycles(50);
            check(fee_test_valid && fee_test_amount==amount, description);
            fee_test_clear=1; cycles(1); fee_test_clear=0;
        end
    endtask
    task wait_fee;
        integer timeout;
        begin
            timeout=0;
            while (!dut.fee_valid && timeout<100) begin cycles(1); timeout=timeout+1; end
            if (!dut.fee_valid) $fatal(1,"Fee quote timed out");
        end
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
    // Independent fast-PWM and buzzer test instance.
    reg act_reset=0,act_open=0,act_alarm=0,act_warn=0,act_emerg=0;
    wire act_servo,act_servo2,act_buzz;
    ext_actuators #(.SIM_MODE(1)) test_act (
        .clk_50m(CLOCK_50),.rst_n(act_reset),.tick_1khz(1'b1),
        .entry_open(act_open),.exit_open(1'b0),
        .alarm_trig(act_alarm),.warn_amber(act_warn),.emergency(act_emerg),
        .servo_entry(act_servo),.servo_exit(act_servo2),.buzzer_out(act_buzz)
    );
    wire act_active_buzz, act_alt_entry, act_alt_exit;
    ext_actuators #(.SIM_MODE(1),.BUZZER_ACTIVE(1),
                   .ENTRY_OPEN_CYCLES(20'd5),.EXIT_CLOSE_CYCLES(20'd3)) test_active (
        .clk_50m(CLOCK_50),.rst_n(act_reset),.tick_1khz(1'b1),
        .entry_open(act_open),.exit_open(1'b0),
        .alarm_trig(act_alarm),.warn_amber(act_warn),.emergency(act_emerg),
        .servo_entry(act_alt_entry),.servo_exit(act_alt_exit),.buzzer_out(act_active_buzz)
    );
    // In normal transactions neither lane may receive an open command concurrently.
    always @(negedge CLOCK_50) begin
        if(KEY[0] && dut.mode_ready) begin
            if (GPIO_0[21:16] !== {dut.alarm_trig,dut.warn_amber,!dut.exit_open,dut.exit_open,!dut.entry_open,dut.entry_open})
                $fatal(1,"External LED output mismatch");
            if (dut.entry_open && dut.exit_open && !dut.sw_sync[9] &&
               dut.fsm_state!=EMERGENCY && dut.fsm_state!=RECOVERY)
                $fatal(1,"Two ordinary gates opened together");
            if(dut.vis_bays>10 || dut.vip_bays>5 || dut.u_core.used_ids[15])
                $fatal(1,"Capacity or ticket invariant broken");
            if(dut.u_core.entry_commit && dut.u_core.exit_commit)
                $fatal(1,"Both ledger mutations asserted together");
        end
    end

    initial begin
        // Rate boundary checks against the real bay_counter implementation.
        cycles(4); fee_test_reset=1; cycles(1);
        fee_test_entry=1; cycles(1); fee_test_entry=0;
        check(fee_test_used==1, "Fee test ledger entered ticket at timestamp zero");
        quote_test(48'd0,48'd2,"Minimum normal exit fee RM2");
        quote_test(48'd1,48'd2,"First started hour RM2");
        quote_test(48'd1000,48'd2,"Exactly 1 hour RM2");
        quote_test(48'd1001,48'd3,"Start second hour RM3");
        quote_test(48'd2000,48'd3,"Exactly two hours RM3");
        quote_test(48'd2001,48'd4,"Third started hour RM4");
        quote_test(48'd6000,48'd7,"Exactly six hours RM7");
        quote_test(48'd6001,48'd8,"Seventh started hour reaches RM8 cap");
        quote_test(48'd7000,48'd8,"Seven hours RM8 cap");
        quote_test(48'd23999,48'd8,"Just before 24 hours RM8");
        quote_test(48'd24000,48'd8,"Exactly 24 hours RM8");
        quote_test(48'd24001,48'd10,"Day 2 starts at RM10");
        quote_test(48'd25000,48'd10,"25 hours RM10");
        quote_test(48'd25001,48'd11,"26th started hour RM11");
        quote_test(48'd30000,48'd15,"Exactly 30 hours RM15");
        quote_test(48'd30001,48'd16,"Day 2 cap reached RM16");
        quote_test(48'd48000,48'd16,"Exactly 48 hours RM16");
        quote_test(48'd48001,48'd18,"Day 3 starts at RM18");
        quote_test(48'd135000,48'd48,"135 hours RM48 (five full days plus capped remainder)");
        quote_test(48'd288000,48'd96,"Exactly twelve days RM96");
        // Check decimal rendering, including the beyond-two-digit indication.
        fee_test_request=48'd290000; fee_test_quote=1; cycles(1); fee_test_quote=0;
        cycles(50);
        check(fee_test_amount==99 && fee_hex3==7'b0010000 && fee_hex2==7'b0010000,
              "RM99 renders as 99");
        fee_test_request=48'd290001; fee_test_quote=1; cycles(1); fee_test_quote=0;
        cycles(50);
        check(fee_test_amount==100 && fee_hex3==7'b0001001 && fee_hex2==7'b1111001,
              "RM100 retained internally; display HI instead of an incorrect fee");
        fee_test_request=48'd48001; fee_test_quote=1; cycles(1); fee_test_quote=0;
        cycles(10); fee_test_clear=1; cycles(1); fee_test_clear=0; cycles(55);
        check(!fee_test_valid && fee_test_amount==0,"Fee clear cancels unfinished quote");
        fee_test_reset=0;

        // PWM: reset, command change mid-frame, complete next frame.
        cycles(5); check(!act_servo && !act_servo2,"PWM outputs low during reset");
        act_reset=1; cycles(4);
        act_open=1; cycles(4);
        check(!test_act.entry_latched && !act_servo,"Mid-frame command does not alter current pulse");
        while(test_act.pwm_cnt!=0) cycles(1);
        check(test_act.entry_latched && act_servo,"New command latched at next PWM frame");
        cycles(4); check(!act_servo,"Open pulse completes at configured width");
        check(act_alt_entry && !act_alt_exit,"Independent calibrated servo pulse widths");
        cycles(1); check(!act_alt_entry,"Custom entry open pulse completes");
        act_warn=1; cycles(5); check(test_act.mode==1 && test_act.sound_enable,"Closing warning cadence");
        check(act_active_buzz,"Optional active buzzer driven high during warning");
        cycles(20); check(act_active_buzz,"Active buzzer remains high without 2 kHz carrier");
        cycles(210); check(!test_act.sound_enable && !act_active_buzz,"Closing warning has silent interval");
        act_alarm=1; cycles(5); check(test_act.mode==2 && test_act.sound_enable,"Alarm cadence priority");
        cycles(130); check(!test_act.sound_enable,"Rapid alarm has silent interval");
        act_emerg=1; cycles(5); check(test_act.mode==3 && test_act.sound_enable,"Emergency continuous carrier priority");
        act_reset=0; cycles(2);

        reset_system(0);
        check(GPIO_0[21:16]==6'b001010,"Reset: both external red lamps on, greens/amber/alarm off");
        select_id(15); press(2);
        check(dut.denied && !dut.exit_open,"Invalid ticket 15 rejected");
        select_id(0); press(2);
        check(dut.denied && !dut.exit_open,"Unused ticket rejected");
        press(1);
        check(dut.fsm_state==ENTRY && dut.transaction_id==0 && dut.vis_bays==10,
              "Ticket 0 reserved on entry grant; not counted prematurely");
        check(GPIO_0[21:16]==6'b001001 && !LEDR[4],
              "Entry green and exit red illuminated");
        begin_ms=dut.u_core.now_ms;
        // At the point the open command falls, the virtual passage is confirmed.
        ms(3000);
        check(GPIO_0[20] && LEDR[4] && GPIO_0[16],"Amber warning during final two seconds");
        while(dut.entry_open) cycles(1);
        check(!GPIO_0[20] && GPIO_0[17] && !GPIO_0[16],"Entry red when close command starts");
        check(dut.u_core.now_ms-begin_ms>=4980 && dut.u_core.now_ms-begin_ms<=5002,
              "Five-second relative gate timer (accounting for key task delay)");
        wait_end();
        check(dut.vis_bays==9 && dut.u_core.used_ids[0],"Visitor entry committed exactly once");
        ms(130000);
        check(dut.standby_en && dut.u_core.used_ids[0],"Standby preserves ticket history");
        check(GPIO_0[21:16]==6'b001010 && LEDR==0,
              "Standby keeps external red lamps while onboard nonessential lamps sleep");
        old_entry=dut.u_core.u_bay_counter.entry_ms[0];
        press(1); check(dut.transaction_id==1,"Second vehicle receives different ticket");
        wait_end();
        select_id(1); press(2); wait_fee();
        check(dut.fee_valid && dut.fee_rm==2 && dut.vis_bays==8,"Recent car fee differs from long-stay car");
        wait_end();
        check(!dut.fee_valid && dut.fee_rm==0 && !dut.u_core.used_ids[1] &&
              dut.vis_bays==9 && HEX3==7'b1111111 && HEX2==7'b1111111,
              "Exit releases ID and clears fee display");
        check(dut.u_core.u_bay_counter.entry_ms[0]==old_entry && dut.u_core.now_ms-old_entry>=135000,
              "First vehicle timestamp continues through standby");
        select_id(0); press(2); wait_fee();
        check(dut.fee_rm==48 && HEX3==7'b0011001 && HEX2==7'b0000000,"Long-stay car fee RM48 and two decimal digits");
        wait_end();
        press(1); check(dut.transaction_id==0,"Released ticket ID automatically reused");
        wait_end();

        reset_system(0);
        press(1); wait_end(); select_id(0);
        SW[0]=1; cycles(8); both_requests();
        check(dut.fsm_state==EXIT && dut.pending_valid && !dut.entry_open,"Simultaneous requests: exit priority, entry retained");
        SW[0]=0; cycles(10);
        wait_state(ENTRY); check(dut.transaction_id==10,"Pending VIP class captured despite switch change");
        wait_end();
        check(dut.vis_bays==10 && dut.vip_bays==4,"Sequential simultaneous transactions correct counts");
        press(1); select_id(10); press(2); check(dut.pending_valid,"Exit request retained while entry busy");
        select_id(15); press(1); wait_state(EXIT); wait_fee();
        check(dut.transaction_id==10 && dut.fee_valid,"Pending exit retains original ID; same-lane repeat not queued");
        wait_end();
        check(dut.vis_bays==9 && dut.vip_bays==5 && dut.u_core.used_ids==16'h0001,"Pending exit updates correct class only");

        // Emergency cancels pending and uncompleted transactions but preserves committed records.
        press(1); select_id(0); press(2); SW[9]=1; cycles(16);
        check(dut.fsm_state==EMERGENCY && dut.entry_open && dut.exit_open && !dut.pending_valid,
              "Emergency override opens both and discards pending");
        check(GPIO_0[21:16]==6'b100101,"Emergency: both green open-command lamps and red alarm");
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

        // Valid fee frozen even when SW6 preview is on; emergency waives
        // a departure and clears a quoted fee, retaining other tickets.
        reset_system(0);
        press(1); wait_end(); press(1); wait_end();
        old_entry=dut.u_core.u_bay_counter.entry_ms[1];
        SW[6]=1; select_id(15); cycles(8);
        check(HEX3==7'b0111111 && HEX2==7'b0111111,"Invalid ticket 15 previews --");
        select_id(0); press(2); wait_fee();
        check(dut.fee_valid && dut.fee_rm>=2 && HEX1==7'b0100011,
              "Exit fee overrides ticket preview");
        SW[9]=1; cycles(16);
        check(dut.fsm_state==EMERGENCY && !dut.fee_valid && dut.u_core.used_ids==3,
              "Emergency clears quoted fee, keeps uncommitted departure ticket");
        ms(6000); SW[9]=0; wait_state(RECOVERY);
        select_id(0); press(2); cycles(55);
        check(dut.u_core.used_ids==2 && !dut.fee_valid && dut.fee_rm==0,
              "Evacuated ticket released without charge, no delayed fee appears");
        press(3); wait_end();
        check(dut.u_core.u_bay_counter.entry_ms[1]==old_entry,
              "Non-evacuated ticket timestamp retained through emergency and recovery");
        select_id(1); press(2); wait_fee();
        check(dut.fee_valid && dut.fee_rm==8,"Remaining vehicle charged for elapsed time through emergency");
        wait_end();
        check(HEX3==7'b1000000 && HEX2==7'b1111001,
              "Ticket preview returns after fee clears");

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
        SW[8]=0; cycles(20);
        check(dut.physical_mode,"SW8 cannot change latched mode during operation");
        SW[8]=1; cycles(20);
        // In fast SIM_MODE the filter requires 2 samples; pulse <1 logical ms.
        blocked=3'b001; cycles(1); blocked=0; cycles(12);
        check(dut.sensor_filtered==0,"Short sensor glitch rejected");
        press(1); ms(5600); wait_end();
        check(dut.vis_bays==10 && dut.u_core.used_ids==0,"Physical no-passage timeout cancels reservation");
        press(1); set_sensors(3'b001); set_sensors(3'b000); ms(5600); wait_end();
        check(dut.vis_bays==10 && dut.u_core.used_ids==0,"Partial entry reversing before passage does not count");
        press(1); set_sensors(3'b001); ms(5100);
        check(dut.entry_open && dut.gate_timer==0 && dut.vis_bays==10,"Entry obstruction holds gate after timer expiry");
        check(GPIO_0[20] && GPIO_0[16],"Obstruction extends external amber warning");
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
        check(GPIO_0[21] && GPIO_0[16],"Physical tailgate: external alarm lamp and entry open command");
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
