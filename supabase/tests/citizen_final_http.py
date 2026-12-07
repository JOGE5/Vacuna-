"""Recorrido integrado real. Todos los datos y conexiones son locales."""
from datetime import datetime, timedelta, timezone
import uuid

from local_http import denied, login, request, rpc, step_up

citizen = login("ciudadana.prueba@example.com", "ciudadano123")["access_token"]
other = login("ciudadano.prueba@example.com", "ciudadano123")["access_token"]
staff_session = login("ana.torres@example.com", "salud123")
staff = staff_session["access_token"]
staff_mfa = globals().get("STAFF_MFA") or step_up(staff_session)["access_token"]
assert rpc("regional_aal2", {}, staff_mfa) is True
catalog = rpc("cit_catalogo", {}, None)
north = next(row for row in catalog["centros"] if row["nombre"] == "Centro Norte")
outside = next(row for row in catalog["centros"] if row["nombre"] == "Centro de prueba El Alto")
vaccine = next(row["vacuna_id"] for row in catalog["campanas"] if row["nombre"] == "Prueba COVID-19")
assert north["estado_verificacion"] == "dato_prueba" and not north["fotos"]
assert all("documento" not in row for row in catalog["centros"])

now = datetime.now(timezone(timedelta(hours=-4)))
day = now.date().isoformat()
days = {"p_desde": day, "p_hasta": (now.date() + timedelta(days=7)).isoformat()}
slots = rpc("cit_franjas", {"p_centro": north["id"], **days}, None)
slot = min(slots, key=lambda row: abs(
    datetime.fromisoformat(row["inicio"]) - now - timedelta(minutes=2)))
assert datetime.fromisoformat(slot["inicio"]).astimezone(now.tzinfo).date() == now.date()
outside_slots = rpc("cit_franjas", {"p_centro": outside["id"], **days}, None)
next_slot = next(row for row in slots if row["id"] != slot["id"])

def args(slot_id, document="TEST 9436621"):
    return {"p_franja": slot_id, "p_vacuna": vaccine, "p_nombre": "Paciente Prueba",
            "p_documento": document, "p_clave": str(uuid.uuid4())}

payload = args(slot["id"])
denied("cit_reservar", payload, None)
denied("cit_reservar", payload, staff)
appointment = rpc("cit_reservar", payload, citizen)
assert rpc("cit_reservar", payload, citizen)["repetida"] is True
assert not rpc("cit_mis_citas", {}, other)
assert request("/rest/v1/rpc/cit_cancelar", {"p_cita": appointment["id"]}, other)[0] >= 400
assert request("/rest/v1/rpc/cit_reservar", {**payload, "p_nombre": "Otra Identidad"}, citizen)[0] >= 400

# Un segundo titular comprueba cancelación y reprogramación por PostgREST.
own = rpc("cit_reservar", args(next_slot["id"], "TEST 9436622"), other)
changed = rpc("cit_reprogramar", {"p_cita": own["id"], "p_franja": slot["id"]}, other)
assert changed["franja_id"] == slot["id"]
assert rpc("cit_cancelar", {"p_cita": own["id"]}, other)["estado"] == "cancelada"
assert rpc("cit_cancelar", {"p_cita": own["id"]}, other)["estado"] == "cancelada"

denied("cit_citas_centro", {"p_centro": outside["id"], "p_dia": day}, staff_mfa)
denied("cit_suspender_franja", {"p_franja": outside_slots[0]["id"], "p_suspendida": True}, staff_mfa)
denied("cit_generar_franjas", {"p_centro": outside["id"], **days}, staff_mfa)
configuration = {"p_centro": north["id"], "p_dia": 1, "p_apertura": "06:00",
                 "p_cierre": "07:00", "p_duracion_min": 30, "p_capacidad": 2}
denied("cit_configurar_agenda", configuration, staff)
denied("cit_configurar_agenda", {**configuration, "p_centro": outside["id"]}, staff_mfa)
assert isinstance(rpc("cit_configurar_agenda", configuration, staff_mfa), int)
assert isinstance(rpc("cit_generar_franjas", {"p_centro": north["id"], **days}, staff_mfa), int)

campaign_payload = {"p_id": None, "p_centro": north["id"], "p_vacuna": vaccine,
                    "p_nombre": "TEST Campaña integrada", "p_desde": day, "p_hasta": day,
                    "p_meta": 20, "p_publico": "Prueba sintética"}
denied("sal_guardar_campana", campaign_payload, staff)
assert isinstance(rpc("sal_guardar_campana", campaign_payload, staff_mfa), int)
assert request("/rest/v1/rpc/sal_guardar_campana", {
    **campaign_payload, "p_id": appointment["campana_id"], "p_suspendida": True,
}, staff_mfa)[0] >= 400

# Crear una cita en El Alto con la otra vacuna y comprobar que ni siquiera el
# trabajador AAL2 de Norte puede marcar su llegada.
outside_vaccine = next(row["vacuna_id"] for row in catalog["campanas"] if row["nombre"] == "Prueba SRP El Alto")
outside_appointment = rpc("cit_reservar", {**args(outside_slots[0]["id"]), "p_vacuna": outside_vaccine}, other)
denied("cit_marcar_estado", {"p_cita": outside_appointment["id"], "p_estado": "llegada"}, staff_mfa)
rpc("cit_cancelar", {"p_cita": outside_appointment["id"]}, other)

arrived = rpc("cit_marcar_estado", {"p_cita": appointment["id"], "p_estado": "llegada"}, staff)
assert arrived["estado"] == "llegada"
assert request("/rest/v1/rpc/cit_marcar_estado",
               {"p_cita": appointment["id"], "p_estado": "atendida"}, staff)[0] >= 400
patient = rpc("sal_piloto_contexto", {"p_documento": payload["p_documento"], "p_centro": north["id"]}, staff)
products = rpc("sal_productos_operativos", {"p_centro_id": north["id"], "p_vacuna_id": vaccine}, staff)
product = next(row for row in products if row["nombre"] == "TEST COVID-19")
lot = next(row for row in rpc("sal_lotes_producto", {"p_centro_id": north["id"], "p_producto_id": product["id"]}, staff)
           if row["codigo"] == "PRU-COV-01")
draft = rpc("sal_preparar_cita", {
    "p_cita": appointment["id"], "p_id": str(uuid.uuid4()), "p_paciente": patient["paciente_id"],
    "p_campana": appointment["campana_id"], "p_lote": lot["id"], "p_dosis": "Dosis 1",
}, staff)
confirm = {"p_accion": "confirmar", "p_id": draft["id"]}
result = rpc("sal_piloto_borrador", confirm, staff)
assert result == rpc("sal_piloto_borrador", confirm, staff)
assert result["respuesta"]["saldo_confirmado"] == lot["cantidad"] - 1
assert next(row for row in rpc("cit_mis_citas", {}, citizen) if row["id"] == appointment["id"])["estado"] == "atendida"
rpc("sal_piloto_borrador", {"p_accion": "reconocer", "p_id": draft["id"]}, staff)
print("Ciudadanía HTTP: Auth, sede, MFA, campaña, reprogramación, cancelación, llegada y una salida de stock tras reintento.")
