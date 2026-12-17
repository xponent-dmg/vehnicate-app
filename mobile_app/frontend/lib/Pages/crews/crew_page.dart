import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vehnway/Pages/crews/crew_sheets.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/brand/brand_sheet.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/Widgets/star_refresh_indicator.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/models/crew_model.dart';
import 'package:vehnway/services/supabase/crew_service.dart';

/// Your crew: this week's board of average trip safety scores.
class CrewPage extends StatefulWidget {
  const CrewPage({super.key, this.loader, this.embedded = false});

  /// Shown as a tab in the bottom bar: no back button, no own background.
  final bool embedded;

  /// Stands in for the database in tests.
  @visibleForTesting
  final Future<CrewStatus> Function()? loader;

  @override
  State<CrewPage> createState() => _CrewPageState();
}

class _CrewPageState extends State<CrewPage> {
  final _service = CrewService();
  Crew? _crew;
  String? _pending;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _crew = _service.current.value?.crew;
    _pending = _service.current.value?.pendingCrew;
    _load();
  }

  Future<void> _load() async {
    try {
      final status = await (widget.loader ?? _service.myCrew)();
      if (!mounted) return;
      setState(() {
        _crew = status.crew;
        _pending = status.pendingCrew;
        _error = null;
        _loading = false;
      });
    } on CrewException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  /// Runs a change, then reloads the board.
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

  Future<void> _share(Crew crew) async {
    await SharePlus.instance.share(
      ShareParams(
        text:
            'Join my crew "${crew.name}" on vehnWay and see who drives the '
            'smoothest this week. In the app, open Crews, tap Join with a '
            'code and type ${crew.inviteCode}',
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
        return Container(
          margin: EdgeInsets.fromLTRB(
            12,
            0,
            12,
            12 + MediaQuery.paddingOf(ctx).bottom,
          ),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.borderStrong),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (crew.isOwner) ...[
                item('rename', Icons.edit_rounded, 'Rename crew'),
                item('code', Icons.refresh_rounded, 'New invite code'),
                if (crew.members.length > 1)
                  item('remove', Icons.person_remove_rounded, 'Remove someone'),
              ],
              item('leave', Icons.logout_rounded, 'Leave crew', red: true),
            ],
          ),
        );
      },
    );
    if (!mounted || choice == null) return;
    switch (choice) {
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
      case 'remove':
        await _pickToRemove(crew);
      case 'leave':
        final yes = await showBrandSheet(
          context,
          icon: Icons.logout_rounded,
          title: 'Leave ${crew.name}?',
          message:
              crew.members.length == 1
                  ? "You're the only one in it, so the crew will be deleted."
                  : 'You can ask to join again later.',
          primaryLabel: 'Leave',
          secondaryLabel: 'Stay',
        );
        if (yes) await _run(_service.leave, done: 'You left the crew');
    }
  }

  Future<void> _pickToRemove(Crew crew) async {
    final others = crew.members.where((m) => !m.isMe).toList();
    final who = await showModalBottomSheet<CrewMember>(
      context: context,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => Container(
            margin: EdgeInsets.fromLTRB(
              12,
              0,
              12,
              12 + MediaQuery.paddingOf(ctx).bottom,
            ),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.borderStrong),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final m in others)
                  ListTile(
                    leading: _MemberAvatar(member: m, size: 34),
                    title: Text(
                      m.username,
                      style: TextStyle(color: AppColors.text),
                    ),
                    onTap: () => Navigator.pop(ctx, m),
                  ),
              ],
            ),
          ),
    );
    if (!mounted || who == null) return;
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
                onMenu: crew == null || _busy ? null : () => _menu(crew),
              ),
              Expanded(
                child:
                    _loading && crew == null
                        ? const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.heroTeal,
                            strokeWidth: 2,
                          ),
                        )
                        : _error != null && crew == null
                        ? _Message(
                          text: _error!,
                          button: 'Try again',
                          onPressed: () {
                            setState(() => _loading = true);
                            _load();
                          },
                        )
                        : StarRefreshIndicator(
                          onRefresh: _load,
                          child:
                              crew != null
                                  ? _Board(
                                    crew: crew,
                                    busy: _busy,
                                    onShare: () => _share(crew),
                                    onAnswer:
                                        (m, accept) => _run(
                                          () => _service.answer(
                                            m.userId,
                                            accept: accept,
                                          ),
                                          done:
                                              accept
                                                  ? '${m.username} joined'
                                                  : 'Request declined',
                                        ),
                                  )
                                  : _pending != null
                                  ? _Waiting(
                                    crewName: _pending!,
                                    busy: _busy,
                                    onCancel:
                                        () => _run(
                                          _service.cancelRequest,
                                          done: 'Request cancelled',
                                        ),
                                  )
                                  : _NoCrew(
                                    busy: _busy,
                                    onCreate: _create,
                                    onJoin: _join,
                                  ),
                        ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onMenu, this.back = true});
  final String title;
  final bool back;
  final VoidCallback? onMenu;

  Widget _round(IconData icon, VoidCallback? onTap) => Material(
    color: AppColors.cardFill,
    shape: CircleBorder(side: BorderSide(color: AppColors.cardBorder)),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Icon(icon, color: AppColors.text, size: 22),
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
          if (onMenu != null) _round(Icons.more_horiz_rounded, onMenu),
        ],
      ),
    );
  }
}

class _NoCrew extends StatelessWidget {
  const _NoCrew({
    required this.busy,
    required this.onCreate,
    required this.onJoin,
  });
  final bool busy;
  final VoidCallback onCreate;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.heroTeal),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: AppColors.textBody,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20,
        24,
        20,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        Text('Drive smooth,\ntogether.', style: BrandText.display(size: 34)),
        const SizedBox(height: 22),
        GlassCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 6),
          child: Column(
            children: [
              point(
                Icons.groups_rounded,
                'Make a crew of 2 to 8 friends or family.',
              ),
              point(
                Icons.speed_rounded,
                'Every week, each of you gets the average safety score of '
                'your trips. Driving more never helps, driving smoother does.',
              ),
              point(
                Icons.workspace_premium_rounded,
                "Best average on Sunday night wears next week's crown.",
              ),
              point(
                Icons.lock_outline_rounded,
                'Your crew sees your username and score, never your routes '
                'or places.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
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

class _Board extends StatelessWidget {
  const _Board({
    required this.crew,
    required this.busy,
    required this.onShare,
    required this.onAnswer,
  });
  final Crew crew;
  final bool busy;
  final VoidCallback onShare;
  final void Function(CrewMember who, bool accept) onAnswer;

  String _resets() {
    final left = crew.resetsAt.difference(DateTime.now());
    if (left.inDays >= 2) return 'Resets in ${left.inDays} days';
    if (left.inHours >= 2) return 'Resets in ${left.inHours} hours';
    return 'Resets tonight';
  }

  @override
  Widget build(BuildContext context) {
    final board = crew.board;
    final notYet = crew.notYet;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
          child: Text(
            '${_resets()}  ·  ${crew.members.length} of 8',
            style: TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
        ),
        if (crew.requests.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              'Wants to join',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final r in crew.requests)
            _RequestRow(
              who: r,
              busy: busy,
              full: crew.members.length >= 8,
              onAnswer: (accept) => onAnswer(r, accept),
            ),
          const SizedBox(height: 18),
        ],
        if (board.isEmpty)
          GlassCard(
            radius: 22,
            padding: const EdgeInsets.all(18),
            child: Text(
              'No trips yet this week. Trips of 1 km or more count, and show '
              'up here about 10 minutes after they end.',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
          )
        else
          for (final m in board) _BoardRow(member: m),
        if (notYet.isNotEmpty) ...[
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              'No trips yet this week',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final m in notYet) _BoardRow(member: m),
        ],
        const SizedBox(height: 18),
        _InviteCard(crew: crew, onShare: onShare),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            'Score = the average safety of your trips this week (1 km or '
            'more). Harsh braking, harsh starts and sharp turns lower it; '
            'driving more never raises it.',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ),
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
            'Friends type it in Crews, Join with a code. You accept them here.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({
    required this.who,
    required this.busy,
    required this.full,
    required this.onAnswer,
  });
  final CrewMember who;
  final bool busy;
  final bool full;
  final void Function(bool accept) onAnswer;

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String tip, bool accept) => Material(
      color:
          accept
              ? AppColors.heroTeal.withValues(alpha: 0.16)
              : AppColors.cardFill,
      shape: CircleBorder(
        side: BorderSide(
          color: accept ? AppColors.heroTeal : AppColors.cardBorder,
        ),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: busy || (accept && full) ? null : () => onAnswer(accept),
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Icon(
            icon,
            semanticLabel: tip,
            size: 20,
            color: accept ? AppColors.heroTeal : AppColors.textMuted,
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: 20,
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            _MemberAvatar(member: who, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                who.username,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            button(Icons.close_rounded, 'Decline', false),
            const SizedBox(width: 8),
            button(Icons.check_rounded, 'Accept', true),
          ],
        ),
      ),
    );
  }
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
