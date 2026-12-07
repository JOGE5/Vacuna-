import 'package:flutter/material.dart';

import '../../core/app_store.dart';
import '../../design_system/design_system.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/page_shell.dart';
import '../citizen_controller.dart';
import '../citizen_repository.dart';
import '../format.dart';
import '../models.dart';

String? validatePerson(String? v) {
  final t = (v ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t.length < 2) return 'Escribe el nombre de la persona';
  if (t.length > 120) return 'Máximo 120 caracteres';
  if (!RegExp(r"^[\p{L}][\p{L} .'-]*$", unicode: true).hasMatch(t)) {
    return 'Usa solo letras, espacios, punto, apóstrofo o guion';
  }
  return null;
}

String? validateDocument(String? v) {
  final t = (v ?? '').trim();
  if (t.length < 5 || t.length > 25) return 'Entre 5 y 25 caracteres';
  if (!RegExp(r'^[A-Za-z0-9 -]+$').hasMatch(t)) {
    return 'Usa letras, números, espacios o guiones';
  }
  return null;
}

class BookingFlowScreen extends StatefulWidget {
  const BookingFlowScreen({super.key, required this.centerId, this.vaccine});
  final int centerId;
  final String? vaccine;
  @override
  State<BookingFlowScreen> createState() => _BookingFlowScreenState();
}

class _BookingFlowScreenState extends State<BookingFlowScreen> {
  int step = 0;
  String? vaccine;
  Slot? slot;
  final form = GlobalKey<FormState>();
  final person = TextEditingController();
  final document = TextEditingController();
  String? requestKey;
  BookingOutcome? outcome;

  @override
  void initState() {
    super.initState();
    vaccine = widget.vaccine;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = StoreScope.of(context);
    if (person.text.isEmpty && store.signedIn && !store.isGuest) {
      person.text = store.currentUser.name;
    }
  }

  @override
  void dispose() {
    person.dispose();
    document.dispose();
    super.dispose();
  }

  void _back() {
    if (step == 0 || outcome is BookingConfirmed) {
      Navigator.maybePop(context);
    } else {
      setState(() {
        step--;
        outcome = null;
        requestKey = null;
      });
    }
  }

  Future<void> _confirm(CitizenController c) async {
    requestKey ??= newRequestKey();
    final r = await c.reserve(
      ReservationRequest(
        slotId: slot!.id,
        vaccineId: c.catalog!.vaccineIdByName(vaccine!)!,
        person: person.text.trim().replaceAll(RegExp(r'\s+'), ' '),
        document: document.text.trim(),
        key: requestKey!,
      ),
    );
    if (!mounted) return;
    setState(() {
      outcome = r;
      if (r is BookingRejected) requestKey = null;
      if (r is BookingRejected && r.message.contains('cupos')) {
        slot = null;
        step = 1;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final c = CitizenScope.of(context);
    final center = c.catalog?.center(widget.centerId);
    if (center == null) {
      return const PageShell(
        title: 'Reservar cita',
        back: true,
        child: VpStateView.empty(title: 'Este centro ya no está disponible'),
      );
    }
    final needsAccount =
        !store.signedIn || (store.isGuest && !c.repository.isDemo);
    final done = outcome;
    return PopScope(
      canPop: step == 0 || done is BookingConfirmed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: PageShell(
        title: done is BookingConfirmed ? 'Cita confirmada' : 'Reservar cita',
        back: true,
        child: needsAccount
            ? const _SignInFirst()
            : done is BookingConfirmed
            ? _Confirmed(done.appointment, demo: c.repository.isDemo)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(center.name, style: context.vpText.titleSmall),
                  Text(
                    'Paso ${step + 1} de 4 · ${const ['Vacuna', 'Día y hora', 'Persona', 'Revisar'][step]}',
                    style: context.vpText.bodySmall,
                  ),
                  const SizedBox(height: VpSpace.xs),
                  LinearProgressIndicator(
                    value: (step + 1) / 4,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(VpRadius.pill),
                    semanticsLabel: 'Progreso de la reserva',
                  ),
                  const SizedBox(height: VpSpace.md),
                  if (c.repository.isDemo)
                    const Notice(
                      'Demostración: la cita se guarda solo mientras la app está abierta.',
                      tone: VpTone.info,
                    ),
                  ...switch (step) {
                    0 => _vaccineStep(c, center),
                    1 => [
                      SlotPicker(
                        centerId: center.id,
                        selected: slot,
                        onSelect: (s) => setState(() => slot = s),
                      ),
                      const SizedBox(height: VpSpace.md),
                      ActionButton(
                        'Continuar',
                        slot == null ? null : () => setState(() => step = 2),
                        icon: Icons.arrow_forward,
                      ),
                    ],
                    2 => _personStep(),
                    _ => _reviewStep(c, center),
                  },
                ],
              ),
      ),
    );
  }

  List<Widget> _vaccineStep(CitizenController c, CitizenCenter center) {
    final offered = center.vaccines
        .where(
          (v) => c.catalog!
              .campaignsAt(center.id)
              .any((x) => x.vaccine == v && x.status == 'Activa'),
        )
        .toList();
    if (vaccine != null && !offered.contains(vaccine)) vaccine = null;
    if (offered.isEmpty) {
      return const [
        VpStateView.empty(
          title: 'No hay vacunas para reservar',
          message:
              'Este centro no tiene campañas activas con vacunas disponibles.',
          icon: VpIcons.vaccine,
        ),
      ];
    }
    return [
      Semantics(
        header: true,
        child: Text(
          '¿Qué vacuna necesitas?',
          style: context.vpText.titleMedium,
        ),
      ),
      const SizedBox(height: VpSpace.xs),
      RadioGroup<String>(
        groupValue: vaccine,
        onChanged: (v) => setState(() => vaccine = v),
        child: Column(
          children: [
            for (final v in offered)
              Panel(
                padding: 0,
                child: RadioListTile<String>(value: v, title: Text(v)),
              ),
          ],
        ),
      ),
      ActionButton(
        'Continuar',
        vaccine == null ? null : () => setState(() => step = 1),
        icon: Icons.arrow_forward,
      ),
    ];
  }

  List<Widget> _personStep() => [
    Semantics(
      header: true,
      child: Text('¿Quién se vacunará?', style: context.vpText.titleMedium),
    ),
    const SizedBox(height: VpSpace.sm),
    Form(
      key: form,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        children: [
          TextFormField(
            controller: person,
            validator: validatePerson,
            inputFormatters: Formatos.nombre,
            textCapitalization: TextCapitalization.words,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Nombre completo',
              counterText: '',
              prefixIcon: Icon(VpIcons.profile),
            ),
          ),
          const SizedBox(height: VpSpace.sm),
          TextFormField(
            controller: document,
            validator: validateDocument,
            inputFormatters: Formatos.documento,
            textCapitalization: TextCapitalization.characters,
            maxLength: 25,
            decoration: const InputDecoration(
              labelText: 'Documento de identidad',
              helperText: 'Lo pedirán en el centro para encontrar tu cita.',
              counterText: '',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: VpSpace.md),
    ActionButton('Revisar', () {
      if (form.currentState!.validate()) setState(() => step = 3);
    }, icon: Icons.arrow_forward),
  ];

  List<Widget> _reviewStep(CitizenController c, CitizenCenter center) {
    final o = outcome;
    return [
      Semantics(
        header: true,
        child: Text('Revisa tu cita', style: context.vpText.titleMedium),
      ),
      Text(
        'La cita no queda reservada hasta que pulses «Confirmar cita».',
        style: context.vpText.bodyMedium,
      ),
      const SizedBox(height: VpSpace.xs),
      Panel(
        child: Column(
          children: [
            _reviewRow(
              VpInfoRow(icon: VpIcons.vaccine, label: 'Vacuna', value: vaccine),
              'la vacuna',
              0,
              o,
            ),
            _reviewRow(
              VpInfoRow(
                icon: VpIcons.calendar,
                label: 'Día y hora',
                value: appointmentWhen(slot!.start),
              ),
              'el día y la hora',
              1,
              o,
            ),
            VpInfoRow(
              icon: VpIcons.center,
              label: 'Centro',
              value: '${center.name} · ${center.address}',
            ),
            _reviewRow(
              VpInfoRow(
                icon: VpIcons.profile,
                label: 'Persona',
                value:
                    '${person.text.trim()} · ${document.text.trim().toUpperCase()}',
              ),
              'los datos de la persona',
              2,
              o,
            ),
          ],
        ),
      ),
      if (o is BookingRejected)
        Notice(o.message, title: 'No se pudo reservar', danger: true),
      if (o is BookingUnknown)
        const Notice(
          'No recibimos respuesta del servidor, así que no sabemos si la cita se '
          'guardó. Pulsa «Verificar» para consultarlo sin crear otra cita.',
          title: 'Sin confirmar',
          tone: VpTone.warning,
        ),
      const SizedBox(height: VpSpace.xs),
      ActionButton(
        o is BookingUnknown ? 'Verificar' : 'Confirmar cita',
        () => _confirm(c),
        icon: o is BookingUnknown ? VpIcons.refresh : Icons.check,
        busyLabel: o is BookingUnknown ? 'Verificando…' : 'Confirmando…',
      ),
    ];
  }

  Widget _reviewRow(Widget row, String what, int toStep, BookingOutcome? o) {
    if (o is BookingUnknown) return row;
    return Row(
      children: [
        Expanded(child: row),
        Semantics(
          label: 'Cambiar $what',
          excludeSemantics: true,
          button: true,
          child: TextButton(
            onPressed: () => setState(() {
              step = toStep;
              outcome = null;
              requestKey = null;
            }),
            child: const Text('Cambiar'),
          ),
        ),
      ],
    );
  }
}

class SlotPicker extends StatefulWidget {
  const SlotPicker({
    super.key,
    required this.centerId,
    required this.selected,
    required this.onSelect,
    this.days = 14,
  });
  final int centerId;
  final Slot? selected;
  final ValueChanged<Slot> onSelect;
  final int days;
  @override
  State<SlotPicker> createState() => _SlotPickerState();
}

class _SlotPickerState extends State<SlotPicker> {
  List<Slot>? slots;
  String? error;
  DateTime? day;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      error = null;
      slots = null;
    });
    final c = CitizenScope.of(context);
    final now = c.now();
    try {
      final r = await c.repository.slots(
        widget.centerId,
        now,
        now.add(Duration(days: widget.days - 1)),
      );
      if (!mounted) return;
      setState(() {
        slots = r;
        final days = _days(r);
        if (day == null || !days.contains(day)) {
          day = days.cast<DateTime?>().firstWhere(
            (d) => r.any((s) => _same(s.start, d!) && s.bookable),
            orElse: () => days.isEmpty ? null : days.first,
          );
        }
      });
    } on CitizenFailure catch (e) {
      if (mounted) {
        setState(
          () => error = e.kind == FailureKind.network
              ? 'Sin conexión'
              : e.message,
        );
      }
    }
  }

  static bool _same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static List<DateTime> _days(List<Slot> r) => {
    for (final s in r) DateTime(s.start.year, s.start.month, s.start.day),
  }.toList()..sort();

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return error == 'Sin conexión'
          ? VpStateView.offline(
              message: 'Los horarios y cupos se consultan en el servidor.',
              onAction: _load,
            )
          : VpStateView.error(message: error, onAction: _load);
    }
    final r = slots;
    if (r == null)
      return const VpStateView.loading(title: 'Buscando horarios…');
    if (r.isEmpty) {
      return VpStateView.empty(
        title: 'No hay horarios en los próximos ${widget.days} días',
        message: 'Prueba más adelante o consulta otro centro.',
        icon: VpIcons.calendar,
      );
    }
    final days = _days(r);
    final ofDay = r.where((s) => _same(s.start, day!)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text('Elige día y hora', style: context.vpText.titleMedium),
        ),
        const SizedBox(height: VpSpace.xs),
        VpFilterChips(
          label: 'Día',
          options: [for (final d in days) dayShort(d)],
          selected: dayShort(day!),
          onSelected: (label) => setState(
            () => day = days.firstWhere((d) => dayShort(d) == label),
          ),
        ),
        const SizedBox(height: VpSpace.sm),
        Text(
          appointmentWhen(day!).split(',').first,
          style: context.vpText.labelLarge,
        ),
        const SizedBox(height: VpSpace.xs),
        if (!ofDay.any((s) => s.bookable))
          const Notice('No quedan cupos este día.', tone: VpTone.warning),
        Wrap(
          spacing: VpSpace.xs,
          runSpacing: VpSpace.xs,
          children: [
            for (final s in ofDay)
              ChoiceChip(
                label: Text(
                  s.suspended
                      ? '${hhmm(s.start)} · suspendida'
                      : s.available == 0
                      ? '${hhmm(s.start)} · sin cupos'
                      : '${hhmm(s.start)} · ${s.available} ${s.available == 1 ? 'cupo' : 'cupos'}',
                ),
                selected: widget.selected?.id == s.id,
                onSelected: s.bookable ? (_) => widget.onSelect(s) : null,
              ),
          ],
        ),
        TextButton.icon(
          onPressed: _load,
          icon: const Icon(VpIcons.refresh),
          label: const Text('Actualizar cupos'),
        ),
      ],
    );
  }
}

class _SignInFirst extends StatelessWidget {
  const _SignInFirst();
  @override
  Widget build(BuildContext context) => Column(
    children: [
      VpStateView.empty(
        title: 'Para reservar necesitas una cuenta',
        message:
            'Así puedes ver, cambiar o cancelar tu cita desde cualquier '
            'dispositivo, y nadie más puede verla.',
        icon: Icons.lock_outline,
        actionLabel: 'Iniciar sesión',
        onAction: () =>
            Navigator.pushNamedAndRemoveUntil(context, '/', (_) => false),
      ),
    ],
  );
}

class _Confirmed extends StatelessWidget {
  const _Confirmed(this.a, {required this.demo});
  final CitizenAppointment a;
  final bool demo;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Notice(
        demo
            ? 'Demostración: la cita se perderá al cerrar la app.'
            : 'Quedó guardada en tu cuenta. La verás en «Mis citas» aunque '
                  'cierres la app.',
        title: 'Tu cita está confirmada',
        tone: VpTone.success,
      ),
      Panel(
        child: Column(
          children: [
            VpInfoRow(
              icon: Icons.confirmation_number_outlined,
              label: 'Código para mostrar en el centro',
              value: a.code,
            ),
            VpInfoRow(
              icon: VpIcons.calendar,
              label: 'Día y hora',
              value: appointmentWhen(a.start),
            ),
            VpInfoRow(
              icon: VpIcons.center,
              label: 'Centro',
              value: '${a.center} · ${a.address}',
            ),
            VpInfoRow(icon: VpIcons.vaccine, label: 'Vacuna', value: a.vaccine),
            VpInfoRow(icon: VpIcons.profile, label: 'Persona', value: a.person),
          ],
        ),
      ),
      const SectionTitle('Qué sigue', null),
      Text(
        'El día de la cita, lleva el documento que registraste. En el centro te '
        'pedirán el código para encontrar tu cita. Si no puedes ir, cancélala '
        'en «Mis citas» para liberar el cupo.',
        style: context.vpText.bodyMedium,
      ),
      const SizedBox(height: VpSpace.md),
      ActionButton(
        'Ver mis citas',
        () => Navigator.pushNamedAndRemoveUntil(
          context,
          '/mi-turno',
          (_) => false,
        ),
        icon: VpIcons.appointments,
      ),
    ],
  );
}
