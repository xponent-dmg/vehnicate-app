/// Your crew and this week's board, as `my_crew()` returns it.
class Crew {
  const Crew({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.isOwner,
    required this.resetsAt,
    required this.members,
  });

  final String id;
  final String name;
  final String inviteCode;
  final bool isOwner;
  final DateTime resetsAt;
  final List<CrewMember> members;

  CrewMember? get me => members.where((m) => m.isMe).firstOrNull;
  List<CrewMember> get board => members.where((m) => m.qualified).toList();
  List<CrewMember> get notYet => members.where((m) => !m.qualified).toList();

  factory Crew.fromMap(Map<String, dynamic> m) => Crew(
    id: m['id'] as String,
    name: m['name'] as String,
    inviteCode: m['invite_code'] as String,
    isOwner: m['my_role'] == 'owner',
    resetsAt: DateTime.parse(m['resets_at'] as String),
    members: [
      for (final x in (m['members'] as List? ?? const []))
        CrewMember.fromMap(Map<String, dynamic>.from(x as Map)),
    ],
  );
}

class CrewMember {
  const CrewMember({
    required this.userId,
    required this.username,
    required this.avatar,
    required this.isOwner,
    required this.isMe,
    required this.trips,
    required this.score,
    required this.qualified,
    required this.rank,
    required this.crowned,
  });

  final String userId;
  final String username;
  final String? avatar;
  final bool isOwner;
  final bool isMe;

  /// Scored trips this week.
  final int trips;
  final double? score;
  final bool qualified;
  final int? rank;

  /// Won last week.
  final bool crowned;

  /// Scored trips still needed to appear on the board.
  int get tripsToQualify => qualified ? 0 : (2 - trips).clamp(1, 2);

  factory CrewMember.fromMap(Map<String, dynamic> m) => CrewMember(
    userId: m['user_id'] as String,
    username: m['username'] as String? ?? 'Driver',
    avatar: m['avatar'] as String?,
    isOwner: m['role'] == 'owner',
    isMe: m['is_me'] == true,
    trips: (m['trips'] as num?)?.toInt() ?? 0,
    score: (m['score'] as num?)?.toDouble(),
    qualified: m['qualified'] == true,
    rank: (m['rank'] as num?)?.toInt(),
    crowned: m['crowned'] == true,
  );
}
