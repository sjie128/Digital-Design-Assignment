import joblib
import pandas as pd
from sklearn.model_selection import train_test_split
from sklearn.neural_network import MLPClassifier
from sklearn.preprocessing import StandardScaler
from sklearn.metrics import accuracy_score

df = pd.read_csv("parking_data.csv")
X = df[["d_lf", "d_lr", "d_right", "d_rear"]].values
y_lat = df["lat_cmd"].values
y_lon = df["lon_cmd"].values

X_train, X_test, y_lat_tr, y_lat_te, y_lon_tr, y_lon_te = train_test_split(
    X, y_lat, y_lon, test_size=0.2, random_state=42
)

scaler = StandardScaler()
X_train_s = scaler.fit_transform(X_train)
X_test_s  = scaler.transform(X_test)

# 3-Layer Neural Network: Input (4) -> Hidden (16 ReLU) -> Output (3 classes)
nn_lat = MLPClassifier(hidden_layer_sizes=(16,), activation="relu", max_iter=1000, random_state=42)
nn_lon = MLPClassifier(hidden_layer_sizes=(16,), activation="relu", max_iter=1000, random_state=42)

nn_lat.fit(X_train_s, y_lat_tr)
nn_lon.fit(X_train_s, y_lon_tr)

lat_acc = accuracy_score(y_lat_te, nn_lat.predict(X_test_s)) * 100
lon_acc = accuracy_score(y_lon_te, nn_lon.predict(X_test_s)) * 100

print(f"3-Layer NN Test Accuracy | Left/Right: {lat_acc:.1f}% | Front/Back: {lon_acc:.1f}%")
joblib.dump({"scaler": scaler, "nn_lat": nn_lat, "nn_lon": nn_lon}, "parking_nn_model.pkl")
print("Saved trained model to parking_nn_model.pkl")