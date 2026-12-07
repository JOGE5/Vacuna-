"""End-to-end Auth, scope and shared restock tests against local Supabase."""
import os
from pathlib import Path
import runpy
from statistics import median, quantiles
from time import perf_counter
import uuid

from local_http import accept_local_invitation, denied, login, ok, request, rpc, step_up

password = "SoloLocal123!"
manager = login("test.responsable@example.com", password)
coord = login("test.coordinacion@example.com", password)
admin = login("carlos.rojas@example.com", "admin123")
citizen = login("test.ciudadania@example.com", password)["access_token"]
manager_token = manager["access_token"]
coord_token = coord["access_token"]
admin_token = admin["access_token"]

denied("regional_dashboard", {}, None)
denied("regional_dashboard", {}, citizen)
denied("regional_dashboard", {}, admin_token)
assert rpc("regional_centros", {}, citizen) == []
site = rpc("regional_centros", {}, manager_token)[0]["id"]
lp = rpc("regional_dashboard", {"p_municipio": "La Paz"}, coord_token)["sedes"]
ea = rpc("regional_dashboard", {"p_municipio": "El Alto"}, coord_token)["sedes"]
assert len(lp) == len(ea) == 1 and lp[0]["id"] == site
other_site = ea[0]["id"]
samples = []
for _ in range(30):
    start = perf_counter()
    rpc("regional_dashboard", {"p_municipio": "La Paz"}, coord_token)
    samples.append((perf_counter() - start) * 1000)
print(f"Dashboard local HTTP, n=30 serial: p50={median(samples):.1f} ms, "
      f"p95={quantiles(samples, n=100, method='inclusive')[94]:.1f} ms.", flush=True)
denied("regional_dashboard", {"p_centro": other_site}, manager_token)
denied("sal_productos_operativos", {"p_centro_id": other_site, "p_vacuna_id": 1}, manager_token)
status, _ = request("/rest/v1/perfiles?id=eq." + manager["user"]["id"],
                    {"rol": "Administrador"}, manager_token, "PATCH")
assert status == 403
_, _ = request("/auth/v1/user", {"data": {"rol": "Administrador"}},
               manager_token, "PUT")
assert rpc("regional_rol", {}, manager_token) == "Responsable de sede"
assert rpc("regional_aal2", {}, coord_token) is False

pending = rpc("regional_bandeja", {}, coord_token)[0]
decision = {"p_accion": "aprobar", "p_id": pending["id"],
            "p_datos": {"cantidad": 5, "motivo": "Prueba regional"}}
denied("sal_reposicion", decision, coord_token)
denied("sal_reposicion", decision, admin_token)
denied("regional_reservar_invitacion", {
    "p_email": "denied@example.com", "p_nombre": "TEST Denegado", "p_centro": site,
}, coord_token)
admin_mfa = step_up(admin)["access_token"]
coord_mfa = step_up(coord)["access_token"]
manager_mfa = step_up(manager)["access_token"]
assert all(rpc("regional_aal2", {}, token) for token in (admin_mfa, coord_mfa, manager_mfa))
denied("regional_desactivar", {"p_id": admin["user"]["id"], "p_motivo": "Prueba"}, admin_mfa)
denied("regional_asignar_rol", {"p_id": manager["user"]["id"],"p_rol": "Administrador"}, admin_mfa)
denied("sal_reposicion", decision, admin_mfa)
directory_update = {"p_id": site, "p_horario": "TEST de 09:00 a 12:00",
                    "p_codigo": "TEST-LP-01", "p_municipio": "La Paz"}
denied("regional_editar_centro", directory_update, coord_token)
rpc("regional_editar_centro", directory_update, coord_mfa)
assert any(row["id"] == site and row["horario"] == directory_update["p_horario"]
           for row in rpc("regional_centros", {}, coord_mfa))
duplicate, _ = request("/rest/v1/rpc/regional_editar_centro",
                       {**directory_update, "p_codigo": "TEST-EA-01"}, coord_mfa)
assert duplicate == 409

product = next(row["id"] for row in rpc("regional_productos_reposicion", {"p_centro": site}, manager_mfa)
               if row["nombre"].startswith("TEST PRODUCTO ·"))
def stock():
    panel = rpc("sal_panel_logistico", {}, manager_mfa)
    return next(row for row in panel["lotes"] if row["codigo"] == "TEST-PILOTO-LOTE-01")

initial = stock()
submission = {"p_accion": "solicitar", "p_referencia": "TEST-" + uuid.uuid4().hex,
              "p_datos": {"centro_id": site, "producto_id": product, "cantidad": 6}}
denied("sal_reposicion_referencia", submission, manager_token)
denied("sal_reposicion_referencia", {
    **submission, "p_datos": {**submission["p_datos"], "centro_id": other_site},
}, manager_mfa)
new = rpc("sal_reposicion_referencia", submission, manager_mfa)
assert rpc("sal_reposicion_referencia", submission, manager_mfa) == new
assert any(row["id"] == new["id"] and row["estado"] == "Pendiente"
           for row in rpc("regional_bandeja", {}, coord_mfa))
decision["p_id"] = new["id"]
approve = rpc("sal_reposicion", decision, coord_mfa)
assert approve == rpc("sal_reposicion", decision, coord_mfa)
assert stock()["cantidad"] == initial["cantidad"]
out = rpc("sal_reposicion", {"p_accion": "despachar", "p_id": new["id"],
                           "p_datos": {"cantidad": 4, "referencia_externa": "TEST-DESPACHO"}}, coord_mfa)
assert out["estado"] == "Despachada" and stock()["cantidad"] == initial["cantidad"]
eligible = rpc("regional_lotes_recepcion", {"p_id": new["id"]}, manager_mfa)
assert [row["id"] for row in eligible] == [initial["id"]]
receipt = {"p_accion": "recibir", "p_solicitud": new["id"], "p_referencia": "TEST-ENTRADA-1",
           "p_datos": {"lote_id": initial["id"], "aceptadas": 1, "retenidas": 1,
                       "rechazadas": 0, "motivo": "TEST diferencia"}}
assert rpc("sal_reposicion_referencia", receipt, manager_mfa)["estado"] == "Parcial"
assert rpc("sal_reposicion_referencia", receipt, manager_mfa)["recibidas"] == 2
receipt["p_referencia"] = "TEST-ENTRADA-2"
receipt["p_datos"].update(aceptadas=2, retenidas=0, motivo="")
assert rpc("sal_reposicion_referencia", receipt, manager_mfa)["estado"] == "Recibida"
assert stock()["cantidad"] == initial["cantidad"] + 3
assert any(row["id"] == new["id"] and row["recibidas"] == 4
           for row in rpc("regional_bandeja", {}, coord_mfa))

# Local mail only. If the stack exposes the Edge Function, exercise the actual route.
if os.environ.get("VACUNAPLUS_TEST_INVITE") == "1":
    payload = {"email": "inv-" + uuid.uuid4().hex[:12] + "@example.com",
               "nombre": "TEST Invitación", "centro_id": site}
    origin = os.environ.get("VACUNAPLUS_TEST_WEB_ORIGIN", "http://127.0.0.1:41287")
    path = "/functions/v1/regional-invite"
    assert request(path, payload, admin_mfa, origin="http://127.0.0.1:1")[0] == 403
    assert request(path, payload, admin_token, origin=origin)[0] == 403
    assert request(path, payload, coord_mfa, origin=origin)[0] == 403
    assert request(path, payload, admin_mfa, origin=origin) == (200, {"estado": "Pendiente"})
    assert request(path, payload, admin_mfa, origin=origin)[0] == 403
    audit = rpc("regional_auditoria_lista", {}, admin_mfa)
    assert any(row["accion"] == "invitar_personal" for row in audit)
    assert all(payload["email"] not in str(row) and "token" not in row for row in audit)
    pending_token = accept_local_invitation(payload["email"], origin)
    assert rpc("regional_invitacion_pendiente", {}, pending_token) is True
    assert rpc("regional_rol", {}, pending_token) is None
    ok("/auth/v1/user", {"password": password}, pending_token, "PUT")
    assert rpc("regional_activar_invitacion", {}, pending_token) is True
    invitee = login(payload["email"], password)["access_token"]
    assert rpc("regional_rol", {}, invitee) == "Personal de salud"
    assert rpc("regional_sede", {"p_centro": site}, invitee) is True
    print("Edge local: MFA, origen, invitación, duplicado, correo y activación verificados.")
else:
    print("Edge local: omitido por configuración; no se verificó invitación.")

sanitary = runpy.run_path(
    str(Path(__file__).resolve().parents[2] / "docs/healthcare-operations/sql/pruebas_api_local.py"),
    init_globals={"COORDINATOR_TOKEN": coord_mfa},
)

rpc("regional_desactivar", {"p_id": manager["user"]["id"], "p_motivo": "TEST baja"}, admin_mfa)
assert rpc("regional_rol", {}, manager_mfa) is None
denied("sal_panel_logistico", {}, manager_mfa)
print("Regional HTTP: roles y sedes, TOTP real, bandeja única, alta/recepción idempotente y baja con token anterior.")

if os.environ.get("VACUNAPLUS_TEST_FINAL") == "1":
    runpy.run_path(
        str(Path(__file__).with_name("citizen_final_http.py")),
        init_globals={"STAFF_MFA": sanitary["staff"]},
    )
