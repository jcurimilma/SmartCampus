"""
Promedio ± desviación estándar de RSSI y SNR por nodo y gateway.
Entrada: datos_consolidados.xlsx (hoja "Datos")  ->  Salida: promedios_tesis.xlsx
Requiere: pip install pandas openpyxl
"""
import os
import sys
import pandas as pd

CARPETA = os.path.dirname(os.path.abspath(__file__))
ENTRADA = sys.argv[1] if len(sys.argv) > 1 else os.path.join(CARPETA, "datos_consolidados.xlsx")
SALIDA = os.path.join(sys.argv[2] if len(sys.argv) > 2 else os.path.dirname(os.path.abspath(ENTRADA)),
                      "promedios_tesis.xlsx")

df = pd.read_excel(ENTRADA, sheet_name="Datos")
df = df.dropna(subset=["rssi", "snr"])
df = df.drop_duplicates(subset=["device_id", "gateway", "fecha"])   # no contar dos veces el mismo paquete

# Media y desviación estándar muestral (pandas usa n-1 por defecto)
t = (df.groupby(["device_id", "gateway"])
       .agg(n=("rssi", "count"),
            rssi_media=("rssi", "mean"), rssi_desv=("rssi", "std"),
            snr_media=("snr", "mean"), snr_desv=("snr", "std"))
       .reset_index())

# Formato "media ± desviación" con 2 decimales
t["RSSI (dBm)"] = t.apply(lambda r: f"{r.rssi_media:.2f} ± {r.rssi_desv:.2f}", axis=1)
t["SNR (dB)"] = t.apply(lambda r: f"{r.snr_media:.2f} ± {r.snr_desv:.2f}", axis=1)

tabla = t.rename(columns={"device_id": "Nodo", "gateway": "Gateway"})[
    ["Nodo", "Gateway", "n", "RSSI (dBm)", "SNR (dB)"]]

print(tabla.to_string(index=False))
print("\nValores como media ± desviación estándar muestral (n = número de paquetes).")

with pd.ExcelWriter(SALIDA, engine="openpyxl") as w:
    tabla.to_excel(w, sheet_name="Promedios", index=False)
    ws = w.sheets["Promedios"]
    for col in ws.columns:                              # ancho de columna automático
        ws.column_dimensions[col[0].column_letter].width = max(len(str(c.value)) for c in col) + 3
print(f"\nGuardado en: {SALIDA}")