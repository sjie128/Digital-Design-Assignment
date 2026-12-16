import sys
import numpy as np
import pandas as pd
import serial

def generate_synthetic_database(filename="parking_data.csv", samples=600):
    rng = np.random.default_rng(42)
    rows = []

    for _ in range(samples):
        lat_cmd = rng.choice([0, 1, 2])  # 0=Aligned, 1=Move Left, 2=Move Right
        lon_cmd = rng.choice([0, 1, 2])  # 0=Aligned, 1=Move Forward, 2=Move Backward

        if lat_cmd == 0:
            base_left = rng.uniform(27.0, 33.0)
            base_right = 60.0 - base_left
        elif lat_cmd == 1:
            base_left = rng.uniform(36.0, 52.0)
            base_right = 60.0 - base_left
        else:
            base_left = rng.uniform(8.0, 24.0)
            base_right = 60.0 - base_left

        skew = rng.uniform(-3.5, 3.5)
        d_lf = np.clip(base_left + skew / 2.0 + rng.normal(0, 0.5), 2.0, 95.0)
        d_lr = np.clip(base_left - skew / 2.0 + rng.normal(0, 0.5), 2.0, 95.0)
        d_right = np.clip(base_right + rng.normal(0, 0.5), 2.0, 95.0)

        if lon_cmd == 0:
            d_rear = rng.uniform(18.0, 26.0) + rng.normal(0, 0.5)
        elif lon_cmd == 1:
            d_rear = rng.uniform(5.0, 16.0) + rng.normal(0, 0.5)
        else:
            d_rear = rng.uniform(28.0, 55.0) + rng.normal(0, 0.5)

        rows.append([round(d_lf, 1), round(d_lr, 1), round(d_right, 1), round(d_rear, 1), lat_cmd, lon_cmd])

    df = pd.DataFrame(rows, columns=["d_lf", "d_lr", "d_right", "d_rear", "lat_cmd", "lon_cmd"])
    df.to_csv(filename, index=False)
    print(f"Saved {len(df)} training samples to {filename}")

def collect_live_samples(com_port, filename="parking_data.csv"):
    ser = serial.Serial(com_port, 9600, timeout=1)
    print(f"Reading live FPGA sensors on {com_port}. Enter labels: lat(0=OK,1=L,2=R) lon(0=OK,1=Fwd,2=Back), or 'q' to quit.")
    records = []
    while True:
        raw = ser.readline().decode("utf-8", errors="ignore").strip()
        if raw.startswith("S,"):
            parts = raw.split(",")
            if len(parts) == 5:
                vals = [float(x) for x in parts[1:]]
                cmd = input(f"Sensors LF={vals[0]}, LR={vals[1]}, R={vals[2]}, Rear={vals[3]} -> Label (e.g. '2 0'): ")
                if cmd.lower() == "q":
                    break
                lat_c, lon_c = map(int, cmd.split())
                records.append(vals + [lat_c, lon_c])
    if records:
        new_df = pd.DataFrame(records, columns=["d_lf", "d_lr", "d_right", "d_rear", "lat_cmd", "lon_cmd"])
        new_df.to_csv(filename, mode="a", header=False, index=False)
        print(f"Appended {len(records)} real samples to {filename}")

if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--live":
        collect_live_samples(sys.argv[2])
    else:
        generate_synthetic_database()