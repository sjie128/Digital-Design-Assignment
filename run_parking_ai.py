import time
import joblib
import numpy as np
import serial

FPGA_COM_PORT = "COM4"   # USB-to-TTL serial port connected to DE1-SoC GPIO_0[3:4]
BT_COM_PORT   = "COM6"   # Windows Outgoing Bluetooth COM port paired to your phone
SPEECH_DELAY  = 2.5      # Seconds between repeated voice reminders

LAT_MSG = {0: "", 1: "Move left a bit. ", 2: "Move right a bit. "}
LON_MSG = {0: "", 1: "Move forward a bit.", 2: "Move backward a bit."}

def connect_bluetooth(port):
    try:
        bt = serial.Serial(port, baudrate=9600, timeout=0.5, write_timeout=0.5)
        print(f"[Bluetooth] Connected automatically to phone on {port}")
        return bt
    except serial.SerialException:
        return None

def main():
    model = joblib.load("parking_nn_model.pkl")
    scaler, nn_lat, nn_lon = model["scaler"], model["nn_lat"], model["nn_lon"]

    fpga = serial.Serial(FPGA_COM_PORT, 9600, timeout=0.2)
    print(f"[FPGA] Listening to DE1-SoC on {FPGA_COM_PORT}...")

    bt = connect_bluetooth(BT_COM_PORT)
    last_msg = ""
    last_spoken = 0.0

    while True:
        if bt is None or not bt.is_open:
            bt = connect_bluetooth(BT_COM_PORT)
            if bt is None:
                time.sleep(1.0)

        line = fpga.readline().decode("utf-8", errors="ignore").strip()
        if line.startswith("S,"):
            parts = line.split(",")
            if len(parts) == 5:
                try:
                    features = np.array([[float(parts[1]), float(parts[2]),
                                          float(parts[3]), float(parts[4])]])
                    X_norm = scaler.transform(features)

                    lat_cmd = int(nn_lat.predict(X_norm)[0])
                    lon_cmd = int(nn_lon.predict(X_norm)[0])

                    if lat_cmd == 0 and lon_cmd == 0:
                        voice_text = "Aligned properly. Stop now."
                        fpga.write(b"A")
                    else:
                        voice_text = (LAT_MSG[lat_cmd] + LON_MSG[lon_cmd]).strip()
                        fpga.write(b"M")

                    now = time.time()
                    if voice_text != last_msg or (now - last_spoken) >= SPEECH_DELAY:
                        print(f"[Voice -> Phone]: {voice_text}")
                        if bt and bt.is_open:
                            try:
                                bt.write((voice_text + "\n").encode("utf-8"))
                            except serial.SerialException:
                                print("[Bluetooth] Connection lost. Reconnecting...")
                                bt.close()
                                bt = None
                        last_msg = voice_text
                        last_spoken = now

                except ValueError:
                    pass

if __name__ == "__main__":
    main()