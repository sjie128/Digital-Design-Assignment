# Group 12 — Standalone FPGA car park controller
This is the consolidated non-AI branch candidate, based on the 24 Dec core refinement plus 25 Dec rolling-24-hour tariff updates. It is not a live checkout of your GitHub repository. It adds the agreed six external status LEDs, disconnects the AI integration, reserves the original AI GPIO pins, and leaves the agreed 3-sensor FSM and individual ticket ledger intact. The motor calibration settings are now independently editable; optional active buzzer mode is available, default passive unchanged. No new revenue-tracking feature or queue has been added.

## What to open in Quartus
1. Extract the entire ZIP (do not open files directly inside the compressed archive). Preserve subfolders. In Quartus, File > Open Project, select **group12_standalone.qpf** in the extracted root. The accompanying QSF has source files and pin assignments; there is no New Project Wizard needed. Check the displayed device against the lab board/installed Quartus device (Cyclone V 5CSEMA5F31C6 setting), top-level entity **top_carpark**, and source list: exactly the seven root .v files. Do not include test/diagnostic modules or AI modules in this synthesis project.
2. Check Pin Planner: 3.3-V LVTTL, all present assignments and no duplicate/pin conflicts. The 50 MHz clock constraint is in group12_standalone.sdc. USB-Blaster JTAG and FPGA power should be connected as in your previous lab.
3. Compile with default SIM_MODE=0. Check all errors, critical warnings and timing report, not merely the percentage bar. No Quartus or actual board fit was available in this environment. If the installed board part differs, select the actual device. If using your existing group12 project instead, replace the seven identically named root .v files together, remove ai_sensor_uart.v and any testbench/duplicate files from its synthesis list, and merge missing lines from quartus/gpio_used_pins.qsf. Keep your existing board pin and clock settings. Do NOT add the fragment as a source file or overwrite a full QSF with it.
4. Programmer > Hardware Setup > USB-Blaster; select the FPGA in the JTAG chain and add/change its compiled output_files/group12_standalone.sof. Tick Program/Configure for the FPGA and Start. Verify successful programming. Do not program HPS. Switch SW8=0 and SW9=0 before KEY0 reset for first tests, sensors/motors disconnected.
5. Follow TEST_CHECKLIST.md and WIRING_GUIDE.md in order. Power off both FPGA and external supply before changing connections. Never plug the header in by guessed orientation. Reset only when the real model is verified empty and detection zones clear.
6. For sensor-only diagnosis, disconnect servo/buzzer hardware and open ir_diagnostic/ir_diagnostic.qpf in a separate Quartus project. Program its SOF, test each IR signal and car placement, then reopen the main QPF and reprogram its SOF before testing parking logic. This is a separate design, not another file to add to top_carpark.

## Source files
| Source | Role | Change from prior tariff package |
|---|---|---|
| top_carpark.v | Board input filtering, module wiring, GPIO | AI removed, LEDs added, independent servo calibration and buzzer mode parameters |
| display_driver.v | HEX, onboard LEDs | LEDR4 closing warning only; AI input/blink removed |
| ext_actuators.v | 50 Hz servo PWM and buzzer patterns | Separate pulse width per motor, optional active buzzer; unchanged defaults |
| clk_input_cond.v | 1 kHz and 1 Hz enables, input conditioning | Identical |
| core_fsm.v | State transitions, gate timers, request arbitration, sensor verification and recovery | Identical |
| bay_counter.v | Individual ticket timestamps and rolling daily fee | Identical |
| carpark_core.v | FSM and ledger connection | Identical |
| tests/tb_top_carpark.v | Simulation testbench only | AI checks removed; LED, filtering, mode and actuator checks added |
| ir_diagnostic/ir_sensor_diagnostic.v | Separate physical sensor test only | New |

## Input reference
| Input | Meaning |
|---|---|
| KEY0 | Reset all registers and ticket ledger; only with known-empty model and clear sensors |
| KEY1 | Manual entry request |
| KEY2 | Manual exit request for selected ID; in recovery, confirm a verified departed ticket with clear sensors (fee waived) |
| KEY3 | Wake standby, clear alarm after sensors clear + 500 ms settling; confirm ledger in recovery |
| SW0 | 0 visitor, 1 VIP (entry only) |
| SW1 | Rising edge during entry simulates tailgating; return to OFF between tests |
| SW5:2 | Ticket select, SW5 is MSB, SW2 LSB; IDs 0–9 visitor, 10–14 VIP, 15 invalid |
| SW6 | Idle ticket preview on HEX3:2 |
| SW7 | Reserved |
| SW8 | 0 board-only, 1 IR mode, latched once after reset |
| SW9 | Emergency override: both barriers commanded open; clearing requires recovery |

## Output reference
* HEX5 visitor available (10 = A); HEX4 VIP available.
* HEX3:2 temporary ticket during entry, decimal fee during exit, or idle ticket preview when SW6=1; otherwise blank except FULL. HI for fee >= RM100 (not a cap); invalid ID 15 preview --.
* HEX1 E entry, o exit, A alarm/emergency, r recovery, d denied, t ticket preview, dash idle. HEX0 countdown 5..0 (0 held/closing).
* LEDR0 entry open, LEDR1 entry closed, LEDR2 exit open, LEDR3 exit closed, LEDR4 closing warning, LEDR5 FULL, LEDR6 alarm, LEDR9:7 state number [9 MSB, 7 LSB]: 0 idle, 1 entry, 2 exit, 3 full, 4 standby, 5 alarm, 6 emergency, 7 recovery.
* Standby after 15 s inactivity blanks onboard HEX and nonessential LEDs; FULL remains indicated on LEDR5. External red closed-gate lamps intentionally remain on for model access signage (not an actual position sensor). Hence they will NOT disappear in standby; external amber/alarm are off in ordinary standby.
* External green/red represent controller open/close commands, not confirmation of actual barrier angle and not authorization to drive in an emergency. In emergency both green open-command lamps + red alarm light. During recovery the alarm remains lit. Label lamps "OPEN COMMAND"/"CLOSED COMMAND" or explain intended meaning in the report.
* LED warning is steady during the final two seconds of applicable normal open window and stays on while an obstruction extends that window. It goes off when normal closing starts, or is superseded by alarm.
* Buzzer defaults to passive carrier 2 kHz. Closing 200 ms sound/800 ms quiet; alarm and recovery 125 ms sound/125 ms quiet; SW9 emergency continuously audible (carrier continues). No independent second buzzer channel.

## Key operating rules
* One FSM and one saved opposite-lane request. Valid exit wins a simultaneous direct request; pending ID/class/time freeze. Repeated same-lane requests are ignored, not a physical tailgate.
* Board-only mode: virtual passage at 5 s expiry; ~500 ms nominal close settle after. Physical mode: S1,S2 sequence 00 -> 10 -> 11 -> 01 -> 00, S3 exit 0 -> 1 -> 0, values here mean 1 detected after filtering. Counts and tickets update at confirmed passage, not when authorization is requested. Gate still stays open through the 5 s window. If relevant zone blocked at expiry, hold open; if no passage and clear at expiry, cancel without count/ticket mutation. Manual SW1 simulation remains.
* One global 48-bit time in milliseconds; each successful entrance stores its own timestamp. Freeze fee at original valid exit request (also when queued), not at physical exit confirmation. 1 real s = one simulated hour. RM2 first started hour + RM1 subsequent started hours, max RM8 per rolling 24 h. For exactly 24 s RM8; >24 to 25 s RM10; 30 s RM15; >30 to 48 s RM16; 48 s RM16; >48 to 49 s RM18. At 135 s RM48. Fee display clears on exit cancel/completion; preview returns if enabled. Minimum RM2.
* No forced closing timeout for an obstructed zone. With close command but detected second passage/ambiguous sequence, alarm or reopening according to FSM; physical tailgate may require reconciliation. Motion of arms is not measured. Some very close/touching tailgaters cannot be distinguished.
* Emergency SW9 ON opens both gate commands and cancels pending/uncommitted authorization, but preserves committed tickets. SW9 OFF enters r recovery, not instant normal. Physically verify each departed active ticket; select and press KEY2 in recovery when sensors clear to remove it without a charge. Do not remove still-parked tickets. Press KEY3 only when ledger matches real cars and all zones clear; obstruction during recovery settling reopens and requires a fresh KEY3. Exit ordinary transactions during emergency/recovery are disabled. Evacuees' fees waived by design; retained cars' clocks continue. Unrecorded entrants must be returned outside or reconcile with an empty-model reset, never falsely mark the ledger accurate.

## Calibration parameters (top_carpark.v, defaults for real board)
* SENSOR_ACTIVE_LOW=1; change to 0 only if verified active-high module. Same polarity assumption for all three modules.
* BUZZER_ACTIVE=0 for passive transducer requiring 2 kHz; set 1 only for verified active buzzer rated and wired for a DC on/off signal. Recompile after changing.
* ENTRY_CLOSE_US=1000; ENTRY_OPEN_US=2000; EXIT_CLOSE_US=1000; EXIT_OPEN_US=2000. 20 ms servo frame. Start with arm detached; actual safe range and direction depend on motor. Adjust individually in small steps within the manufacturer's pulse-width rating. Do not force motor against end stops or treat command as position feedback.
* CLOSE_SETTLE_MS=500; measure actual movement/settling with the final lightweight arms and correct this nominal time within parameter range if needed. No need to change the 50 MHz clock.
* SIM_MODE=0 on FPGA; testbench instantiates 1 to accelerate logical time. Actual sensor filter 5 ms; accelerated simulation uses 2 samples.

## Git branch
Your branch should remain independent of AI. Ensure teammate has preserved her AI branch first. Back up local current branch, compare before replacing (BASELINE_SHA256.txt). Do not blindly replace newer code from another teammate.
```sh
git branch --show-current
git status
git diff
```
If installing into your existing repo, copy seven root design files, testbench (replace old same-named testbench, not add duplicates), and QSF changes or a new isolated Quartus project folder if preferred. Review diff. Remove AI source from Quartus assignments; only delete AI/Python assets from your branch if team agrees, not required for this controller. Never delete teammate's source on her branch. Avoid committing output_files, db, incremental_db, .sof, VCD, simulator binaries. Stage intended files, commit and push your branch (not main):
```sh
git add top_carpark.v display_driver.v ext_actuators.v core_fsm.v clk_input_cond.v bay_counter.v carpark_core.v
git status
git commit -m "Standalone parking control with IR verification and external status LEDs"
git push -u origin HEAD
```
Also stage any intended testbench/QSF/SDC/diagnostic additions with their real paths. Do not merge to main until physical integration succeeds. Teammate can re-integrate AI later using reserved GPIO_0[3:12], preferably keep LEDR4 for closing warning or provide a separate AI indicator.

## Local simulation
From root (testbench is SystemVerilog-compatible, FPGA RTL is ordinary Verilog):
```sh
iverilog -g2012 -s tb_top_carpark -o sim_top top_carpark.v clk_input_cond.v carpark_core.v core_fsm.v bay_counter.v display_driver.v ext_actuators.v tests/tb_top_carpark.v
vvp sim_top
```
Or Verilator:
```sh
verilator --binary --timing -Wno-fatal -CFLAGS "-std=c++20" --top-module tb_top_carpark top_carpark.v clk_input_cond.v carpark_core.v core_fsm.v bay_counter.v display_driver.v ext_actuators.v tests/tb_top_carpark.v
./obj_dir/Vtb_top_carpark
```
Test results are in tests/TEST_RESULTS.txt. The simulation cannot prove physical fit, component ratings, detection spacing, servo angle, current or Quartus timing. Use the project as a miniature engineering demonstrator, not a real-world safety controller.
