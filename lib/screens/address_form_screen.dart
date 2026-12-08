import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../services/order_service.dart';
import '../store.dart';

/// Add or edit an address. Pincode comes first: city, state and the list of
/// areas are filled in from India Post, and we warn right away if the store
/// doesn't deliver there. Every field stays editable if the lookup fails.
/// Pops with the saved [Address].
class AddressFormScreen extends StatefulWidget {
  final Address? existing;
  const AddressFormScreen({super.key, this.existing});

  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

enum _Lookup { idle, loading, found, notFound }

class _AddressFormScreenState extends State<AddressFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _label =
      TextEditingController(text: widget.existing?.label ?? 'Home');
  late final _name =
      TextEditingController(text: widget.existing?.recipientName);
  late final _phone = TextEditingController(
      text: widget.existing?.phone ??
          supa.auth.currentUser?.phone?.replaceFirst(RegExp(r'^\+?91'), ''));
  late final _line1 = TextEditingController(text: widget.existing?.line1);
  late final _area = TextEditingController(text: widget.existing?.line2);
  late final _landmark = TextEditingController(text: widget.existing?.landmark);
  late final _city = TextEditingController(text: widget.existing?.city);
  late final _state = TextEditingController(text: widget.existing?.state);
  late final _pincode = TextEditingController(text: widget.existing?.pincode);
  late bool _isDefault = widget.existing?.isDefault ?? true;
  bool _saving = false;

  _Lookup _lookup = _Lookup.idle;
  List<String> _areas = [];
  String _lookedUpPin = '';

  @override
  void initState() {
    super.initState();
    // Editing an existing address: load its areas so the dropdown works.
    if (PincodeLookup.isValid(_pincode.text)) {
      _onPincode(_pincode.text, fillFields: false);
    }
  }

  Future<void> _onPincode(String pin, {bool fillFields = true}) async {
    if (!PincodeLookup.isValid(pin)) {
      setState(() {
        _lookup = _Lookup.idle;
        _areas = [];
        _lookedUpPin = '';
      });
      return;
    }
    if (pin == _lookedUpPin) return;
    _lookedUpPin = pin;
    setState(() => _lookup = _Lookup.loading);
    final info = await PincodeLookup.lookup(pin);
    if (!mounted || _pincode.text != pin) {
      return; // pincode changed while loading
    }
    setState(() {
      if (info == null) {
        _lookup = _Lookup.notFound;
        _areas = [];
        return;
      }
      _lookup = _Lookup.found;
      _areas = info.areas;
      if (fillFields) {
        _city.text = info.city;
        _state.text = info.state;
        if (!_areas.contains(_area.text)) _area.clear();
      }
    });
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final saved = await OrderService.saveAddress(Address(
        id: widget.existing?.id,
        label: _label.text.trim(),
        recipientName: _name.text.trim(),
        phone: _phone.text.trim(),
        line1: _line1.text.trim(),
        line2: _area.text.trim(),
        landmark: _landmark.text.trim(),
        city: _city.text.trim(),
        state: _state.text.trim().isEmpty ? null : _state.text.trim(),
        pincode: _pincode.text.trim(),
        isDefault: _isDefault,
      ));
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget? _pincodeStatus(StoreSettings settings) {
    final pin = _pincode.text;
    if (!PincodeLookup.isValid(pin)) return null;

    final deliverable = settings.deliveryPincodes.isEmpty ||
        settings.deliveryPincodes.contains(pin);
    if (!deliverable) {
      return _StatusLine(
        icon: Icons.error_outline,
        tone: _Tone.error,
        text: settings.pickupEnabled
            ? 'Sorry, we don\'t deliver to $pin yet. You can still save it and choose store pickup at checkout.'
            : 'Sorry, we don\'t deliver to $pin yet.',
      );
    }
    return switch (_lookup) {
      _Lookup.loading =>
        const _StatusLine(icon: Icons.search, text: 'Finding your area…'),
      _Lookup.found => _StatusLine(
          icon: Icons.verified_outlined,
          tone: _Tone.ok,
          text:
              '${_city.text}${_state.text.isEmpty ? '' : ', ${_state.text}'} · we deliver here',
        ),
      _Lookup.notFound => const _StatusLine(
          icon: Icons.edit_outlined,
          text:
              'Couldn\'t look up this pincode. Please enter city and area below.'),
      _Lookup.idle => null,
    };
  }

  bool get _deliverable {
    final pins = context.read<StoreState>().settings.deliveryPincodes;
    return pins.isEmpty || pins.contains(_pincode.text);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 16);
    final t = Theme.of(context).textTheme;
    final settings = context.watch<StoreState>().settings;
    final status = _pincodeStatus(settings);
    final validPin = PincodeLookup.isValid(_pincode.text);

    Widget pinSuffix() {
      if (_lookup == _Lookup.loading) {
        return const UnconstrainedBox(
          child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2)),
        );
      }
      if (!validPin) return const SizedBox.shrink();
      return _deliverable
          ? const Icon(Icons.check_circle_outline, color: SatColors.sprout)
          : const Icon(Icons.error_outline, color: Color(0xFFB91C1C));
    }

    return Scaffold(
      appBar: AppBar(
          title:
              Text(widget.existing == null ? 'New address' : 'Edit address')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Labeled(
                      'Pincode',
                      required: true,
                      child: TextFormField(
                        controller: _pincode,
                        autofocus: widget.existing == null,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        onChanged: _onPincode,
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1),
                        decoration: InputDecoration(
                          hintText: '6-digit pincode',
                          prefixIcon: const Icon(Icons.location_on_outlined,
                              color: SatColors.teal),
                          suffixIcon: pinSuffix(),
                        ),
                        validator: (v) => PincodeLookup.isValid(v ?? '')
                            ? null
                            : 'Enter a valid 6-digit pincode',
                      ),
                    ),
                    if (status != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: status),
                    gap,
                    _Labeled(
                      'Area / Locality',
                      child: _areas.isNotEmpty
                          ? DropdownMenu<String>(
                              controller: _area,
                              expandedInsets: EdgeInsets.zero,
                              enableFilter: true,
                              requestFocusOnTap: true,
                              hintText: 'Pick or type your area',
                              helperText:
                                  'Pick from the list or type your society/area',
                              trailingIcon:
                                  const Icon(Icons.keyboard_arrow_down),
                              dropdownMenuEntries: [
                                for (final a in _areas)
                                  DropdownMenuEntry(value: a, label: a)
                              ],
                            )
                          : TextFormField(
                              controller: _area,
                              decoration: const InputDecoration(
                                  hintText: 'e.g. Navrangpura'),
                            ),
                    ),
                    gap,
                    _Labeled(
                      'House / Flat / Building',
                      required: true,
                      child: TextFormField(
                        controller: _line1,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                            hintText: 'e.g. B-402, Shivalik Residency'),
                        validator: _required,
                      ),
                    ),
                    gap,
                    _Labeled(
                      'Landmark',
                      optional: true,
                      child: TextFormField(
                        controller: _landmark,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                            hintText: 'e.g. Near Municipal Market'),
                      ),
                    ),
                    gap,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _Labeled(
                            'City',
                            required: true,
                            child: TextFormField(
                                controller: _city, validator: _required),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                            child: _Labeled('State',
                                child: TextFormField(controller: _state))),
                      ],
                    ),
                    gap,
                    _Labeled(
                      'Full name',
                      required: true,
                      child: TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.name],
                        decoration:
                            const InputDecoration(hintText: "Receiver's name"),
                        validator: _required,
                      ),
                    ),
                    gap,
                    _Labeled(
                      'Mobile number',
                      required: true,
                      child: TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        decoration: const InputDecoration(
                          hintText: '10-digit mobile number',
                          prefixIcon: Padding(
                            padding: EdgeInsets.only(left: 14, right: 8),
                            child: Text('+91',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: SatColors.ink)),
                          ),
                          prefixIconConstraints:
                              BoxConstraints(minWidth: 0, minHeight: 0),
                        ),
                        validator: (v) =>
                            (v ?? '').replaceAll(RegExp(r'\D'), '').length < 10
                                ? 'Enter a valid number'
                                : null,
                      ),
                    ),
                    gap,
                    Text('Save address as', style: t.labelMedium),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (l, icon) in [
                          ('Home', Icons.home_outlined),
                          ('Work', Icons.work_outline),
                          ('Other', Icons.bookmark_border),
                        ])
                          _LabelChip(
                            label: l,
                            icon: icon,
                            selected: _label.text == l,
                            onTap: () => setState(() => _label.text = l),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Use as default address',
                                  style: t.titleSmall),
                              Text('Picked automatically at checkout',
                                  style: t.bodySmall),
                            ],
                          ),
                        ),
                        Switch(
                          value: _isDefault,
                          activeTrackColor: SatColors.evergreen,
                          onChanged: (v) => setState(() => _isDefault = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2.5))
                            : const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.check, size: 20),
                                  SizedBox(width: 8),
                                  Text('Save address')
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Field label above the input, with a red * for required fields.
class _Labeled extends StatelessWidget {
  final String label;
  final bool required;
  final bool optional;
  final Widget child;
  const _Labeled(this.label,
      {required this.child, this.required = false, this.optional = false});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: label, style: t.labelMedium),
          if (required)
            TextSpan(
                text: ' *',
                style: t.labelMedium?.copyWith(color: const Color(0xFFB91C1C))),
          if (optional)
            TextSpan(
                text: ' (optional)',
                style: t.labelMedium?.copyWith(color: SatColors.faint)),
        ])),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

class _LabelChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _LabelChip(
      {required this.label,
      required this.icon,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : SatColors.ink;
    return Material(
      color: selected ? SatColors.evergreen : Colors.white,
      shape: StadiumBorder(
          side: BorderSide(
              color: selected ? SatColors.evergreen : SatColors.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    fontFamily: SatFonts.body,
                    fontWeight: FontWeight.w600,
                    color: fg)),
          ]),
        ),
      ),
    );
  }
}

enum _Tone { ok, error, neutral }

class _StatusLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final _Tone tone;
  const _StatusLine(
      {required this.icon, required this.text, this.tone = _Tone.neutral});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      _Tone.ok => (const Color(0xFFD1FAE5), SatColors.evergreen),
      _Tone.error => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
      _Tone.neutral => (const Color(0xFFF2F4F6), SatColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontFamily: SatFonts.body,
                    color: fg,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
