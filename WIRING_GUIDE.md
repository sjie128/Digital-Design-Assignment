# Group 12 — electronics assembly and connections
## Read before powering
Use a lab current-limited supply / regulated low-voltage source, correct module datasheets and technician supervision. All electronics must be connected with supplies OFF. The board has an onboard supply and a separate 40-pin JP1 GPIO header. GPIO logic is 3.3 V, not 5 V. The 5 V power pin is NOT a logic signal and is NOT the external servo power connection in this design. Do not join external +5 V to JP1 +5 V or +3.3 V. Join grounds only. Disconnect external components during the first FPGA programming. Check the pin 1 marking, board revision and schematic rather than relying on header direction in text. On a powered but unconfigured board some signals can float; power down or disconnect moving/load hardware during reprogramming and test only in a miniature model. Keep fingers/objects clear of moving arms. No real-car or personnel safety validation.

## JP1 physical pin reference
These are connector pin numbers; PIN_AC18 etc are Quartus FPGA ball names, not breadboard coordinates. Each row below is odd pin and adjacent even pin. Rotate your view to match the actual pin-1 silk marking.

| Odd physical pin | Signal | Even physical pin | Signal |
|---:|---|---:|---|
| 1 | GPIO0 — Entry servo PWM | 2 | GPIO1 — Exit servo PWM |
| 3 | GPIO2 — Buzzer control | 4 | GPIO3 reserved |
| 5 | GPIO4 reserved | 6 | GPIO5 reserved |
| 7 | GPIO6 reserved | 8 | GPIO7 reserved |
| 9 | GPIO8 reserved | 10 | GPIO9 reserved |
| 11 | Board 5 V (leave unconnected) | 12 | GND |
| 13 | GPIO10 reserved | 14 | GPIO11 reserved |
| 15 | GPIO12 reserved | 16 | GPIO13 — S1 OUT |
| 17 | GPIO14 — S2 OUT | 18 | GPIO15 — S3 OUT |
| 19 | GPIO16 — Entry green | 20 | GPIO17 — Entry red |
| 21 | GPIO18 — Exit green | 22 | GPIO19 — Exit red |
| 23 | GPIO20 — Amber warning | 24 | GPIO21 — Red alarm |
| 25–28 | Unused GPIO22–25 | | |
| 29 | Board 3.3 V | 30 | GND |
| 31–40 | Unused GPIO26–35 | | |

| Function | Quartus port | FPGA pin | JP1 |
|---|---|---|---:|
| Entry servo signal | GPIO_0[0] | AC18 | 1 |
| Exit servo signal | GPIO_0[1] | Y17 | 2 |
| Buzzer control | GPIO_0[2] | AD17 | 3 |
| S1 OUT | GPIO_0[13] | AE16 | 16 |
| S2 OUT | GPIO_0[14] | AF16 | 17 |
| S3 OUT | GPIO_0[15] | AG17 | 18 |
| Entry green | GPIO_0[16] | AA18 | 19 |
| Entry red | GPIO_0[17] | AA19 | 20 |
| Exit green | GPIO_0[18] | AE17 | 21 |
| Exit red | GPIO_0[19] | AC20 | 22 |
| Amber | GPIO_0[20] | AH19 | 23 |
| Red alarm | GPIO_0[21] | AJ20 | 24 |

References: Terasic DE1-SoC manual 2019, tables 3-5 through 3-11 (https://hps.hs-regensburg.de/scm39115/homepage/education/labs/Lab_ElectronicBoards/DE1-SoC_UserManual.pdf), GPIO header physical pin map (https://community.altera.com/t5/s/jgyke29768/attachments/jgyke29768/fpga-device/53884/1/DE1-SoC_GPIOPinMap.pdf). 5 V/3.3 V header power rail current ratings are NOT per-GPIO current ratings. Check actual revision.

## 1. Power distribution first
Use a separate regulated 5 V supply ONLY for motors rated for 5 V, and a verified rated buzzer if appropriate. Choose current capacity above the combined servo stall/peak current plus buzzer and margin; e.g. a 5 V 3 A supply is a possible choice for two small servos only after checking their specified current. No external +5 V on any FPGA GPIO or board power rail. For servo current use suitably rated wires and a distribution block; avoid sending high motor current through the FPGA header or flimsy/unknown breadboard rails. Ground reference links to JP1 pin 12 or 30, and external supply negative, motor ground, buzzer driver source and IR/LED ground all connect to that common reference. Route motor power return directly back to external supply instead of through FPGA wiring.
- Suggested 470–1000 uF electrolytic rated >=10 V across external 5 V and ground near servo distribution; positive leg +5 V, negative band GND. Optional 100 nF ceramic close to each supply connection for high-frequency noise. Check supply guidance regarding added capacitance. Neither capacitor goes in series with power or on a PWM signal. Capacitors help supply dips, not insufficient supply current.
- 3.3 V rail (JP1 pin 29) powers verified 3.3 V IR modules, within header supply current rating. Confirm rail voltage/polarity and module rating before connection.
- No capacitor is necessary for each ordinary external LED.

## 2. Six external LED circuits (all active-HIGH)
Use ordinary low-current/high-efficiency indicator LEDs appropriate for a 3.3 V signal. Each LED gets its OWN 1 kOhm resistor. Long leg is usually anode, short leg / flat side usually cathode; confirm actual part if legs trimmed. Resistor has no polarity. In a breadboard use separate connected rows for both resistor ends and the LED legs, not the same row across resistor.
```
JP1 signal (19,20,21,22,23 or 24) -- 1 kΩ -- LED anode |>| cathode -- GND rail
JP1 pin 12 or 30 ----------------------------------------------- GND rail
```
Repeat independently: pin 19 green, 20 red, 21 green, 22 red, 23 amber, 24 red. Not one shared resistor! For Vf=2.0 V, I approximately (3.3-2.0)/1000=1.3 mA. A 1 kΩ resistor limits the maximum possible current to 3.3 mA even for a shorted LED, generally suitable for small indicators; verify I/O rating, LED forward voltage and brightness. If a high-Vf green LED is too dim, select a low-current/high-efficiency lower-Vf LED, not an arbitrary smaller resistor. No transistor necessary for this low-current circuit. For a higher-current lamp/strip use a properly rated driver, not direct GPIO. All on/off lamps represent commands; green does not guarantee physical clearance.

## 3. Two 3-wire positional servo motors (not continuous rotation)
Common colours: red = supply positive; brown/black = ground; orange/yellow/white = PWM signal. Confirm actual model's wiring and 5 V rating.
| Wire | Entry servo | Exit servo |
|---|---|---|
| Signal | JP1 pin 1 | JP1 pin 2 |
| Red supply | External regulated servo-rated +5 V | External regulated servo-rated +5 V |
| Ground | External negative/common ground | External negative/common ground |
If the servo does not accept 3.3 V logic pulses, add a compatible non-inverting logic buffer/level converter rated for this PWM, not direct 5 V back into FPGA. No series power resistor for servos: it causes voltage drop. No extra transistor required for a standard RC servo input, as its driver is internal. Do not power the motors via FPGA GPIO. Start unloaded with arm/horn removed and a known-safe Pulse Width per motor datasheet. Set ENTRY_CLOSE_US/OPEN_US or EXIT_CLOSE_US/OPEN_US individually in top_carpark.v if mechanical range differs. Factory defaults 1000/2000 us are preliminary, not guaranteed safe for every servo. Measure the slower closing motion, adjust CLOSE_SETTLE_MS (default 500), then attach lightweight arm and recheck. Red/green LEDs show command, not angle.

## 4. Three digital reflective IR modules
Assuming modules work at 3.3 V and produce compatible OUT signals, connect each VCC to JP1 29 (3.3 V), each GND to common GND, each DO/OUT to respective pins 16,17,18. If a module has AO and DO, use DO, not analog AO. Confirm actual pin labels and voltage before powering; never rely on colours/order. First leave OUT disconnected and measure DC voltage in clear and detected states with multimeter (black COM to ground, red V to OUT). Typical active-low: clear HIGH, car LOW. Use active-high parameter only if all sensors are verified active-high. If a 5 V module or 5 V output is unavoidable, design a suitable 3.3 V level conversion for its actual output type (push-pull or open drain, pullups) before connecting; do not guess resistor values or connect unverified output. Add 100 nF near each VCC/GND if noisy and module lacks local bypass.
Placement: S1 before the entry barrier, S2 after it, both sensing across the road from the side opposite the servo. Start S1/S2 sensing-zone separation about 3 cm for a 7 cm car, sensor centre ~1.5 cm from barrier plane on each side. Actual car body length, beam width and angle determine spacing. Ensure the car is detected by at least one sensor while it is under the arm; BOTH sensors detect the SAME car simultaneously during the sequence. Set height so the plastic body reflects IR, avoid the moving arm and wheels as sole target. Exit S3 covers barrier crossing zone (one sensor cannot determine direction). Temporarily mount and calibrate sensitivity. Test all car colours, distance, ambient lighting and neighbouring sensor interference. In diagnostic project LEDR0/1/2 = filtered S1/S2/S3; LEDR3/4/5 = synchronized occupied before filter; LEDR6/7/8 = raw logical levels; LEDR9 = reset released. Motors/buzzer disconnected in diagnostic mode. Sequence via LEDR[2:0] where S1 is bit0, S2 bit1: 000 -> 001 -> 011 -> 010 -> 000.

## 5. Buzzer circuit — identify your actual buzzer first!
A 1 kOhm series resistor is not a universal protection circuit. It limits current but may make a magnetic buzzer too quiet and does not protect an FPGA from inductive flyback. Check whether yours is active (sounds with rated DC), passive (needs frequency), magnetic coil or piezoelectric element, part number, voltage and current. Do not test with an arbitrary DC voltage.
Preferred build if purchasing: a 5 V rated passive magnetic transducer whose datasheet supports ~2 kHz and the applied 50% PWM, driven using a 3.3 V logic-level low-side N-channel MOSFET rated for the load. Alternatively use a suitable rated active module and set BUZZER_ACTIVE=1; the default passive setting is 0. If your present 3-pin module has a built-in driver, check actual IN logic and active polarity before connecting; the FPGA signal is active HIGH.
### Buzzer identification test (C08a)
1. Disconnect both buzzers from FPGA and from the motor supply. Inspect part number, + marking, rated voltage/current and datasheet. Active/indicator/internally driven means built-in oscillator; passive/transducer/externally driven means requires waveform. The sticker, case colour, number of leads and leg length are not reliable type identifiers.
2. For a two-pin device, if the datasheet permits DC excitation/testing, use a separate adjustable current-limited lab DC supply. Output OFF while wiring: supply positive -> buzzer marked positive, buzzer negative -> supply negative. Set verified rated operating voltage and a current limit appropriate for the specified load. Briefly enable for at most about one second, then OFF. Do not exceed ratings, apply unverified 5 V, or energize a coil with continuous DC if forbidden by its datasheet. If ratings are unknown, stop and identify part first. A sustained tone with correct steady DC is evidence of active buzzer; a click/silence is not proof of passive. Some active devices will not start below rated voltage/current.
3. If not already identified, use a correctly rated square-wave/pulse driver at the datasheet frequency (2 kHz if supported), with the appropriate coil flyback or piezo discharge circuit as described below. A passive transducer sounds when driven appropriately but does not sustain sound with allowed steady DC. If neither test yields sound, the device may be faulty, underdriven, miswired or incompatible; mark inconclusive instead of guessing. Three-pin modules require their own VCC/GND and input-level/active-polarity wiring per datasheet, not this two-pin test. Do not use FPGA GPIO as the power source.
4. Record both results separately. In top_carpark.v use BUZZER_ACTIVE=0 for externally driven passive or 1 for compatible active-high DC-switched buzzer, then recompile. Keep one tested buzzer as spare. The parameter changes the signal, not electrical drive requirements.
Reference: PUI Audio drive circuit guide https://puiaudio.com/wp-content/uploads/2025/02/New-Audio-Buzzers.pdf .

### Example for a verified 5 V passive magnetic buzzer (not for unidentified parts)
```
 EXTERNAL +5 V ----+---- buzzer (+)
                  |         buzzer (-) ----+---- MOSFET drain (D)
                  |                        |
                  +-----|<|----------------+
                    cathode/stripe to +5 V (flyback diode)
 JP1 pin 3 --- 220 Ω ---- gate (G)
                            |
                           10 kΩ
                            |
 GND -----------------------+--------------- MOSFET source (S)
```
- Use MOSFET explicitly specified to switch the buzzer current with gate at 2.5–3.3 V (not merely a low Vgs threshold). Buy breakout or verify pin order from specific datasheet. Choose voltage/current ratings and low on resistance suitable for load. 220 Ω in series gate reduces transient current, 10 kΩ gate-to-ground keeps it off if FPGA signal floats. No 1 kΩ in series with the buzzer power path unless its datasheet calls for it.
- Flyback diode (e.g. appropriately rated Schottky 1N5819 for a suitable small load; select based on current/voltage and driver requirements) reverse-biased across magnetic coil. Cathode stripe +5 V, anode drain. It clamps inductive voltage; reversed orientation would short the supply. Buzzer + to its rated supply, - to MOSFET drain, ground common.
- A verified low-current passive piezo rated for 3.3 V can instead use GPIO -> 1 kΩ -> piezo -> GND if its electrical rating is compatible with GPIO and acoustic output acceptable. For a 5 V piezo on the external transistor driver, use the manufacturer's recommended discharge resistor across the piezo, not a magnetic flyback diode (example starting value 10 kΩ only if compatible with capacitance and frequency). Active devices with internal electronics follow their specific datasheet. Do not install both driver types blindly.
- A BJT (NPN) is an alternative if current/forced gain/base resistance are sized for the actual buzzer and GPIO; MOSFET preferred here. No arbitrary BJT base resistor can be guaranteed safe for an unknown load. 
- Only one buzzer output exists. One buzzer installed, other spare. Don't connect two directly in parallel.
- Reference: CUI Devices Buzzer Basics, application circuits for magnetic and piezo transducers https://media.digikey.com/pdf/Application%20Notes/CUI%20Application%20Notes/Buzzer_Basics.pdf; Murata explanation of piezo vs magnetic driving https://www.murata.com/en-sg/support/faqs/sound/sounder/char/sch0007 .

## 6. Procurement / quantity (non-AI branch)
| Item | Final qty | Notes |
|---|---:|---|
| DE1-SoC + board power adapter + USB-Blaster data cable | 1 set | Lab board |
| 3.3 V-compatible digital IR obstacle sensors | 3 | S1,S2,S3 |
| Positional servo, verify voltage + signal | 2 | You already have one, buy one more if compatible |
| Buzzer | 1 installed + 1 spare | You already have two; identify type before deciding driver |
| Red LEDs | 3 | Two gate + alarm |
| Green LEDs | 2 | Two gate open |
| Amber LED | 1 | Closing warning |
| 1 kΩ resistors | 6 + 4 spare | Individual LED current limit; additional 1 if piezo circuit selected |
| 220 Ω resistor | 1 | MOSFET gate, if driver selected |
| 10 kΩ resistor | 1 + 2 spare | MOSFET gate pulldown; additional piezo discharge only if specified |
| 3.3 V logic-level N-MOSFET / breakout | 1 | For transistor-driven buzzer |
| Flyback diode | 1 if magnetic coil | Select rating; not required for plain piezo |
| External regulated servo-rated supply | 1 | Current based on both servo stall ratings; 5 V if rated |
| 470–1000 µF electrolytic, >=10 V for 5 V rail | 1–2 | Recommended local bulk decoupling |
| 100 nF ceramic | 4–6 | Optional local bypass |
| Level-shifter/buffer | As needed | Only if actual sensor or servo logic requires it |
| Breadboard | 1–2 | LEDs/low-current signals; power distribution rated for motor load |
| Female-to-male jumper wires | ~40 | FPGA header to breadboard |
| Male-to-male jumper wires | ~20 | Breadboard |
| Female-to-female jumper wires / servo extensions | ~10 or as needed | Module connections |
| Power distribution connectors | 1–2 | Sized for servo load |
| Multimeter | 1 | Voltage/continuity; use lab oscilloscope if available |
| 15-bay model (10 visitor, 5 VIP), light arms, small cars | 1 | Manual car movement |
No ultrasonic sensors, Bluetooth module, external UART adapter, AI host or 15 individual bay sensors required. If a component part number is unknown, mark the respective wiring as NOT VERIFIED until measured/datasheet checked.
