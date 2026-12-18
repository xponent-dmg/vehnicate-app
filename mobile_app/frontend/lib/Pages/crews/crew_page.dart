import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vehnway/Pages/insights/insights_widgets.dart' show PillSelector;
import 'package:vehnway/Widgets/brand/bento.dart';
import 'package:vehnway/Pages/crews/crew_sheets.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/brand/brand_sheet.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/crew_model.dart';
import 'package:vehnway/services/supabase/crew_service.dart';

/// Your crew: a weekly board of average trip safety scores, the members,
/// and what the crew drove together.
class CrewPage extends StatefulWidget {
  const CrewPage({
    super.key,
    this.loader,
    this.weekLoader,
    this.embedded = false,
  });

  /// Shown as a tab in the bottom bar: no back button, no own background.
  final bool embedded;

  /// Stand in for the database in tests.
  @visibleForTesting
  final Future<CrewStatus> Function()? loader;
  @visibleForTesting
  final Future<CrewWeek> Function(DateTime day)? weekLoader;

  @override
  State<CrewPage> createState() => _CrewPageState();
}

enum _Tab { board, members, stats }

class _CrewPageState extends State<CrewPage> {
  final _service = CrewService();
  Crew? _crew;
  String? _pending;
  List<CrewInvite> _invites = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  _Tab _tab = _Tab.board;

  /// The Monday being looked at. Null: this week.
  DateTime? _week;
  CrewWeek? _weekData;
  bool _weekLoading = false;
  String? _weekError;

  @override
  void initState() {
    super.initState();
    _crew = _service.current.value?.crew;
    _pending = _service.current.value?.pendingCrew;
    _invites = _service.current.value?.invites ?? const [];
    _load();
  }

  Future<void> _load() async {
    try {
      final status = await (widget.loader ?? _service.myCrew)();
      if (!mounted) return;
      setState(() {
        _crew = status.crew;
        _pending = status.pendingCrew;
        _invites = status.invites;
        _error = null;
        _loading = false;
      });
      if (status.crew != null) await _loadWeek();
    } on CrewException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _loadWeek() async {
    final crew = _crew;
    if (crew == null) return;
    final day = _week ?? crew.weekStart;
    setState(() {
      _weekLoading = true;
      _weekError = null;
    });
    try {
      final data = await (widget.weekLoader ?? _service.week)(day);
      if (!mounted || (_week ?? crew.weekStart) != day) return;
      setState(() {
        _weekData = data;
        _weekLoading = false;
      });
    } on CrewException catch (e) {
      if (!mounted) return;
      setState(() {
        _weekError = e.message;
        _weekLoading = false;
      });
    }
  }

  void _goToWeek(DateTime monday) {
    final crew = _crew;
    if (crew == null) return;
    if (monday.isAfter(crew.weekStart) || monday.isBefore(crew.firstWeek)) {
      return;
    }
    setState(() {
      _week = monday == crew.weekStart ? null : monday;
      _weekData = null;
    });
    _loadWeek();
  }

  Future<void> _pickWeek() async {
    final crew = _crew;
    if (crew == null) return;
    final now = DateTime.now();
    final last = crew.weekStart.add(const Duration(days: 6));
    final picked = await showDatePicker(
      context: context,
      initialDate: _week ?? (now.isAfter(last) ? last : now),
      firstDate: crew.firstWeek,
      lastDate: now.isAfter(last) ? last : now,
      helpText: 'Pick any day of the week',
    );
    if (picked == null) return;
    final d = DateTime(picked.year, picked.month, picked.day);
    _goToWeek(d.subtract(Duration(days: d.weekday - 1)));
  }

  /// Runs a change, then reloads.
  Future<void> _run(Future<void> Function() action, {String? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
      if (mounted && done != null) CustomSnackBar.showSuccess(context, done);
    } on CrewException catch (e) {
      if (mounted) CustomSnackBar.showError(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    final name = await showCrewTextSheet(
      context,
      title: 'Start a crew',
      message:
          'Pick a name your friends will recognise. You can change it later.',
      hint: 'Night Owls',
      button: 'Create crew',
    );
    if (name != null) await _run(() => _service.create(name));
  }

  Future<void> _join() async {
    final code = await showCrewTextSheet(
      context,
      title: 'Join a crew',
      message:
          'Type the 6-letter code a friend sent you. The crew owner then '
          'lets you in.',
      hint: 'ABC234',
      button: 'Ask to join',
      code: true,
    );
    if (code != null) {
      await _run(() => _service.join(code), done: 'Request sent');
    }
  }

  Future<void> _invite() async {
    final name = await showCrewTextSheet(
      context,
      title: 'Add someone',
      message:
          'Type their vehnWay username. They get an invite on their Crews '
          'page and join when they say yes.',
      hint: 'username',
      button: 'Send invite',
      username: true,
    );
    if (name == null) return;
    String? sent;
    await _run(() async => sent = await _service.invite(name));
    if (mounted && sent != null) {
      CustomSnackBar.showSuccess(context, 'Invite sent to $sent');
    }
  }

  Future<void> _remove(CrewMember who) async {
    final yes = await showBrandSheet(
      context,
      icon: Icons.person_remove_rounded,
      title: 'Remove ${who.username}?',
      message:
          'They leave the crew and its board. If they ask to join again, '
          "it's your call.",
      primaryLabel: 'Remove',
      secondaryLabel: 'Cancel',
    );
    if (yes) {
      await _run(
        () => _service.remove(who.userId),
        done: '${who.username} removed',
      );
    }
  }

  Future<void> _share(Crew crew) async {
    await SharePlus.instance.share(
      ShareParams(
        text:
            'Join my crew "${crew.name}" on vehnWay and see who drives the '
            'smoothest this week. In the app, open Club, then Crew, tap Join '
            'with a code and type ${crew.inviteCode}',
      ),
    );
  }

  Future<void> _menu(Crew crew) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        Widget item(
          String id,
          IconData icon,
          String label, {
          bool red = false,
        }) => ListTile(
          leading: Icon(
            icon,
            color: red ? AppColors.error : AppColors.textMuted,
          ),
          title: Text(
            label,
            style: TextStyle(
              color: red ? AppColors.error : AppColors.text,
              fontSize: 15,
            ),
          ),
          onTap: () => Navigator.pop(ctx, id),
        );
        return _SheetBox(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (crew.isOwner) ...[
                item('add', Icons.person_add_alt_1_rounded, 'Add someone'),
                item('rename', Icons.edit_rounded, 'Rename crew'),
                item('code', Icons.refresh_rounded, 'New invite code'),
              ],
              item('leave', Icons.logout_rounded, 'Leave crew', red: true),
            ],
          ),
        );
      },
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'add':
        await _invite();
      case 'rename':
        final name = await showCrewTextSheet(
          context,
          title: 'Rename crew',
          message: 'Everyone in the crew sees the new name.',
          hint: 'Crew name',
          button: 'Save',
          initial: crew.name,
        );
        if (name != null) {
          await _run(() => _service.rename(name), done: 'Renamed');
        }
      case 'code':
        final yes = await showBrandSheet(
          context,
          icon: Icons.refresh_rounded,
          title: 'New invite code?',
          message:
              'The old code stops working. People already in the crew stay.',
          primaryLabel: 'New code',
          secondaryLabel: 'Cancel',
        );
        if (yes) await _run(_service.newCode, done: 'New code ready');
      case 'leave':
        final yes = await showBrandSheet(
          context,
          icon: Icons.logout_rounded,
          title: 'Leave ${crew.name}?',
          message:
              crew.members.length == 1
                  ? "You're the only one in it, so the crew will be deleted."
                  : crew.isOwner
                  ? 'The person who joined first becomes the owner.'
                  : 'You can ask to join again later.',
          primaryLabel: 'Leave',
          secondaryLabel: 'Stay',
        );
        if (yes) {
          setState(() {
            _week = null;
            _weekData = null;
            _tab = _Tab.board;
          });
          await _run(_service.leave, done: 'You left the crew');
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final crew = _crew;
    return Scaffold(
      backgroundColor:
          widget.embedded ? Colors.transparent : AppColors.darkBackground,
      body: BrandBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _TopBar(
                back: !widget.embedded,
                title: crew?.name ?? 'Crew',
                onInfo: () => showCrewInfo(context),
                onMenu: crew == null || _busy ? null : () => _menu(crew),
              ),
              if (crew != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                  child: PillSelector<_Tab>(
                    options: [
                      (_Tab.board, 'Leaderboard'),
                      (
                        _Tab.members,
                        crew.requests.isEmpty
                            ? 'Members'
                            : 'Members (${crew.requests.length})',
                      ),
                      (_Tab.stats, 'Stats'),
                    ],
                    selected: _tab,
                    onChanged: (t) => setState(() => _tab = t),
                  ),
                ),
              Expanded(child: _body(crew)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(Crew? crew) {
    if (_loading && crew == null) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppColors.heroTeal,
          strokeWidth: 2,
        ),
      );
    }
    if (_error != null && crew == null) {
      return _Message(
        text: _error!,
        button: 'Try again',
        onPressed: () {
          setState(() => _loading = true);
          _load();
        },
      );
    }
    final Widget child;
    if (crew == null) {
      child =
          _pending != null && _invites.isEmpty
              ? _Waiting(
                crewName: _pending!,
                busy: _busy,
                onCancel:
                    () =>
                        _run(_service.cancelRequest, done: 'Request cancelled'),
              )
              : _NoCrew(
                busy: _busy,
                invites: _invites,
                pending: _pending,
                onCreate: _create,
                onJoin: _join,
                onAnswer:
                    (i, accept) => _run(
                      () => _service.answerInvite(i.crewId, accept: accept),
                      done:
                          accept
                              ? 'Welcome to ${i.crewName}'
                              : 'Invite declined',
                    ),
              );
    } else {
      final picker = _WeekPicker(
        monday: _week ?? crew.weekStart,
        thisWeek: crew.weekStart,
        firstWeek: crew.firstWeek,
        onGo: _goToWeek,
        onPick: _pickWeek,
      );
      final data = _weekData;
      final viewing = _week ?? crew.weekStart;
      final ready = data != null && data.weekStart == viewing;
      child = switch (_tab) {
        _Tab.board => _Board(
          picker: picker,
          crew: crew,
          week: ready ? data : null,
          loading: _weekLoading,
          error: _weekError,
          isThisWeek: _week == null,
          onRetry: _loadWeek,
        ),
        _Tab.members => _Members(
          crew: crew,
          busy: _busy,
          onInvite: _invite,
          onShare: () => _share(crew),
          onRemove: _remove,
          onCancelInvite:
              (m) => _run(
                () => _service.cancelInvite(m.userId),
                done: 'Invite cancelled',
              ),
          onAnswer:
              (m, accept) => _run(
                () => _service.answer(m.userId, accept: accept),
                done: accept ? '${m.username} joined' : 'Request declined',
              ),
        ),
        _Tab.stats => _Stats(
          picker: picker,
          week: ready ? data : null,
          error: _weekError,
          onRetry: _loadWeek,
        ),
      };
    }
    return StarRefreshIndicator(onRefresh: _load, child: child);
  }
}

class _SheetBox extends StatelessWidget {
  const _SheetBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    margin: EdgeInsets.fromLTRB(
      12,
      0,
      12,
      12 + MediaQuery.paddingOf(context).bottom,
    ),
    padding: const EdgeInsets.symmetric(vertical: 8),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AppColors.borderStrong),
    ),
    child: child,
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.onMenu,
    required this.onInfo,
    this.back = true,
  });
  final String title;
  final bool back;
  final VoidCallback? onMenu;
  final VoidCallback onInfo;

  Widget _round(IconData icon, VoidCallback? onTap, [String? label]) =>
      Material(
        color: AppColors.cardFill,
        shape: CircleBorder(side: BorderSide(color: AppColors.cardBorder)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(
              icon,
              color: AppColors.text,
              size: 22,
              semanticLabel: label,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          if (back) ...[
            _round(Icons.arrow_back_rounded, () => Navigator.maybePop(context)),
            const SizedBox(width: 12),
          ] else
            const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BrandText.display(size: 26),
            ),
          ),
          _round(Icons.info_outline_rounded, onInfo, 'How crews work'),
          if (onMenu != null) ...[
            const SizedBox(width: 8),
            _round(Icons.more_horiz_rounded, onMenu, 'Crew options'),
          ],
        ],
      ),
    );
  }
}

class _NoCrew extends StatelessWidget {
  const _NoCrew({
    required this.busy,
    required this.invites,
    required this.pending,
    required this.onCreate,
    required this.onJoin,
    required this.onAnswer,
  });
  final bool busy;
  final List<CrewInvite> invites;
  final String? pending;
  final VoidCallback onCreate;
  final VoidCallback onJoin;
  final void Function(CrewInvite invite, bool accept) onAnswer;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        if (invites.isNotEmpty) ...[
          const _Heading('Invites'),
          for (final i in invites)
            _PersonRow(
              letter: i.crewName,
              title: i.crewName,
              subtitle:
                  'From ${i.invitedBy} · ${i.members} of 8'
                  '${pending != null ? ' · replaces your request' : ''}',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _RoundButton(
                    icon: Icons.close_rounded,
                    label: 'Decline',
                    onTap: busy ? null : () => onAnswer(i, false),
                  ),
                  const SizedBox(width: 8),
                  _RoundButton(
                    icon: Icons.check_rounded,
                    label: 'Join',
                    teal: true,
                    onTap: busy ? null : () => onAnswer(i, true),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 22),
        ],
        Text('Drive smooth,\ntogether.', style: BrandText.display(size: 34)),
        const SizedBox(height: 10),
        Text(
          'A private weekly board for you and up to 7 friends. Tap ⓘ for '
          'how it works.',
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 14,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 24),
        BrandButton(
          label: 'Start a crew',
          icon: Icons.add_rounded,
          loading: busy,
          onPressed: onCreate,
        ),
        const SizedBox(height: 10),
        BrandButton(
          label: 'Join with a code',
          secondary: true,
          onPressed: busy ? null : onJoin,
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.trailing});
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: AppColors.text,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
          ),
      ],
    ),
  );
}

/// ‹ This week › and a calendar to jump to any week since the crew began.
class _WeekPicker extends StatelessWidget {
  const _WeekPicker({
    required this.monday,
    required this.thisWeek,
    required this.firstWeek,
    required this.onGo,
    required this.onPick,
  });
  final DateTime monday;
  final DateTime thisWeek;
  final DateTime firstWeek;
  final void Function(DateTime monday) onGo;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final sunday = monday.add(const Duration(days: 6));
    final weeksAgo = thisWeek.difference(monday).inDays ~/ 7;
    final title = switch (weeksAgo) {
      0 => 'This week',
      1 => 'Last week',
      _ => '$weeksAgo weeks ago',
    };
    final range =
        monday.month == sunday.month
            ? '${monday.day}–${DateFormat('d MMM').format(sunday)}'
            : '${DateFormat('d MMM').format(monday)} – '
                '${DateFormat('d MMM').format(sunday)}';
    final canBack = monday.isAfter(firstWeek);
    final canNext = monday.isBefore(thisWeek);
    Widget arrow(IconData icon, String label, bool on, DateTime to) =>
        IconButton(
          onPressed: on ? () => onGo(to) : null,
          tooltip: label,
          icon: Icon(
            icon,
            color:
                on
                    ? AppColors.text
                    : AppColors.textMuted.withValues(alpha: 0.35),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        radius: 20,
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Row(
          children: [
            arrow(
              Icons.chevron_left_rounded,
              'Week before',
              canBack,
              monday.subtract(const Duration(days: 7)),
            ),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onPick,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            size: 15,
                            color: AppColors.heroTeal,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            title,
                            style: TextStyle(
                              color: AppColors.text,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        range,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            arrow(
              Icons.chevron_right_rounded,
              'Week after',
              canNext,
              monday.add(const Duration(days: 7)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Board extends StatelessWidget {
  const _Board({
    required this.picker,
    required this.crew,
    required this.week,
    required this.loading,
    required this.error,
    required this.isThisWeek,
    required this.onRetry,
  });
  final Widget picker;
  final Crew crew;
  final CrewWeek? week;
  final bool loading;
  final String? error;
  final bool isThisWeek;
  final VoidCallback onRetry;

  String _resets() {
    final left = crew.resetsAt.difference(DateTime.now());
    if (left.inDays >= 2) return 'Resets in ${left.inDays} days';
    if (left.inHours >= 2) return 'Resets in ${left.inHours} hours';
    return 'Resets tonight';
  }

  @override
  Widget build(BuildContext context) {
    // This week shows straight away from the crew; other weeks wait.
    final members = week?.members ?? (isThisWeek ? crew.members : null);
    final board = members?.where((m) => m.ranked).toList() ?? const [];
    final notYet = members?.where((m) => !m.ranked).toList() ?? const [];
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        picker,
        if (members == null)
          error != null
              ? _Retry(text: error!, onRetry: onRetry)
              : const Padding(
                padding: EdgeInsets.all(40),
                child: Center(
                  child: CircularProgressIndicator(
                    color: AppColors.heroTeal,
                    strokeWidth: 2,
                  ),
                ),
              )
        else ...[
          if (isThisWeek)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                _resets(),
                style: TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
            ),
          if (board.isEmpty)
            GlassCard(
              radius: 22,
              padding: const EdgeInsets.all(18),
              child: Text(
                isThisWeek ? 'No trips yet this week.' : 'No trips that week.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
              ),
            )
          else
            for (final m in board) _BoardRow(member: m),
          if (notYet.isNotEmpty && board.isNotEmpty) ...[
            const SizedBox(height: 14),
            _Heading(isThisWeek ? 'No trips yet' : 'No trips that week'),
          ],
          if (board.isNotEmpty)
            for (final m in notYet) _BoardRow(member: m),
        ],
      ],
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({required this.member});
  final CrewMember member;

  @override
  Widget build(BuildContext context) {
    final m = member;
    final first = m.rank == 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: 20,
        glow: first,
        padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: Text(
                m.rank?.toString() ?? '',
                style: BrandText.metric(
                  size: 18,
                  weight: FontWeight.w500,
                  color: first ? AppColors.heroTeal : AppColors.textMuted,
                ),
              ),
            ),
            _MemberAvatar(member: m, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          m.username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (m.isMe) ...[
                        const SizedBox(width: 6),
                        Text(
                          'you',
                          style: TextStyle(
                            color: AppColors.heroTeal,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    m.ranked
                        ? '${m.trips} ${m.trips == 1 ? 'trip' : 'trips'}'
                        : 'No trips yet',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (m.ranked && m.score != null)
              Text(
                m.score!.round().toString(),
                style: BrandText.metric(size: 30, weight: FontWeight.w400),
              ),
          ],
        ),
      ),
    );
  }
}

class _MemberAvatar extends StatelessWidget {
  const _MemberAvatar({required this.member, required this.size});
  final CrewMember member;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = member.avatar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.heroTeal.withValues(alpha: 0.14),
            border: Border.all(
              color: member.crowned ? AppColors.warning : AppColors.cardBorder,
              width: member.crowned ? 1.5 : 1,
            ),
            image:
                url == null || url.isEmpty
                    ? null
                    : DecorationImage(
                      image: NetworkImage(url),
                      fit: BoxFit.cover,
                    ),
          ),
          child:
              url == null || url.isEmpty
                  ? Text(
                    member.username.characters.first.toUpperCase(),
                    style: TextStyle(
                      color: AppColors.heroTeal,
                      fontSize: size * 0.4,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                  : null,
        ),
        if (member.crowned)
          Positioned(
            top: -size * 0.32,
            left: 0,
            right: 0,
            child: Icon(
              Icons.emoji_events_rounded,
              size: size * 0.42,
              color: AppColors.warning,
            ),
          ),
      ],
    );
  }
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.crew, required this.onShare});
  final Crew crew;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    if (crew.members.length >= 8) {
      return GlassCard(
        radius: 22,
        padding: const EdgeInsets.all(18),
        child: Text(
          'The crew is full (8 people).',
          style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
        ),
      );
    }
    return GlassCard(
      radius: 22,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Invite code',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Text(
            crew.inviteCode,
            style: BrandText.metric(
              size: 32,
              weight: FontWeight.w400,
            ).copyWith(letterSpacing: 6),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: BrandButton(
                  label: 'Copy code',
                  icon: Icons.copy_rounded,
                  height: 46,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: crew.inviteCode));
                    CustomSnackBar.showSuccess(context, 'Code copied');
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BrandButton(
                  label: 'Share',
                  icon: Icons.ios_share_rounded,
                  secondary: true,
                  height: 46,
                  onPressed: onShare,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            crew.isOwner
                ? 'Friends type it in Club, Crew, Join with a code. You accept '
                    'them here.'
                : 'Friends type it in Club, Crew, Join with a code. The owner '
                    'lets them in.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.teal = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool teal;

  @override
  Widget build(BuildContext context) => Material(
    color:
        teal ? AppColors.heroTeal.withValues(alpha: 0.16) : AppColors.cardFill,
    shape: CircleBorder(
      side: BorderSide(color: teal ? AppColors.heroTeal : AppColors.cardBorder),
    ),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Icon(
          icon,
          semanticLabel: label,
          size: 20,
          color: teal ? AppColors.heroTeal : AppColors.textMuted,
        ),
      ),
    ),
  );
}

/// One person (or crew) in a card: picture, name, a line, buttons.
class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.title,
    this.member,
    this.letter,
    this.subtitle,
    this.tag,
    this.trailing,
  });
  final CrewMember? member;
  final String? letter;
  final String title;
  final String? subtitle;
  final String? tag;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: 20,
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            member != null
                ? _MemberAvatar(member: member!, size: 40)
                : Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.heroTeal.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.groups_rounded,
                    color: AppColors.heroTeal,
                    size: 20,
                  ),
                ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (tag != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.heroTeal.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            tag!,
                            style: const TextStyle(
                              color: AppColors.heroTeal,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

class _Members extends StatelessWidget {
  const _Members({
    required this.crew,
    required this.busy,
    required this.onInvite,
    required this.onShare,
    required this.onRemove,
    required this.onCancelInvite,
    required this.onAnswer,
  });
  final Crew crew;
  final bool busy;
  final VoidCallback onInvite;
  final VoidCallback onShare;
  final void Function(CrewMember who) onRemove;
  final void Function(CrewMember who) onCancelInvite;
  final void Function(CrewMember who, bool accept) onAnswer;

  @override
  Widget build(BuildContext context) {
    final full = crew.members.length >= 8;
    final people = [...crew.members]..sort((a, b) {
      if (a.isOwner != b.isOwner) return a.isOwner ? -1 : 1;
      return a.username.toLowerCase().compareTo(b.username.toLowerCase());
    });
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        if (crew.isOwner && !full) ...[
          BrandButton(
            label: 'Add someone',
            icon: Icons.person_add_alt_1_rounded,
            height: 50,
            onPressed: busy ? null : onInvite,
          ),
          const SizedBox(height: 18),
        ],
        if (crew.requests.isNotEmpty) ...[
          const _Heading('Wants to join'),
          for (final r in crew.requests)
            _PersonRow(
              member: r,
              title: r.username,
              subtitle: 'Used your invite code',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _RoundButton(
                    icon: Icons.close_rounded,
                    label: 'Decline',
                    onTap: busy ? null : () => onAnswer(r, false),
                  ),
                  const SizedBox(width: 8),
                  _RoundButton(
                    icon: Icons.check_rounded,
                    label: 'Accept',
                    teal: true,
                    onTap: busy || full ? null : () => onAnswer(r, true),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
        ],
        if (crew.invited.isNotEmpty) ...[
          const _Heading('Invited'),
          for (final m in crew.invited)
            _PersonRow(
              member: m,
              title: m.username,
              subtitle: "Hasn't answered yet",
              trailing: _RoundButton(
                icon: Icons.close_rounded,
                label: 'Cancel invite',
                onTap: busy ? null : () => onCancelInvite(m),
              ),
            ),
          const SizedBox(height: 12),
        ],
        _Heading('Members', trailing: '${crew.members.length} of 8'),
        for (final m in people)
          _PersonRow(
            member: m,
            title: m.isMe ? '${m.username} (you)' : m.username,
            tag: m.isOwner ? 'Owner' : null,
            trailing:
                crew.isOwner && !m.isMe
                    ? _RoundButton(
                      icon: Icons.person_remove_rounded,
                      label: 'Remove ${m.username}',
                      onTap: busy ? null : () => onRemove(m),
                    )
                    : null,
          ),
        const SizedBox(height: 12),
        _InviteCard(crew: crew, onShare: onShare),
      ],
    );
  }
}

/// What the crew drove together that week, and since everyone joined.
class _Stats extends StatelessWidget {
  const _Stats({
    required this.picker,
    required this.week,
    required this.error,
    required this.onRetry,
  });
  final Widget picker;
  final CrewWeek? week;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final w = week;
    final soft = BentoTile.soft(true);
    Widget small(
      IconData icon,
      String label,
      String value, [
      String? unit,
    ]) => BentoTile(
      height: 95,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.heroTeal),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                ),
              ),
            ],
          ),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: BrandText.metric(size: 30, weight: FontWeight.w400),
              ),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    final best = w?.board.firstOrNull;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        picker,
        if (w == null)
          error != null
              ? _Retry(text: error!, onRetry: onRetry)
              : const Padding(
                padding: EdgeInsets.all(40),
                child: Center(
                  child: CircularProgressIndicator(
                    color: AppColors.heroTeal,
                    strokeWidth: 2,
                  ),
                ),
              )
        else ...[
          Row(
            children: [
              Expanded(
                flex: 11,
                child: BentoTile(
                  filled: true,
                  height: 200,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Driven together',
                        style: TextStyle(color: soft, fontSize: 13),
                      ),
                      const Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                w.km.toStringAsFixed(w.km >= 100 ? 0 : 1),
                                style: BrandText.metric(
                                  size: 46,
                                  weight: FontWeight.w400,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'km',
                            style: TextStyle(color: soft, fontSize: 14),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${w.trips} ${w.trips == 1 ? 'trip' : 'trips'} · '
                        '${w.members.where((m) => m.trips > 0 || m.km > 0).length}'
                        ' of ${w.members.length} drove',
                        style: TextStyle(color: soft, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 9,
                child: Column(
                  children: [
                    small(
                      Icons.speed_rounded,
                      'Crew average',
                      w.avgScore == null ? '–' : w.avgScore!.round().toString(),
                    ),
                    const SizedBox(height: 10),
                    small(
                      Icons.workspace_premium_rounded,
                      'Smoothest',
                      best == null ? '–' : best.username,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          BentoTile(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.heroTeal.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.all_inclusive_rounded,
                    color: AppColors.heroTeal,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Since you all joined',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${w.allTimeKm.toStringAsFixed(0)} km · '
                        '${w.allTimeTrips} '
                        '${w.allTimeTrips == 1 ? 'trip' : 'trips'}',
                        style: TextStyle(
                          color: AppColors.text,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _Retry extends StatelessWidget {
  const _Retry({required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => GlassCard(
    radius: 22,
    padding: const EdgeInsets.all(18),
    onTap: onRetry,
    child: Text(
      '$text Tap to try again.',
      style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
    ),
  );
}

class _Waiting extends StatelessWidget {
  const _Waiting({
    required this.crewName,
    required this.busy,
    required this.onCancel,
  });
  final String crewName;
  final bool busy;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      children: [
        GlassCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.heroTeal.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.hourglass_top_rounded,
                  color: AppColors.heroTeal,
                  size: 22,
                ),
              ),
              const SizedBox(height: 16),
              Text('Request sent', style: BrandText.display(size: 26)),
              const SizedBox(height: 8),
              Text(
                'Waiting for the owner of $crewName to let you in. Pull down '
                'to check again.',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        BrandButton(
          label: 'Cancel request',
          secondary: true,
          loading: busy,
          onPressed: onCancel,
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.text,
    required this.button,
    required this.onPressed,
  });
  final String text;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 14),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: 180,
              child: BrandButton(
                label: button,
                secondary: true,
                height: 46,
                onPressed: onPressed,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
