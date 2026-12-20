import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/watch_themes.dart';
import '../../services/ble_protocol.dart';
import '../../services/ble_service.dart';
import '../../state/app_state.dart';
import '../../state/ble_state.dart';
import '../../theme/app_theme.dart';

/// Lets the caregiver pick the watch's colour theme, clock design, accent
/// colour, 12/24-hour time, heart-rate chip and brightness. A live preview
/// shows the result; changes are sent to the watch automatically and the
/// watch remembers them after a restart.
class WatchStyleScreen extends StatefulWidget {
  const WatchStyleScreen({super.key});

  @override
  State<WatchStyleScreen> createState() => _WatchStyleScreenState();
}

class _WatchStyleScreenState extends State<WatchStyleScreen> {
  WatchStyle _draft = const WatchStyle();
  WatchControls _ctl = const WatchControls();
  bool _loadedStyle = false;
  bool _loadedCtl = false;
  bool _dirtyStyle = false; // changed on the phone, not yet confirmed sent
  bool _dirtyCtl = false;
  bool _sending = false;
  String? _error;
  Timer? _debounce;
  final TextEditingController _nameCtl = TextEditingController();

  bool get _dirty => _dirtyStyle || _dirtyCtl;

  @override
  void dispose() {
    _debounce?.cancel();
    _nameCtl.dispose();
    super.dispose();
  }

  void _change(WatchStyle next) {
    if (next == _draft) return;
    setState(() {
      _draft = next;
      _dirtyStyle = true;
      _error = null;
    });
    _schedule();
  }

  void _changeCtl(WatchControls next) {
    if (next == _ctl) return;
    setState(() {
      _ctl = next;
      _dirtyCtl = true;
      _error = null;
    });
    _schedule();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _flush);
  }

  Future<void> _flush() async {
    if (!mounted || _sending || !_dirty) return;
    final ble = context.read<BleState>();
    if (ble.connectionState != BleConnectionState.connected) return;
    setState(() => _sending = true);
    var ok = true;
    if (_dirtyStyle) ok = await ble.updateWatchStyle(_draft) && ok;
    if (_dirtyCtl) ok = await ble.updateWatchControls(_ctl) && ok;
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (ok) {
        _dirtyStyle = false;
        _dirtyCtl = false;
        _error = null;
      } else {
        _error = 'Couldn\'t reach the watch. Tap to try again.';
      }
    });
  }

  Future<void> _action(int action, String what) async {
    final ble = context.read<BleState>();
    final ok = await ble.sendWatchAction(action);
    if (!mounted) return;
    if (ok) {
      AppSnackbar.success(context, what);
    } else {
      AppSnackbar.error(context, 'Couldn\'t reach the watch.');
    }
  }

  void _useChildName() {
    final full = context.read<ProfileState>().child.name;
    final first = full.trim().split(RegExp(r'\s+')).first;
    final name = WatchControls.cleanName(first);
    _nameCtl.text = name;
    _changeCtl(_ctl.copyWith(name: name, showName: name.isNotEmpty));
  }

  @override
  Widget build(BuildContext context) {
    final ble = context.watch<BleState>();
    final connected = ble.connectionState == BleConnectionState.connected;
    final supported = ble.watchStyle != null;
    final controlsSupported = ble.watchControls != null;

    // Start from what the watch is actually showing (until the user edits).
    final remote = ble.watchStyle;
    if (!_dirtyStyle && remote != null && (remote != _draft || !_loadedStyle)) {
      _draft = remote;
      _loadedStyle = true;
    }
    final remoteCtl = ble.watchControls;
    if (!_dirtyCtl && remoteCtl != null && (remoteCtl != _ctl || !_loadedCtl)) {
      _ctl = remoteCtl;
      if (!_loadedCtl || _nameCtl.text != remoteCtl.name) {
        _nameCtl.text = remoteCtl.name;
      }
      _loadedCtl = true;
    }

    // Changes made while disconnected are sent as soon as the watch is back.
    if (connected && _dirty && !_sending && _error == null &&
        !(_debounce?.isActive ?? false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _flush());
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Customize watch')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _StatusStrip(
              connected: connected,
              supported: supported,
              sending: _sending,
              dirty: _dirty,
              error: _error,
              onRetry: _flush,
            ),
            const SizedBox(height: 16),
            Center(
              child: SizedBox(
                width: 190,
                child: _WatchPreview(style: _draft, controls: _ctl),
              ),
            ),
            const SizedBox(height: 22),
            const _SectionTitle('Theme'),
            _ThemeGrid(
              selected: _draft.theme,
              onSelect: (i) => _change(_draft.copyWith(theme: i)),
            ),
            const SizedBox(height: 20),
            const _SectionTitle('Clock design'),
            Wrap(
              spacing: 8,
              children: [
                for (int i = 0; i < watchClockStyles.length; i++)
                  ChoiceChip(
                    label: Text(watchClockStyles[i]),
                    selected: _draft.clockStyle == i,
                    onSelected: (_) => _change(_draft.copyWith(clockStyle: i)),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            const _SectionTitle('Accent colour'),
            _AccentRow(
              selected: _draft.accent,
              themeAccent: watchThemes[_draft.theme].accent,
              onSelect: (a) => _change(_draft.copyWith(accent: a)),
            ),
            const SizedBox(height: 20),
            Container(
              decoration: AppTheme.cardDecoration(),
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    title: const Text('24-hour clock'),
                    value: _draft.use24h,
                    onChanged: (v) => _change(_draft.copyWith(use24h: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    title: const Text('Show heart rate'),
                    value: _draft.showHr,
                    onChanged: (v) => _change(_draft.copyWith(showHr: v)),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.brightness_6_rounded,
                                size: 20, color: AppColors.textSecondary),
                            const SizedBox(width: 10),
                            const Expanded(child: Text('Brightness')),
                            Text('${_draft.brightness}%',
                                style: const TextStyle(
                                    color: AppColors.textSecondary)),
                          ],
                        ),
                        Slider(
                          value: _draft.brightness.toDouble(),
                          min: 10,
                          max: 100,
                          divisions: 18,
                          onChanged: (v) =>
                              _change(_draft.copyWith(brightness: v.round())),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('Icons'),
            if (!controlsSupported)
              const _Hint('These options need the newest watch software. You can '
                  'still preview them here.'),
            const _SubTitle('Mascot'),
            Wrap(
              spacing: 8,
              children: [
                for (int i = 0; i < watchMascots.length; i++)
                  ChoiceChip(
                    label: Text(watchMascots[i]),
                    selected: _ctl.mascot == i,
                    onSelected: (_) => _changeCtl(_ctl.copyWith(mascot: i)),
                  ),
              ],
            ),
            const _Hint('Alert screens always use the bear\'s expressions.'),
            const SizedBox(height: 14),
            const _SubTitle('Battery display'),
            Wrap(
              spacing: 8,
              children: [
                for (int i = 0; i < watchBatteryModes.length; i++)
                  ChoiceChip(
                    label: Text(watchBatteryModes[i]),
                    selected: _ctl.batteryMode == i,
                    onSelected: (_) => _changeCtl(_ctl.copyWith(batteryMode: i)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              decoration: AppTheme.cardDecoration(),
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    title: const Text('Bluetooth icon'),
                    value: _ctl.showBle,
                    onChanged: (v) => _changeCtl(_ctl.copyWith(showBle: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    title: const Text('Show date'),
                    value: _ctl.showDate,
                    onChanged: (v) => _changeCtl(_ctl.copyWith(showDate: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    title: const Text('Show name instead of date'),
                    value: _ctl.showName,
                    onChanged: (v) => _changeCtl(_ctl.copyWith(showName: v)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _nameCtl,
                            maxLength: WatchControls.nameMax,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'[ -~]')),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Name on watch',
                              counterText: '',
                              isDense: true,
                            ),
                            onChanged: (v) => _changeCtl(_ctl.copyWith(name: v)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: _useChildName,
                          child: const Text('Use child\'s name'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('Display'),
            const _SubTitle('Screen off after'),
            Wrap(
              spacing: 8,
              children: [
                for (int i = 0; i < watchTimeouts.length; i++)
                  ChoiceChip(
                    label: Text(watchTimeouts[i]),
                    selected: _ctl.timeoutCode == i,
                    onSelected: (_) => _changeCtl(_ctl.copyWith(timeoutCode: i)),
                  ),
              ],
            ),
            const _Hint('The screen always wakes for an alert, a command from the '
                'app, or a press of the BOOT button.'),
            const SizedBox(height: 12),
            Container(
              decoration: AppTheme.cardDecoration(),
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    title: const Text('Wake when the wrist moves'),
                    subtitle: const Text('Only while a screen timeout is set'),
                    value: _ctl.wakeMotion,
                    onChanged: (v) => _changeCtl(_ctl.copyWith(wakeMotion: v)),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    title: const Text('Flip screen'),
                    subtitle: const Text('Rotate 180° for the other wrist'),
                    value: _ctl.flip,
                    onChanged: (v) => _changeCtl(_ctl.copyWith(flip: v)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('Vibration'),
            Container(
              decoration: AppTheme.cardDecoration(),
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    title: const Text('Vibrate on alerts'),
                    value: _ctl.vibration,
                    onChanged: (v) => _changeCtl(_ctl.copyWith(vibration: v)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.vibration_rounded,
                            size: 20, color: AppColors.textSecondary),
                        Expanded(
                          child: Slider(
                            value: _ctl.vibStrength.toDouble(),
                            min: 10,
                            max: 100,
                            divisions: 9,
                            label: '${_ctl.vibStrength}%',
                            onChanged: (v) =>
                                _changeCtl(_ctl.copyWith(vibStrength: v.round())),
                          ),
                        ),
                        Text('${_ctl.vibStrength}%',
                            style: const TextStyle(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: connected
                            ? () => _action(1, 'Vibrating the watch…')
                            : null,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Test vibration'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('Status light'),
            const _Hint('The watch\'s RGB light can glow green when calm and '
                'change with alerts. It is off by default.'),
            Container(
              decoration: AppTheme.cardDecoration(),
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    title: const Text('Light follows the watch\'s state'),
                    value: _ctl.led,
                    onChanged: (v) => _changeCtl(_ctl.copyWith(led: v)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.light_mode_rounded,
                            size: 20, color: AppColors.textSecondary),
                        Expanded(
                          child: Slider(
                            value: _ctl.ledBrightness.toDouble(),
                            min: 5,
                            max: 100,
                            divisions: 19,
                            label: '${_ctl.ledBrightness}%',
                            onChanged: (v) => _changeCtl(
                                _ctl.copyWith(ledBrightness: v.round())),
                          ),
                        ),
                        Text('${_ctl.ledBrightness}%',
                            style: const TextStyle(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: connected
                            ? () => _action(2, 'Testing the light…')
                            : null,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Test light'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const _SectionTitle('Alert sensitivity'),
            Wrap(
              spacing: 8,
              children: [
                for (int i = 0; i < watchSensitivities.length; i++)
                  ChoiceChip(
                    label: Text(watchSensitivities[i]),
                    selected: _ctl.sensitivity == i,
                    onSelected: (_) => _changeCtl(_ctl.copyWith(sensitivity: i)),
                  ),
              ],
            ),
            const _Hint('Higher means the watch alerts sooner. These are starting '
                'points: adjust them with what you see in real use.'),
            const SizedBox(height: 16),
            const Text(
              'Alert colours on the watch (green, yellow, orange, coral) never '
              'change, so alerts always look the same.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────

class _StatusStrip extends StatelessWidget {
  final bool connected;
  final bool supported;
  final bool sending;
  final bool dirty;
  final String? error;
  final VoidCallback onRetry;

  const _StatusStrip({
    required this.connected,
    required this.supported,
    required this.sending,
    required this.dirty,
    required this.error,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    IconData icon;
    String text;
    Color bg;
    Color fg;
    VoidCallback? onTap;

    if (error != null) {
      icon = Icons.error_outline_rounded;
      text = error!;
      bg = AppColors.dangerSoft;
      fg = AppColors.dangerText;
      onTap = onRetry;
    } else if (!connected) {
      icon = Icons.bluetooth_disabled_rounded;
      text = 'Watch not connected — you can preview now; changes are sent '
          'once it connects.';
      bg = AppColors.warningSoft;
      fg = AppColors.warningText;
    } else if (sending) {
      icon = Icons.sync_rounded;
      text = 'Sending to the watch…';
      bg = AppColors.primarySoft;
      fg = AppColors.primary;
    } else if (dirty) {
      icon = Icons.schedule_rounded;
      text = 'Sending in a moment…';
      bg = AppColors.primarySoft;
      fg = AppColors.primary;
    } else if (!supported) {
      icon = Icons.info_outline_rounded;
      text = 'This watch\'s software may not support styles yet. Update the '
          'watch software, then try again.';
      bg = AppColors.warningSoft;
      fg = AppColors.warningText;
    } else {
      icon = Icons.check_circle_outline_rounded;
      text = 'On the watch now. It remembers this after a restart.';
      bg = AppColors.successSoft;
      fg = AppColors.successText;
    }

    return Material(
      color: bg,
      borderRadius: AppRadius.radiusMd,
      child: InkWell(
        borderRadius: AppRadius.radiusMd,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text, style: TextStyle(color: fg, fontSize: 12.5)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubTitle extends StatelessWidget {
  final String text;
  const _SubTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: AppColors.textSecondary)),
      );
}

class _Hint extends StatelessWidget {
  final String text;
  const _Hint(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: Text(text,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
      );
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      );
}

class _ThemeGrid extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  const _ThemeGrid({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.25,
      children: [
        for (int i = 0; i < watchThemes.length; i++)
          _ThemeTile(
            theme: watchThemes[i],
            selected: selected == i,
            onTap: () => onSelect(i),
          ),
      ],
    );
  }
}

class _ThemeTile extends StatelessWidget {
  final WatchThemeDef theme;
  final bool selected;
  final VoidCallback onTap;
  const _ThemeTile(
      {required this.theme, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${theme.name} theme',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: theme.bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.divider,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                        color: theme.accent, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Container(
                    width: 22,
                    height: 8,
                    decoration: BoxDecoration(
                        color: theme.chip,
                        borderRadius: BorderRadius.circular(4)),
                  ),
                  const Spacer(),
                  if (selected)
                    const Icon(Icons.check_circle_rounded,
                        size: 16, color: Colors.white),
                ],
              ),
              const Spacer(),
              Text(theme.name,
                  style: TextStyle(
                      color: theme.time,
                      fontWeight: FontWeight.w700,
                      fontSize: 13)),
              Text('12:30',
                  style: TextStyle(color: theme.muted, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccentRow extends StatelessWidget {
  final int selected;
  final Color themeAccent;
  final ValueChanged<int> onSelect;
  const _AccentRow(
      {required this.selected,
      required this.themeAccent,
      required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ChoiceChip(
          avatar: CircleAvatar(backgroundColor: themeAccent, radius: 8),
          label: const Text('Theme'),
          selected: selected == WatchStyle.accentThemeDefault,
          onSelected: (_) => onSelect(WatchStyle.accentThemeDefault),
        ),
        for (int i = 0; i < watchAccents.length; i++)
          Semantics(
            button: true,
            selected: selected == i,
            label: '${watchAccents[i].name} accent',
            child: GestureDetector(
              onTap: () => onSelect(i),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: watchAccents[i].color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected == i
                        ? AppColors.textPrimary
                        : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: selected == i
                    ? const Icon(Icons.check_rounded,
                        size: 18, color: Colors.black87)
                    : null,
              ),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Live preview of the watch face (mirrors the firmware layouts)
// ─────────────────────────────────────────────────────────────────────────

class _WatchPreview extends StatelessWidget {
  final WatchStyle style;
  final WatchControls controls;
  const _WatchPreview({required this.style, required this.controls});

  static String _two(int v) => v.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final t = watchThemes[style.theme.clamp(0, watchThemes.length - 1)];
    final accent = style.accent < watchAccents.length
        ? watchAccents[style.accent].color
        : t.accent;
    final now = DateTime.now();
    final h12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final hh = style.use24h ? _two(now.hour) : '$h12';
    final mm = _two(now.minute);
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final date = '${months[now.month - 1]} ${now.day}';
    // The line under the clock: the child's name, else the date, else nothing.
    final sub = (controls.showName && controls.name.isNotEmpty)
        ? controls.name
        : (controls.showDate ? date : '');
    // Dim the preview a little at low brightness, like the real screen.
    final dim = 0.55 + 0.45 * ((style.brightness - 10) / 90).clamp(0.0, 1.0);

    return AspectRatio(
      aspectRatio: 172 / 320,
      child: LayoutBuilder(builder: (context, c) {
        final k = c.maxWidth / 172; // 1 watch pixel in preview pixels

        Widget at(double y, Widget child) => Positioned(
            top: y * k, left: 0, right: 0, child: Center(child: child));

        Text txt(String s, double size, Color col,
                {FontWeight w = FontWeight.w700}) =>
            Text(s,
                style: TextStyle(
                    fontSize: size * k,
                    height: 1,
                    color: col,
                    fontWeight: w,
                    letterSpacing: 0));

        Widget chip(double y) => style.showHr
            ? at(
                y,
                Container(
                  width: 84 * k,
                  height: 30 * k,
                  decoration: BoxDecoration(
                      color: t.chip,
                      borderRadius: BorderRadius.circular(15 * k)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.favorite_rounded,
                          size: 13 * k, color: const Color(0xFFFF7A72)),
                      SizedBox(width: 6 * k),
                      txt('72', 15, Colors.white),
                    ],
                  ),
                ))
            : const SizedBox.shrink();

        Widget batteryIcon() => Container(
              width: 26 * k,
              height: 13 * k,
              decoration: BoxDecoration(
                border: Border.all(color: t.muted, width: 1.2),
                borderRadius: BorderRadius.circular(3 * k),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: 0.86,
                child: Container(
                    margin: EdgeInsets.all(1.5 * k),
                    color: const Color(0xFF5FD08A)),
              ),
            );

        final mode = controls.batteryMode;
        final children = <Widget>[
          // status bar
          if (controls.showBle)
            Positioned(left: 14 * k, top: 14 * k, child: txt('BLE', 13, t.muted)),
          if (mode < 3)
            Positioned(
              right: 14 * k,
              top: 13 * k,
              child: Row(children: [
                if (mode != 1) txt('86%', 13, t.muted),
                if (mode == 0) SizedBox(width: 6 * k),
                if (mode != 2) batteryIcon(),
              ]),
            ),
        ];

        switch (style.clockStyle) {
          case 1: // Stacked
            children.addAll([
              at(50, txt(hh, 74, t.time)),
              at(128, txt(mm, 74, accent)),
              if (sub.isNotEmpty) at(212, txt(sub, 14, t.muted, w: FontWeight.w500)),
              at(
                  242,
                  Container(
                      width: 44 * k,
                      height: 4 * k,
                      decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(2 * k)))),
              chip(276),
            ]);
            break;
          case 2: // Mascot
            children.addAll([
              at(33, _Badge(size: 150 * k, ring: accent, bg: t.bg, time: t.time, mascot: controls.mascot)),
              at(200, txt('$hh:$mm', 36, t.time)),
              if (sub.isNotEmpty) at(248, txt(sub, 14, t.muted, w: FontWeight.w500)),
              chip(280),
            ]);
            break;
          default: // Classic
            children.addAll([
              at(44, txt('$hh:$mm', 36, t.time)),
              if (sub.isNotEmpty) at(94, txt(sub, 14, t.muted, w: FontWeight.w500)),
              at(118, _Badge(size: 104 * k, ring: accent, bg: t.bg, time: t.time, mascot: controls.mascot)),
              at(
                  232,
                  Container(
                    height: 32 * k,
                    padding: EdgeInsets.symmetric(horizontal: 14 * k),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(16 * k)),
                    child: txt('All good!', 14, const Color(0xFF111A2C)),
                  )),
              chip(276),
            ]);
        }

        final face = Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0B0B0F),
            borderRadius: BorderRadius.circular(34 * k),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 18,
                  offset: const Offset(0, 8)),
            ],
          ),
          padding: EdgeInsets.all(5 * k),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(29 * k),
            child: ColoredBox(
              color: t.bg,
              child: Opacity(
                opacity: dim,
                child: Stack(children: children),
              ),
            ),
          ),
        );
        return controls.flip ? Transform.rotate(angle: 3.14159265, child: face) : face;
      }),
    );
  }
}

/// The badge: an accent ring with the chosen mascot.
class _Badge extends StatelessWidget {
  final double size;
  final Color ring;
  final Color bg;
  final Color time;
  final int mascot;
  const _Badge({
    required this.size,
    required this.ring,
    required this.bg,
    required this.time,
    required this.mascot,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
          painter: _BadgePainter(ring: ring, bg: bg, time: time, mascot: mascot)),
    );
  }
}

class _BadgePainter extends CustomPainter {
  final Color ring;
  final Color bg;
  final Color time;
  final int mascot;
  const _BadgePainter(
      {required this.ring, required this.bg, required this.time, required this.mascot});

  static const _brown = Color(0xFFA9744F);
  static const _ink = Color(0xFF3A2A1A);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final fill = Color.lerp(ring, bg, 0.8)!;
    canvas.drawCircle(c, r, Paint()..color = ring);
    canvas.drawCircle(c, r - r * 0.077, Paint()..color = fill);

    final u = size.width * 0.73 / 100; // mascots use ~73% of the badge
    final o = Offset(c.dx - 50 * u, c.dy - 50 * u);
    Offset p(double x, double y) => Offset(o.dx + x * u, o.dy + y * u);
    Paint f(Color col) => Paint()..color = col;
    final stroke = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * u
      ..strokeCap = StrokeCap.round;
    void smile(double x0, double y0, double qx, double qy, double x1, double y1) {
      canvas.drawPath(
          Path()
            ..moveTo(p(x0, y0).dx, p(x0, y0).dy)
            ..quadraticBezierTo(p(qx, qy).dx, p(qx, qy).dy, p(x1, y1).dx, p(x1, y1).dy),
          stroke);
    }

    switch (mascot) {
      case 1: // cat
        const fur = Color(0xFFF0AA64);
        const inner = Color(0xFFFACDC3);
        Path tri(double ax, double ay, double bx, double by, double cx2, double cy2) => Path()
          ..moveTo(p(ax, ay).dx, p(ax, ay).dy)
          ..lineTo(p(bx, by).dx, p(bx, by).dy)
          ..lineTo(p(cx2, cy2).dx, p(cx2, cy2).dy)
          ..close();
        canvas.drawPath(tri(15, 42, 23, 8, 47, 24), f(fur));
        canvas.drawPath(tri(85, 42, 77, 8, 53, 24), f(fur));
        canvas.drawPath(tri(22, 36, 26, 17, 40, 27), f(inner));
        canvas.drawPath(tri(78, 36, 74, 17, 60, 27), f(inner));
        canvas.drawCircle(p(50, 56), 37 * u, f(fur));
        canvas.drawCircle(p(36, 50), 4 * u, f(_ink));
        canvas.drawCircle(p(64, 50), 4 * u, f(_ink));
        canvas.drawPath(tri(46, 60, 54, 60, 50, 66), f(const Color(0xFFF4A6A0)));
        smile(50, 66, 46, 73, 40, 69);
        smile(50, 66, 54, 73, 60, 69);
        break;
      case 2: // bunny
        const fur2 = Color(0xFFF0ECE6);
        const ear = Color(0xFFF4B0BE);
        canvas.drawOval(Rect.fromCenter(center: p(36, 24), width: 18 * u, height: 46 * u), f(fur2));
        canvas.drawOval(Rect.fromCenter(center: p(64, 24), width: 18 * u, height: 46 * u), f(fur2));
        canvas.drawOval(Rect.fromCenter(center: p(36, 25), width: 9 * u, height: 32 * u), f(ear));
        canvas.drawOval(Rect.fromCenter(center: p(64, 25), width: 9 * u, height: 32 * u), f(ear));
        canvas.drawCircle(p(50, 62), 31 * u, f(fur2));
        canvas.drawCircle(p(39, 58), 3.6 * u, f(_ink));
        canvas.drawCircle(p(61, 58), 3.6 * u, f(_ink));
        canvas.drawOval(Rect.fromCenter(center: p(50, 66), width: 8 * u, height: 6 * u), f(ear));
        smile(50, 69, 46, 75, 41, 71);
        smile(50, 69, 54, 75, 59, 71);
        break;
      case 3: // star
        final path = Path();
        for (int i = 0; i < 10; i++) {
          final ang = -3.14159265 / 2 + i * 3.14159265 / 5;
          final rad = (i.isEven ? 44.0 : 18.0);
          final pt = p(50 + rad * _cos(ang), 53 + rad * _sin(ang));
          i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
        }
        path.close();
        canvas.drawPath(path, f(ring));
        canvas.drawCircle(p(42, 52), 2.6 * u, f(_ink));
        canvas.drawCircle(p(58, 52), 2.6 * u, f(_ink));
        smile(44, 61, 50, 67, 56, 61);
        break;
      case 4: // moon
        canvas.drawCircle(p(46, 50), 34 * u, f(time));
        canvas.drawCircle(p(62, 42), 29 * u, f(fill));
        canvas.drawCircle(p(33, 56), 2.4 * u, f(_ink));
        smile(28, 67, 35, 73, 42, 68);
        break;
      default: // bear
        const earIn = Color(0xFFE8B98F);
        canvas.drawCircle(p(20, 24), 13 * u, f(_brown));
        canvas.drawCircle(p(80, 24), 13 * u, f(_brown));
        canvas.drawCircle(p(20, 24), 6.5 * u, f(earIn));
        canvas.drawCircle(p(80, 24), 6.5 * u, f(earIn));
        canvas.drawCircle(p(50, 52), 37 * u, f(_brown));
        canvas.drawOval(Rect.fromCenter(center: p(50, 63), width: 34 * u, height: 26 * u),
            f(const Color(0xFFF3D9B8)));
        canvas.drawOval(Rect.fromCenter(center: p(50, 56), width: 11 * u, height: 7.6 * u), f(_ink));
        canvas.drawCircle(p(36, 46), 4 * u, f(_ink));
        canvas.drawCircle(p(64, 46), 4 * u, f(_ink));
        smile(42, 64, 50, 72, 58, 64);
    }
  }

  static double _cos(double a) => math.cos(a);
  static double _sin(double a) => math.sin(a);

  @override
  bool shouldRepaint(_BadgePainter old) =>
      old.ring != ring || old.bg != bg || old.time != time || old.mascot != mascot;
}
