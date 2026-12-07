#!/usr/bin/env python3
"""Convierte datos/centros_verificacion.csv en SQL para public.centros.

Uso:
  python3 scripts/citizen/importar_centros.py datos/centros_verificacion.csv > /tmp/centros.sql
  psql "$DB" -v ON_ERROR_STOP=1 -f /tmp/centros.sql

Rechaza el archivo completo si alguna fila no pasa la validación.
"""
import csv
import re
import sys
from datetime import date

ESTADOS = {"verificado", "pendiente", "dato_prueba"}
MUNICIPIOS = {"La Paz", "El Alto"}
# Recuadro amplio de exploración de ambos municipios; no es límite oficial.
LAT = (-16.80, -16.25)
LNG = (-68.35, -67.85)


def q(v):
    return "null" if v is None or v == "" else "'" + v.replace("'", "''") + "'"


def validar(n, f):
    errores = []
    for campo in ("nombre", "direccion", "municipio", "latitud", "longitud", "estado_verificacion"):
        if not f.get(campo, "").strip():
            errores.append(f"falta {campo}")
    if f.get("municipio") and f["municipio"] not in MUNICIPIOS:
        errores.append("municipio debe ser La Paz o El Alto")
    estado = f.get("estado_verificacion", "")
    if estado and estado not in ESTADOS:
        errores.append(f"estado_verificacion inválido: {estado}")
    try:
        lat, lng = float(f["latitud"]), float(f["longitud"])
        if not (LAT[0] <= lat <= LAT[1] and LNG[0] <= lng <= LNG[1]):
            errores.append("coordenadas fuera de La Paz y El Alto (¿latitud y longitud invertidas?)")
    except (KeyError, ValueError):
        errores.append("latitud/longitud no numéricas")
    if estado == "verificado":
        if not re.match(r"^https://", f.get("fuente_url", "")):
            errores.append("verificado exige fuente_url https")
        try:
            d = date.fromisoformat(f.get("fecha_verificacion", ""))
            if d > date.today():
                errores.append("fecha_verificacion futura")
        except ValueError:
            errores.append("verificado exige fecha_verificacion AAAA-MM-DD")
    servicio = f.get("servicio_vacunacion", "").strip().lower()
    if servicio not in ("", "si", "sí", "no", "desconocido"):
        errores.append("servicio_vacunacion debe ser si, no o desconocido")
    return [f"fila {n}: {e}" for e in errores]


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    with open(sys.argv[1], encoding="utf-8", newline="") as fh:
        filas = list(csv.DictReader(fh))
    if not filas:
        sys.exit("El archivo no tiene filas.")
    errores = [e for n, f in enumerate(filas, start=2) for e in validar(n, f)]
    vistos = {}
    for n, f in enumerate(filas, start=2):
        clave = f.get("codigo_snis") or f"{f['nombre'].strip().lower()}|{f['municipio']}"
        if clave in vistos:
            errores.append(f"fila {n}: duplicada con la fila {vistos[clave]}")
        vistos[clave] = n
    if errores:
        sys.exit("\n".join(errores))

    print("begin;")
    for f in filas:
        ofrece = f.get("servicio_vacunacion", "").strip().lower() in ("si", "sí")
        valores = {
            "nombre": q(f["nombre"].strip()),
            "direccion": q(f["direccion"].strip()),
            "horario": q("Consultar en el centro"),
            "lat": f["latitud"],
            "lng": f["longitud"],
            "municipio": q(f["municipio"]),
            "zona": q(f.get("zona", "").strip()),
            "referencia": q(f.get("referencia", "").strip()),
            "codigo_snis": q(f.get("codigo_snis", "").strip()),
            "fuente_url": q(f.get("fuente_url", "").strip()),
            "fecha_verificacion": q(f.get("fecha_verificacion", "").strip()),
            "estado_verificacion": q(f["estado_verificacion"]),
            "ofrece_vacunacion": "true" if ofrece and f["estado_verificacion"] == "verificado" else "false",
        }
        for k in ("zona", "referencia"):
            if valores[k] == "null":
                valores[k] = "''"
        cols = ", ".join(valores)
        vals = ", ".join(valores.values())
        if f.get("codigo_snis", "").strip():
            sets = ", ".join(f"{k} = excluded.{k}" for k in valores if k != "codigo_snis")
            print(f"insert into public.centros ({cols}) values ({vals})\n"
                  f"  on conflict (codigo_snis) where codigo_snis is not null do update set {sets};")
        else:
            print(f"insert into public.centros ({cols}) values ({vals})\n"
                  f"  on conflict (nombre) do nothing;")
    print("commit;")
    print(f"-- {len(filas)} filas", file=sys.stderr)


if __name__ == "__main__":
    main()
