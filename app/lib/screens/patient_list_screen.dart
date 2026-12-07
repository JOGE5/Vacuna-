import 'package:flutter/material.dart';
import '../core/app_store.dart';
import '../core/validators.dart';
import '../models/entities.dart';
import '../widgets/editor_dialog.dart';
import '../design_system/tokens.dart';
import '../widgets/common.dart';
import '../widgets/form_fields.dart';
import '../widgets/page_shell.dart';

class PatientListScreen extends StatefulWidget {
  const PatientListScreen({super.key});
  @override
  State<PatientListScreen> createState() => _PatientListScreenState();
}

class _PatientListScreenState extends State<PatientListScreen> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context),
        list = s.patients.where(
          (p) => '${p.name} ${p.document}'.toLowerCase().contains(
            query.toLowerCase(),
          ),
        );
    return PageShell(
      navIndex: 2,
      title: 'Pacientes',
      actions: [
        IconButton(
          tooltip: 'Agregar paciente',
          onPressed: () => go(context, '/patient/new'),
          icon: const Icon(Icons.person_add_outlined),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleMark(icon: Icons.people_outline),
              const SizedBox(width: 10),
              Text(
                '${s.activePatients.length}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
              Text(
                ' personas registradas',
                style: TextStyle(color: context.vp.textMuted),
              ),
            ],
          ),
          gap,
          SearchBox(
            'Buscar por nombre o documento',
            (v) => setState(() => query = v),
          ),
          ...list.map(
            (p) => Panel(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final info = Row(
                    children: [
                      CircleMark(text: p.initials, size: 45),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              p.document,
                              style: TextStyle(
                                color: context.vp.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!p.active) const StatusBadge('De baja'),
                      PopupMenuButton<String>(
                        tooltip: 'Acciones de ${p.name}',
                        onSelected: (opcion) => opcion == 'editar'
                            ? _editar(context, s, p)
                            : _cambiarEstado(context, s, p),
                        itemBuilder: (c) => [
                          const PopupMenuItem(
                            value: 'editar',
                            child: Text('Editar datos'),
                          ),
                          PopupMenuItem(
                            value: 'estado',
                            child: Text(p.active ? 'Dar de baja' : 'Reactivar'),
                          ),
                        ],
                      ),
                    ],
                  );
                  final history = ActionButton(
                    'Ver historial',
                    () {
                      s.selectedPatient = p;
                      go(context, '/history');
                    },
                    outlined: true,
                    icon: Icons.description_outlined,
                  );
                  final register = ActionButton(
                    'Registrar vacunación',
                    p.active
                        ? () {
                            s.selectedPatient = p;
                            go(context, '/vaccination');
                          }
                        : null,
                    icon: Icons.health_and_safety_outlined,
                  );
                  if (constraints.maxWidth > 440)
                    return Row(
                      children: [
                        Expanded(child: info),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 190,
                          child: Column(
                            children: [
                              history,
                              const SizedBox(height: 6),
                              register,
                            ],
                          ),
                        ),
                      ],
                    );
                  return Column(
                    children: [
                      info,
                      gap,
                      Row(
                        children: [
                          Expanded(child: history),
                          const SizedBox(width: 8),
                          Expanded(child: register),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (list.isEmpty) const Notice('No se encontraron pacientes'),
          ActionButton(
            'Nuevo paciente',
            () => go(context, '/patient/new'),
            icon: Icons.person_add_outlined,
          ),
        ],
      ),
    );
  }

  Future<void> _editar(BuildContext context, AppStore s, Patient p) async {
    final v = await editorDialog(
      context,
      'Editar paciente',
      const [
        'Nombres',
        'Apellidos',
        'Documento',
        'Teléfono',
        'Dirección',
        'Contacto de emergencia',
      ],
      initial: {
        'Nombres': p.first,
        'Apellidos': p.last,
        'Documento': p.document,
        'Teléfono': p.phone,
        'Dirección': p.address,
        'Contacto de emergencia': p.emergency,
      },
      campos: {
        'Nombres': CampoEditor(
          formatters: Formatos.nombre,
          maxLength: 40,
          capitalization: TextCapitalization.words,
          validator: Validators.text(2),
        ),
        'Apellidos': CampoEditor(
          formatters: Formatos.nombre,
          maxLength: 40,
          capitalization: TextCapitalization.words,
          validator: Validators.text(2),
        ),
        'Documento': CampoEditor(
          formatters: Formatos.documento,
          maxLength: 25,
          capitalization: TextCapitalization.characters,
          validator: (valor) {
            final e = Validators.document(valor);
            if (e != null) return e;
            return s.patients.any(
                  (otro) =>
                      otro != p &&
                      otro.document.replaceAll(' ', '').toLowerCase() ==
                          valor!.replaceAll(' ', '').toLowerCase(),
                )
                ? 'Este documento ya está registrado'
                : null;
          },
        ),
        // Teléfono, dirección y contacto son opcionales, como en el alta.
        'Teléfono': CampoEditor(
          keyboard: TextInputType.phone,
          formatters: Formatos.telefono,
          maxLength: 20,
          validator: Validators.phone,
        ),
        'Dirección': CampoEditor(
          formatters: Formatos.textoLibre,
          maxLength: 120,
          capitalization: TextCapitalization.words,
          validator: (_) => null,
        ),
        'Contacto de emergencia': CampoEditor(
          formatters: Formatos.textoLibre,
          maxLength: 80,
          capitalization: TextCapitalization.words,
          validator: (_) => null,
        ),
      },
    );
    if (v == null || !context.mounted) return;
    final listo = await intentar(
      context,
      () => s.savePatient(
        p,
        first: v['Nombres']!,
        last: v['Apellidos']!,
        document: v['Documento']!,
        phone: v['Teléfono']!,
        address: v['Dirección']!,
        emergency: v['Contacto de emergencia']!,
      ),
      exito: 'Paciente actualizado',
      fallo: 'No se pudo actualizar el paciente',
    );
    if (listo && mounted) setState(() {});
  }

  Future<void> _cambiarEstado(
    BuildContext context,
    AppStore s,
    Patient p,
  ) async {
    final listo = await intentar(
      context,
      () => s.setPatientActive(p, !p.active),
      exito: p.active
          ? 'Paciente dado de baja. Su historial de vacunación se conserva.'
          : 'Paciente reactivado',
      fallo: 'No se pudo cambiar el estado del paciente',
    );
    if (listo && mounted) setState(() {});
  }
}
