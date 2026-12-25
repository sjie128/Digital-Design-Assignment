# Group 12 — final lab test checklist (standalone, no AI)
Record actual outputs, PASS/FAIL, date, photos and notes for each check. Do not mark a hardware test passed because software simulation passed. Use board-only SW8=0 before KEY0 reset, physical SW8=1 before KEY0 reset. Other switches OFF unless specified. Only reset when model is verified empty, arms unobstructed and supply/wiring safe. Wait until gate countdown AND nominal ~0.5 s settle are complete except where the test explicitly sends a busy-time request. SW5:2 binary ticket selection = SW5 MSB (8), SW4 (4), SW3 (2), SW2 LSB (1). Set switches before KEY2. For sequential independent cases reset when empty or retain correct ledger, as instructed.

## A. Quartus and board-only regression — external hardware disconnected
| ID | Procedure | Expected | Actual/pass/fail |
|---|---|---|---|
| A01 | Open group12_standalone.qpf (root), verify 7 root design files, top_carpark, correct device, SDC and no AI/testbench sources. Compile. | Full compilation successful; inspect critical warnings and timing incl 50 MHz. | |
| A02 | Program generated SOF. SW8=0, SW9=0, KEY0. | HEX5=A, HEX4=5, fee blank, LEDR1/3 ON, no alarm. | |
| A03 | SW0=0, KEY1 once; observe HEX0 and HEX3:2. | E, ID 00, count 5..0, LEDR0 ON. Visitor count stays A until virtual passage at expiry then 9. | |
| A04 | During A03 inspect 5,4,3,2,1 seconds; wait until settling done. | LEDR4 off initially, on final 2 s, off when normal closing starts; LEDR1 ON after close command. | |
| A05 | SW0=1, KEY1. | First VIP ticket 10, VIP availability 4 after commit; visitor unchanged. | |
| A06 | SW6=1, preview IDs 0,9,10,14,15. | 00,09,10,14,-- (15 invalid); no counts changed. | |
| A07 | With 00 and 10 active select 15, KEY2 then select inactive 01, KEY2. | d denied, both gates closed; no ticket/bay change. | |
| A08 | SW0=1 or 0 arbitrary, select ID00, KEY2. | Exit gate only, fee computed, LEDR2, o and countdown. At virtual completion visitor restored A; VIP not changed. | |
| A09 | SW6=0, exit ID10. | Correct VIP bay restored; fee clears after exit settle. | |
| A10 | Enter visitor again (KEY1). | ID00 reused without reset after previous exit. | |
| A11 | Keep ID00 inside; enter another visitor after a suitable delay. | ID01, separate entry time. | |
| A12 | Exit recent car ID01 soon after its confirmed entrance; exit older car ID00 later. | Recent car has smaller charge with suitable separated durations; no shared fee timer. | |
| A13 | Run below tariff timing cases B01–B10. | Correct fee boundaries (± human stopwatch tolerance); use exact simulation for boundary confirmation. | |
| A14 | With a car inside and no requests for >15 s. Exit using its valid ID afterward. | Onboard HEX blanks, normal LEDs off; ticket retained, time continues and exit wakes. | |
| A15 | Fill all 10 visitor slots in separate completed KEY1 cycles. Request another visitor. | Visitor count 0 and d; VIP 5, not entire full. | |
| A16 | Fill 5 VIP slots; request another VIP. | Entire full, LEDR5 ON, no further entries; turn SW6 OFF to view FULL when idle. | |
| A17 | Wait >15 s while full. Exit valid visitor ID. | HEX blank in standby but LEDR5 stays on until a confirmed exit releases a bay and wakes board. | |
| A18 | With at least one active ticket, issue valid KEY2 and KEY1 concurrently (hold both briefly), class SW0 chosen. | Valid exit wins, one entry saved; exit then entry sequentially; no concurrent ordinary openings. | |
| A19 | While entry busy, select another active ID and press KEY2. Change selector to 15 before cycle completes. | Pending exit uses originally selected active ticket, correct class; request time frozen. | |
| A20 | While exit busy, set VIP SW0=1 and press KEY1, switch SW0 off before pending entry executes. | Pending entry still VIP (if available). | |
| A21 | During first entry press KEY1 twice more; wait for finish. | Only one ticket/bay consumed; no same-lane queue, not itself anti-tailgating. | |
| A22 | SW1=0, start an entry then toggle SW1=1; wait >0.5 s, turn SW1 back off, press KEY3. | A, LEDR6; aborted virtual entry doesn't consume ticket. Clear returns normal. | |
| A23 | With active records start entry and retain pending exit, turn SW9 ON. | Both open commands, alarm; pending/uncompleted operation canceled; active records retained. | |
| A24 | Switch SW9 OFF, press KEY1. Then verify all remaining records match cars and press KEY3. | r recovery, no normal entry; both gates initially open, after confirmed recovery settle normal. | |
| A25 | Create 2 active tickets. SW9 ON, assume one physically evacuated; SW9 OFF. Select only verified departed ticket, press KEY2 in recovery. | Departed ID released and availability increases without fee; retained ticket stays active. Press KEY3 only when correct records. | |
| A26 | Exit the other retained ticket normally after recovery. | Fee includes parking duration during emergency/recovery. | |
| A27 | During normal exit while fee visible, switch SW9 ON before passage confirmation. Switch OFF, reconcile. | Fee quote clears; ticket remains if uncommitted, can be waived only by verified recovery departure. | |
| A28 | SW8 toggle ON without reset during board-only operation. | Board-only continues; SW8 latched. Return OFF before next reset. | |

## B. Tariff verification using stopwatch (board-only)
One real second = one parking hour. Start stopwatch when availability actually decreases at confirmed virtual passage (not when KEY1 pressed). For each row create fresh ticket in an empty/reconciled model; request exit after targeted real elapsed interval (not after countdown ends). Choose times safely away from boundaries when timing by hand. Press KEY2 before timer ends; fee is frozen at KEY2. To test <1 s, be ready to select the ID just as 0.5 s nominal closing settle completes. Exact millisecond boundaries are covered by testbench and not reliably achievable manually.
| ID | Target duration after confirmed entry | Expected charge | Actual/pass/fail |
|---|---:|---:|---|
| B01 | ~0.8 s, after close-settle | RM2 | |
| B02 | ~1.5 s | RM3 | |
| B03 | ~3.5 s | RM5 | |
| B04 | ~6.5 s | RM8 | |
| B05 | ~15 s | RM8 | |
| B06 | ~23.5 s | RM8 | |
| B07 | ~24.5 s | RM10 | |
| B08 | ~30.5 s | RM16 | |
| B09 | ~48.5 s | RM18 | |
| B10 | ~135 s | RM48 | |
| B11 (optional display range) | ~289.5 s = 12 full days + 1.5 h | RM99 | |
| B12 (optional overflow indication) | ~290.5 s = 12 full days + 2.5 h | HI, internal RM100 | |
For reports, exact reference table: 0–1000 ms RM2; 1001–2000 RM3; 6000 RM7; 6001–24000 RM8; 24001–25000 RM10; 30000 RM15; 30001–48000 RM16; 48001–49000 RM18. No additional charge at exactly 24h/48h until next millisecond. 135 seconds RM48. SW6 ON returns selected ID after exit; OFF blanks fee when idle. Avoid falsely reporting 1 s quantization errors caused by human pressing delay.

## C. Electronics — connect in stages after A passes
| ID | Procedure | Expected | Actual/pass/fail |
|---|---|---|---|
| C01 | Power OFF. Verify JP1 pin 1 orientation, identify all components and motor/buzzer specifications. Check no shorts, separate supply positives / common grounds. | Correct wiring and voltage ratings confirmed before power. | |
| C02 | Power board, measure board 3.3 V and ground (pins 29/30). Check separate motor supply unloaded, ground reference. | Correct polarity and rated voltages. | |
| C03 | With power off connect LEDs through 6 independent 1 kΩ resistors; program standalone with SW8=0. Reset. | Both external red gate LEDs ON only. | |
| C04 | KEY1 first ~3 s, final ~2 s, close. | Entry green on/red off; exit red on; amber on final 2 s; after close entry red on and other warnings off. | |
| C05 | Select used ticket, KEY2. | Exit green replaces exit red; amber final 2 s; returns both reds at close. | |
| C06 | Wait >15 s normal standby. | External red gate lamps stay ON; amber/greens/alarm OFF. Board nonessential indicators blank. | |
| C07 | Trigger SW1 during entry; then clear appropriately. | External red alarm ON with LEDR6; no fault after proper clearance. | |
| C08 | SW9 ON/OFF; KEY3 after recovery verified. | Emergency and recovery red alarm ON, both open-command greens until recovery close, then ordinary red lights. | |
| C08a | Identify each buzzer separately, disconnected from FPGA. Verify part voltage, polarity, permitted excitation and current rating first. Use rated current-limited DC only if allowed; briefly apply power. If no sustained sound, test sound with datasheet-approved square-wave drive via suitable test driver. See WIRING_GUIDE. | Sustained sound on DC = active; sound only with alternating drive = passive. Silence alone inconclusive. Mark both buzzers individually; choose correct BUZZER_ACTIVE mode and driver. | |
| C09 | Inspect existing buzzer model/spec, connect the correct driver (WIRING_GUIDE), default passive or recompile active mode if applicable. First power with current limit. | No overcurrent, unexpected heating or GPIO backfeed. | |
| C10 | KEY1 / KEY2 closing intervals. | Buzzer sound ~200 ms, quiet ~800 ms repeated during warning. | |
| C11 | SW1 alarm then SW9 emergency, then recovery. | Alarm/recovery rapid intermittent (125/125 ms); emergency continuous sound; normal idle silent. | |
| C12 | Power OFF, connect entry servo external supply, common ground, PWM pin1; horn/arm detached. Reset, KEY1. | Smooth motion, open and close pulse accepted, no stall; monitor supply. | |
| C13 | Test second servo on pin2 with valid ticket KEY2. Calibrate each open/close pulse individually within rated range. | Correct direction and endpoints for each servo; light arms not forced into stops. | |
| C14 | Attach light arms; time actual settling, adjust CLOSE_SETTLE_MS then recompile if necessary. | Motion finishes before next ordinary gate command; no physical angle feedback assumed. | |
| C15 | With both motors and LEDs and buzzer, run emergency and recovery (both move). | Correct indicators/motion, supply stays within motor ratings, FPGA does not reset; stop if parts heat or supply dips excessively. | |

## D. IR sensor-only diagnostic and physical fit
Disconnect servo/buzzer before programming ir_diagnostic SOF. Start with three confirmed 3.3 V-compatible modules. Power off to connect/change. Set sensitivity, use actual miniature cars. 
| ID | Procedure | Expected | Actual/pass/fail |
|---|---|---|---|
| D01 | Measure each OUT voltage unconnected to FPGA in clear/detected case. Check polarity and common ground. | Compatible 3.3 V logical signals verified; active-low by default. | |
| D02 | Connect S1/2/3 to JP1 16/17/18; program diagnostic SOF, KEY0 reset, all clear. | LEDR0–2 OFF; active-low raw LEDR6–8 ON. | |
| D03 | Individually detect S1, S2, S3. | Respective filtered LEDR0,1,2 respectively ON only; raw signals corresponding inverse for active-low. | |
| D04 | Remove each car. | LED clears; no flicker with car stationary. | |
| D05 | Position S1 before gate and S2 after gate, opposite motor; move smallest car slowly across them. | LEDR0, then 0+1, then 1, then neither. Both detect same car during crossing; car under arm is covered. | |
| D06 | Repeat with all model vehicles, different colours, ambient lighting and adjacent sensors. | Stable sequence and no false detections; sensitivity/mounting adjusted. | |
| D07 | Place stationary car at each potential barrier obstruction position; manually move unpowered arm through its sweep to test detection geometry. | At least relevant sensor zone detects obstructing car; arm alone does not trigger. No claim of complete safety coverage outside tested geometry. | |
| D08 | Position S3 at exit zone, move car forward. | LEDR2 OFF->ON->OFF, stable; S3 covers barrier zone. | |
| D09 | Reopen MAIN QPF and reprogram MAIN SOF (not sensor diagnostic). Connect calibrated peripherals with supplies off. SW8=1 before reset. | Main normal HEX/ticket interface, physical sensing enabled. | |

## E. Complete physical model tests
| ID | Procedure | Expected | Actual/pass/fail |
|---|---|---|---|
| E01 | Set SW8=1 before KEY0, all clear and empty. SW0=0 KEY1, move car through S1-S2 correctly within five seconds. | Virtual timeout no longer counts; ticket activated and visitor count falls exactly when full passage finishes (even before countdown ends). Gate completes timer and settles. | |
| E02 | Repeat with SW0=1. | VIP ID 10 and VIP count drops; visitor unchanged. | |
| E03 | KEY1 but do not move car through sensors; all clear. | Gate closes after timer, count and available ID unchanged. | |
| E04 | KEY1, trigger S1 only then reverse so both clear. | No commit; normal expiration cancels. | |
| E05 | KEY1, stop car in detection zone past 5 s. | HEX0=0, gate stays open, entry green and amber, buzzer warns; no premature ticket mutation. Complete S1/S2 passage, clear then close, count once. | |
| E06 | Trigger an invalid order e.g. S2 before S1 during active entry (without physically risking arm). | A/LEDR6/external alarm; gate holds while affected zone blocked; uncertain passage may need r recovery. | |
| E07 | First car completes valid entry, while same gate cycle still active bring second separated car into sensor zone. | Alarm detects second distinguishable occupation; only first committed ticket, gate holds while blocked. No assertion of zero-gap tailgate detection. | |
| E08 | During E07 press KEY3 while zone blocked. Clear zone, wait >=0.5 s, KEY3. | Cannot clear blocked alarm. Once verified clear accepts alarm clear; if uncertain enters recovery. Return unauthorized car outside, reconcile then KEY3. | |
| E09 | Select a valid active ticket, KEY2; leave S3 clear. | Fee quoted, gate opens then closes; no release or payment/fee record automatically committed; fee display clears. | |
| E10 | Select same active ticket and KEY2. Move car across S3 until clear. | Actual exit verified; correct class bay released exactly once and ID reusable. | |
| E11 | Valid exit request, stop at S3 through 5 s. | Exit open holds, ticket stays active, amber warning continues. Complete passage; correct commit then close. | |
| E12 | During entry or exit close-settling, safely simulate a newly blocked zone using stationary target (not hands under moving arm). | Affected gate command reopens/alarms based on passage confirmation; no normal next grant until zone resolved. | |
| E13 | Valid opposite-lane request while other lane busy with physical passage. | Saved original ID/class; next gate only begins after previous settle; both verified transactions correct. | |
| E14 | Repeated KEY1 during entry with a single car. | No extra commit or queue. SW1 remains manual simulated alarm during active entry. | |
| E15 | Enable emergency during partial physical entry/exit; observe both gates. | Both gates commanded open, alarm priority, pending discarded, committed tickets retained. No normal ledger mutation from unconfirmed passage. | |
| E16 | Release emergency with S1/S2/S3 occupied; try KEY3. | r recovery, open commands remain; cannot resume until all relevant zones clear and operator reconciles. | |
| E17 | Verify evacuated active ticket, with all sensors clear select it and KEY2 in recovery; another ticket remains physically parked. | Departed ticket released without fee; still parked ID preserved. KEY3 confirms reconciliation then normal. | |
| E18 | While recovery closing, obstruct detection zone with safe target. | Reopen both and require another KEY3 after clear (no extra release). | |
| E19 | Wait >15s after transactions with car inside. | Standby as designed; sensors still conditioned, valid key wakes, no automatic unauthorized gate opening, clock continues. | |
| E20 | Only at verified empty model reset SW8=0 with sensors still installed; run board-only entry/exit. | Virtual passage mode works independently of sensors, manual SW1 backup functional. | |
| E21 | Recheck all 15 outlines, gates, cabling, LEDs, buzzer and stable supply; record continuous demo including full sequence, alarms and recovery. | Final verified standalone system; all failing/retest items documented before merging branch. | |

Total checklist items: 28 board/project, 12 tariff, 16 electrical, 9 diagnostic, 21 physical model (86 including optional cases). Tests that cannot be physically executed must remain pending/limited. The independent simulator test is not a substitute for this checklist.
