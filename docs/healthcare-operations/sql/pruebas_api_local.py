#!/usr/bin/env python3
"""Prueba API real sobre Supabase local; nunca usa un servidor remoto."""
import json
import os
import urllib.request
import urllib.error
import uuid

PORT = int(os.environ.get("VACUNAPLUS_TEST_API_PORT", "54321"))
BASE = f"http://127.0.0.1:{PORT}"
KEY = os.environ.get("PUBLISHABLE_KEY") or os.environ.get("ANON_KEY")
assert KEY, "No se encontró una clave publicable local"

def request(path, data=None, token=None, method=None):
    headers = {"apikey": KEY, "Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    req = urllib.request.Request(BASE + path,
        data=None if data is None else json.dumps(data).encode(),
        headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read()
            return r.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as exc:
        raw = exc.read()
        return exc.code, json.loads(raw) if raw else None

def login(email, password):
    status, result = request("/auth/v1/token?grant_type=password",
                             {"email": email, "password": password})
    assert status == 200 and result.get("access_token"), ("Auth local", status)
    return result["access_token"]

def rpc(name, data, token):
    status, result = request("/rest/v1/rpc/" + name, data, token)
    assert status == 200, (name, status, result)
    return result

staff = login("ana.torres@example.com", "salud123")
admin = login("carlos.rojas@example.com", "admin123")
status, _ = request("/rest/v1/rpc/sal_panel_logistico", {})
assert status in (401, 403, 404), ("Panel anónimo", status)
campaigns = rpc("sal_piloto_contexto", {}, staff)
campaign = next(c for c in campaigns if c["nombre"] == "TEST PILOTO - CAMPAÑA")
center = campaign["centro_id"]
patient = rpc("sal_piloto_contexto", {"p_documento":"TEST-PILOTO-001","p_centro":center}, staff)
products = rpc("sal_productos_operativos", {"p_centro_id":center,"p_vacuna_id":campaign["vacuna_id"]}, staff)
assert products[0]["presentacion"] == "TEST PRESENTACIÓN"
lots = rpc("sal_lotes_producto", {"p_centro_id":center,"p_producto_id":products[0]["id"]}, staff)
lot = lots[0]
before = lot["cantidad"]
key = str(uuid.uuid4())
prepared = rpc("sal_piloto_borrador", {"p_accion":"preparar","p_id":key,
    "p_paciente":patient["paciente_id"],"p_campana":campaign["id"],
    "p_lote":lot["id"],"p_dosis":"Dosis 1"}, staff)
assert prepared["estado"] == "pendiente"
assert rpc("sal_piloto_borrador", {"p_accion":"consultar"}, staff) == prepared
assert rpc("sal_piloto_borrador", {"p_accion":"consultar"}, admin) is None
done = rpc("sal_piloto_borrador", {"p_accion":"confirmar","p_id":key}, staff)
assert done["estado"] == "confirmado" and done["respuesta"]["saldo_confirmado"] == before - 1
assert rpc("sal_piloto_borrador", {"p_accion":"confirmar","p_id":key}, staff) == done
rpc("sal_piloto_borrador", {"p_accion":"reconocer","p_id":key}, staff)
status, _ = request("/rest/v1/lotes?id=eq." + str(lot["id"]), {"cantidad":999}, staff, "PATCH")
assert status in (401,403), ("Mutación directa", status)
panel = rpc("sal_panel_logistico", {}, staff)
product = next(p for p in panel["productos"] if p["nombre"] == "TEST PRODUCTO")
protocols = rpc("sal_protocolos", {"p_centro":center,"p_vacuna":product["vacuna_id"]}, staff)
assert any(p["version"] == "TEST-v1" for p in protocols)
ref = "TEST-API-" + uuid.uuid4().hex
payload = {"p_accion":"solicitar","p_referencia":ref,
           "p_datos":{"centro_id":center,"producto_id":product["id"],"cantidad":5}}
s = rpc("sal_reposicion_referencia",payload,staff)
assert rpc("sal_reposicion_referencia",payload,staff) == s
rpc("sal_reposicion",{"p_accion":"aprobar","p_id":s["id"],"p_datos":{"cantidad":5}},admin)
rpc("sal_reposicion",{"p_accion":"despachar","p_id":s["id"],
    "p_datos":{"cantidad":5,"referencia_externa":"TEST-DESPACHO-API"}},admin)
payload = {"p_accion":"recibir","p_referencia":"TEST-REC-API-01","p_solicitud":s["id"],
    "p_datos":{"lote_id":lot["id"],"aceptadas":2,"retenidas":1,"rechazadas":0,"motivo":"TEST diferencia"}}
partial = rpc("sal_reposicion_referencia",payload,staff)
assert partial["estado"] == "Parcial" and partial["recibidas"] == 3
assert rpc("sal_reposicion_referencia",payload,staff) == partial
payload["p_referencia"] = "TEST-REC-API-02"
payload["p_datos"].update(aceptadas=2,retenidas=0,motivo="")
complete = rpc("sal_reposicion_referencia",payload,staff)
assert complete["estado"] == "Recibida" and complete["recibidas"] == 5
final = rpc("sal_panel_logistico",{},staff)
stock = next(x for x in final["lotes"] if x["id"] == lot["id"])
assert stock["cantidad"] == before - 1 + 4
reasons = rpc("sal_motivos_no_vacunacion", {"p_centro":center},staff)
nv = {"p_referencia":"TEST-NO-VAC-API","p_paciente":patient["paciente_id"],"p_centro":center,"p_motivo":reasons[0]["id"]}
event = rpc("sal_no_vacunacion_referencia",nv,staff)
assert event["estado"] == "No vacunada"
assert rpc("sal_no_vacunacion_referencia",nv,staff) == event
opened = rpc("sal_corte_inventario",{"p_accion":"abrir","p_lote":lot["id"]},staff)
assert opened["apertura"] == stock["cantidad"]
cut = rpc("sal_corte_inventario",{"p_accion":"cortar","p_lote":lot["id"],"p_contadas":stock["cantidad"]},staff)
assert cut["diferencia_fisica"] == 0 and cut["diferencia_registro"] == 0
print("API local aprobada: Auth, vacunación, reintentos, permiso, protocolo, reposición, no vacunación y conciliación.")
