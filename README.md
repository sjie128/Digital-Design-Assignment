# Group 12 — Core system refinement (Problems 1–15)

## Before applying

This package is based on the last available source snapshot (the uploaded `(2).v` core files and `ai_sensor_uart(1).v`). It is NOT a checkout of your current GitHub main/branch. If main changed after that upload, compare the diffs before replacing files. Baseline SHA-256 hashes are provided for verification. The existing single-line standby fee fix is superseded by the new individual timestamp implementation.

Copy the eight files in `replacements/` into the existing repo, replacing their identically named files. Do not keep duplicate module definitions or add renamed copies such as `top_carpark(2).v`. Keep the existing `ai_sensor_uart.v`, Python files, model, CSV and LICENSE unchanged. Do not copy simulator binaries or generated files to Git. All seven synthesizable replacements belong to the same revision; do not mix old and new versions.

The AI instance in top_carpark is unchanged, including SIM_MODE, active_en (any vehicle inside), UART, TRIG/ECHO and misalignment signals. LEDR4 continues to share the closing warning and AI warning. AI activation, sensing, dataset and Bluetooth issues are deliberately deferred.

## Quartus setup

1. Confirm the current Git branch (git branch --show-current). Review git status.
2. Replace all eight files, and review git diff. Ensure `ai_sensor_uart.v` is NOT modified.
3. In the existing Quartus project (group12), retain top-level entity `top_carpark` and board device Cyclone V 5CSEMA5F31 (verify exact device on your physical board; the usual full Quartus part is 5CSEMA5F31C6). Add the seven synthesis .v files and the unchanged AI .v file. Do not add tb_top_carpark.v as a synthesis source.
4. Retain all existing pin assignments and the 50 MHz timing constraint. Merge only missing assignments in quartus/gate_sensor_pins.qsf into your existing project QSF. Do NOT replace the entire project QSF with this fragment. Check for duplicate assignments or conflicting pins in Pin Planner. The original source has GPIO_0[13:15] unused; the new logical pins use AE16/AF16/AG17, per Terasic's DE1-SoC user manual, GPIO_0 table. Confirm board revision against the lab board's printed header and manual.
5. Compile with top_carpark's SIM_MODE=0 (default). Program the generated .sof using Programmer / USB-Blaster as usual.
6. Before resetting, place SW8 DOWN (0) for board-only mode. Do NOT select sensor mode with missing or unverified external sensors.
7. After confirming the new gate-sensor outputs are compatible with the board's 3.3 V GPIO, connect and test the sensors separately. Never connect a 5 V signal directly to the GPIO pins. Use appropriate level conversion/protection if needed. Use common ground and verify the selected modules' power/output requirements. Sensor polarity is a top parameter, SENSOR_ACTIVE_LOW=1 by default; change to 0 only after confirming active-high hardware. For sensor operation set SW8 UP (1) BEFORE resetting with KEY0. Mode is latched after reset; changing SW8 during operation has no effect.
8. Perform physical calibration of the servo open/closed pulse width, actual movement time, detection alignment/spacing and wiring before running a model with moving barriers. Use lightweight barriers, keep fingers clear.

## Inputs and outputs

| Board input | Meaning |
|---|---|
| KEY0 | Reset all ticket records; ONLY use in a known-empty model |
| KEY1 | Entrance request |
| KEY2 | Normal exit request for SW5:2 ticket; in recovery only, confirm a selected known-departed ticket and remove it without billing |
| KEY3 | Clear alarm after the zone is clear and nominal settling time; confirm correct ledger in recovery; wake idle standby |
| SW0 | 0 visitor, 1 VIP (entry class only) |
| SW1 | Rising edge simulates entrance tailgate alarm (during active entry) |
| SW5:2 | Four-bit exit ticket ID; SW5 MSB, SW2 LSB; decimal IDs 0–9 visitor, 10–14 VIP; 15 invalid |
| SW6 | Ticket ID preview while awake/idle (1 shows selected ID and t; 0 normal display) |
| SW7 | Unused/reserved |
| SW8 | Sensor mode (sampled at reset): 0 board-only virtual passage, 1 physical sensor passage |
| SW9 | Emergency override |

| Output | Meaning |
|---|---|
| HEX5 / HEX4 | Available visitor / VIP bays (visitor 10 shown as A) |
| HEX3 / HEX2 | Two-digit reserved entry ID when HEX1=E; decimal RM fee when HEX1=o; selected ID when HEX1=t; otherwise blank, except FULL message |
| HEX1 | E entry; o exit; A alarm/emergency; r recovery; d request denied; t ticket preview; dash idle |
| HEX0 | Remaining open time rounded up to seconds, 0 when held or closing. This is a command timer, not physical angle feedback. |
| LEDR0/1 | Entry open/closed command |
| LEDR2/3 | Exit open/closed command |
| LEDR4 | Existing closing warning OR blinking AI misalignment (unchanged shared purpose) |
| LEDR5 | FULL (both counts zero), steady even in standby |
| LEDR6 | Alarm/emergency/recovery status |
| LEDR9:7 | FSM state (9 is MSB): 000 idle, 001 entry, 010 exit, 011 full, 100 standby, 101 alarm, 110 emergency, 111 recovery. Standby blanks nonessential LEDs including this state field. |
| GPIO_0[0:2] | Existing entry PWM, exit PWM, passive buzzer |
| GPIO_0[3:12] | Existing AI UART and four ultrasonic modules — no change |
| GPIO_0[13] | S1 entrance barrier zone, PIN_AE16 |
| GPIO_0[14] | S2 entrance downstream, PIN_AF16 |
| GPIO_0[15] | S3 exit barrier zone, PIN_AG17 |

Standby blanks HEX and nonessential LEDs, but does not stop the ticket clock. It starts after ~15 s inactivity using the same millisecond clock enable for accurate relative timing (instead of the previous free-running 1 Hz interval). The original 1 Hz output remains available and is still generated.

## Agreed logic and implementation choices (Problems 1–15)

1. Use a free-running 48-bit logical millisecond timestamp and 15 stored entry timestamps. Fee = min(RM15, RM2 + floor(elapsed_ms/10000)). No shared fee counter. The timestamp runs throughout standby, even when empty. Fee is quoted at the valid exit KEY2 request; for a pending request the original request timestamp is preserved. For physical entry, the entry timestamp is written only on completed passage.
2. First-free ticket allocation in separate classes; reserve on entry grant, activate on completed passage. A cancelled entry does not consume a ticket. Release only on confirmed exit (or operator-confirmed departure in recovery). ID can be reused automatically; no reset needed.
3. One FSM and one opposite-lane pending slot. Exit wins when two valid direct requests arrive together. Store pending entry class or exit ID/time. Revalidate when processing. A new same-lane repeat or excess request while slot occupied is not queued; request again later. No two ordinary gate commands open simultaneously. Emergency/recovery are deliberate exceptions.
4. The ticket ledger is the only writer of bay counts. Transactions produce one-cycle commit pulses; no raw key can directly change a count.
5. Fee is held through the exit cycle and cleared at the end/when cancelled or emergency/alarm interrupts. Idle fee digits blank by default.
6. Preserve original HEX and LED assignments; use the existing two fee digits for decimal entry ID during entry and optional SW6 preview. FULL uses the existing four-letter display unless showing a transaction, denial or ticket preview.
7. Reuse the 1 kHz pulse as clock enable (all sequential logic still uses 50 MHz). Five-second open interval, last two seconds warning, then 500 ms nominal close-settle wait before next grant. Obstruction may extend the interval. This estimate requires servo calibration; no limit switches.
8. Board-only mode uses successful virtual passage after the 5 s open window. Physical mode requires entrance sequence 00 -> 10 -> 11 -> 01 -> 00 (S1, S2); incomplete reversible motion cancels. Exit requires S3 block then clear, assumes movement was forward. Sensor filters require five stable millisecond samples on real hardware.
9. Gate closure is inhibited while its detection zone is occupied; detected obstruction during closing reopens the command. This is miniature-model demonstration logic, not a certified personnel/vehicle safety controller.
10. Second distinguishable entrance-zone occupation after an authorised passage triggers an alarm; an ambiguous entrance sequence also alarms. S1 does not reliably distinguish touching/zero-gap vehicles. A repeat KEY1 by itself is no longer treated as tailgating; SW1 remains the onboard simulated alarm. Physical uncertain movement requires recovery.
11. Physical position feedback intentionally omitted. LED and HEX indications reflect commanded positions only. A stopped/disconnected servo cannot be recognised; calibrate the nominal close-settle delay and pulse widths.
12. SW9 opens both, cancels pending/uncompleted authorisations, preserves committed ticket records, and clearing SW9 enters recovery. Operator must reconcile against physical vehicles. In recovery with clear detection zones, select a confirmed-departed active ticket and press KEY2 to remove it without a new fee or gate transaction; repeat if needed. KEY3 confirms reconciliation and starts nominal close settling, returning to normal only when clear; obstruction reopens and requires another confirmation. KEY1 has no normal effect. If unrecorded cars entered, return them outside under operator supervision; if impossible to reconcile, empty and verify the model before KEY0 reset. Do not falsely confirm records. This is manual recovery, not automatic emergency tracking.
13. Servo frame command latched only at frame boundary, reset disables pulses. Default 20 ms frame, 1 ms closed, 2 ms open; adjust constants after motor testing. Gate command duration is not physical travel time.
14. Passive buzzer 2 kHz carrier: closing 200 ms ON/800 ms OFF, alarm/recovery 125 ms ON/125 ms OFF, emergency continuous; highest-priority condition wins.
15. LEDR5 derived from both bay counts and kept active in standby, LEDR6 reserved for alarm.

## Suggested board-only checks (SW8=0 at reset)

1. Reset: HEX5=A, HEX4=5, LEDR1 and LEDR3 on, fee blank.
2. Visitor: SW0=0, KEY1, ticket 00, countdown 5; after 5 s plus ~0.5 s closing settle free visitor bays decrease to 9. VIP: SW0=1, KEY1, first ticket 10 and VIP availability becomes 4.
3. Select an active ticket on SW5:2 and KEY2. Fee displayed during exit; after virtual passage the correct class availability increases and fee clears. Invalid ID 15 and unused IDs denied. SW0 does not affect exit class.
4. Enter two cars separated by 10+ seconds, exit different IDs; check independent duration charges and correct ID reuse. For 135 s actual duration from completed virtual entry, expect RM15.
5. While entry open, select a different already active ticket then KEY2. Change ID switches; after entrance closes, saved ID must be used. Press both KEY1/KEY2 when idle and valid: exit first, then retained entry.
6. Fill all 10 visitor and 5 VIP bays; confirm FULL remains LEDR5 ON after standby. KEY2 valid wakes and releases corresponding bay. No need to wait for 15 separate cars physically during initial board-only test.
7. Press KEY1 while not full, toggle SW1 on during entry: alarm. Clear with KEY3 after nominal settle. No aborted virtual entry consumes a ticket.
8. Turn SW9 on during transaction: both commands open, alarm. Turn off: r recovery. For a verified still-accurate ledger press KEY3. For verified departed ticket select it and KEY2 in recovery, then KEY3 when reconciled. Do not reset occupied car park.
9. Confirm normal standby inactivity does not stop timestamps and HEX blanks except essential LEDs (FULL/alarm are LEDs).
10. In a separate physical lab session, check active-low sensor levels and lane sequence, no-passage cancellation, obstruction hold, second entrance occupation, recovery, servo calibration and distinct buzzer patterns. Model tests need the actual selected components.

## Simulation

With the eight supplied files and unchanged ai_sensor_uart.v in the same directory:
```sh
iverilog -g2012 -s tb_top_carpark -o sim_core top_carpark.v clk_input_cond.v carpark_core.v core_fsm.v bay_counter.v display_driver.v ext_actuators.v ai_sensor_uart.v tb_top_carpark.v
vvp sim_core
```
Alternative (tested tool):
```sh
verilator --binary --timing -Wno-fatal --top-module tb_top_carpark top_carpark.v clk_input_cond.v carpark_core.v core_fsm.v bay_counter.v display_driver.v ext_actuators.v ai_sensor_uart.v tb_top_carpark.v
./obj_dir/Vtb_top_carpark
```
SIM_MODE=1 accelerates millisecond pulses to 2 system-clock cycles, but keeps 1000 logical ms per logical second and leaves original AI SIM_MODE timing. Do not use it on the board. See tests/TEST_RESULTS.txt. The testbench is a simulation source only.

## Known limitations and pending work

- No Quartus compilation or physical FPGA test is claimed. Confirm actual Quartus device/board revision, fitter/timing report, and external sensor wiring. Current QSF not available as a local file so only add verified new pin assignments.
- The physical model uses manually moved toy cars; 3 sensor sets do not give directional verification at exit or reliable zero-gap tailgate detection; no position feedback or certified safety functionality.
- AI code still has all previously discussed issues. It is unchanged, and its activation remains overall occupancy-based; AI standby refinements are postponed. UART regression checks simulated default readings and A/M response only, not real ultrasonic accuracy, Python inference or actual Bluetooth.
- One pending slot, not a multi-car queue. Requests beyond its capacity need to be retried. Reset erases tickets and timestamps; no nonvolatile persistence. Recovery requires an operator.
- Sensor input polarity and sensor spacing/height must be tested. Do not enable sensor mode before connecting valid inputs. No claim of measured energy savings.
- Source snapshot date predates possible new GitHub edits. Compare files against your current branch. Do not merge blindly if a teammate changed shared modules.

## Sources for the three new pin assignments

Terasic DE1-SoC User Manual, GPIO_0 table (Rev. F):
https://community.altera.com/t5/s/jgyke29768/attachments/jgyke29768/fpga-device/73098/1/DE1-SoC_User_manual_revf.pdf#page=30

## Suggested Git workflow

Review the changes, then stage only the files actually changed, including the QSF if edited.
```sh
git status
git diff
git diff -- ai_sensor_uart.v generate_dataset.py parking_data.csv train_ai.py run_parking_ai.py
git add top_carpark.v clk_input_cond.v core_fsm.v bay_counter.v carpark_core.v display_driver.v ext_actuators.v tb_top_carpark.v
git commit -m "Refine car park control, ticket fees, gate sensing and standby"
git push -u origin HEAD
```
If you modified the existing QSF, stage it too before committing. Open a pull request only after Quartus and physical hardware checks. Do not commit generated sim binaries, VCDs, Quartus db or output_files.
