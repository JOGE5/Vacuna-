import 'package:flutter/material.dart';

class VpIcon {
  const VpIcon(this.data, this.label);
  final IconData data;
  final String label;
}

abstract final class VpIcons {
  static const home = Icons.home_outlined;
  static const explore = Icons.travel_explore;
  static const appointments = Icons.event_note_outlined;
  static const profile = Icons.person_outline;
  static const search = Icons.search;
  static const filter = Icons.tune;
  static const map = Icons.map_outlined;
  static const list = Icons.view_list_outlined;
  static const location = Icons.location_on_outlined;
  static const myLocation = Icons.my_location;
  static const directions = Icons.directions_outlined;
  static const call = Icons.call_outlined;
  static const schedule = Icons.schedule;
  static const calendar = Icons.calendar_today_outlined;
  static const vaccine = Icons.vaccines_outlined;
  static const center = Icons.local_hospital_outlined;
  static const campaign = Icons.campaign_outlined;
  static const requirements = Icons.assignment_outlined;
  static const population = Icons.groups_outlined;
  static const accessibility = Icons.accessible;
  static const child = Icons.child_care;
  static const elderly = Icons.elderly;
  static const photo = Icons.photo_library_outlined;
  static const source = Icons.verified_outlined;
  static const book = Icons.event_available_outlined;
  static const cancel = Icons.event_busy_outlined;
  static const reschedule = Icons.edit_calendar_outlined;
  static const offline = Icons.cloud_off_outlined;
  static const refresh = Icons.refresh;

  static const catalog = [
    VpIcon(home, 'Inicio'),
    VpIcon(explore, 'Explorar'),
    VpIcon(appointments, 'Mis citas'),
    VpIcon(profile, 'Perfil'),
    VpIcon(search, 'Buscar'),
    VpIcon(filter, 'Filtros'),
    VpIcon(map, 'Mapa'),
    VpIcon(list, 'Lista'),
    VpIcon(location, 'Ubicación'),
    VpIcon(myLocation, 'Mi ubicación'),
    VpIcon(directions, 'Cómo llegar'),
    VpIcon(call, 'Llamar'),
    VpIcon(schedule, 'Horario'),
    VpIcon(calendar, 'Fecha'),
    VpIcon(vaccine, 'Vacuna'),
    VpIcon(center, 'Centro de salud'),
    VpIcon(campaign, 'Campaña'),
    VpIcon(requirements, 'Requisitos'),
    VpIcon(population, 'Población'),
    VpIcon(accessibility, 'Accesibilidad'),
    VpIcon(child, 'Niñez'),
    VpIcon(elderly, 'Adultos mayores'),
    VpIcon(photo, 'Fotos'),
    VpIcon(source, 'Fuente verificada'),
    VpIcon(book, 'Reservar'),
    VpIcon(cancel, 'Cancelar cita'),
    VpIcon(reschedule, 'Reprogramar'),
    VpIcon(offline, 'Sin conexión'),
    VpIcon(refresh, 'Actualizar'),
  ];
}
