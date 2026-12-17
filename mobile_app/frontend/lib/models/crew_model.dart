/// What `my_crew()` says: your crew, a request still waiting, or neither.
class CrewStatus {
  const CrewStatus({this.crew, this.pendingCrew});
  final Crew? crew;

  /// Name of the crew you asked to join, while the owner hasn't answered.
  final String? pendingCrew;

  static CrewStatus fromResult(Object? r) {
    if (r == null) return const CrewStatus();
    final m = Map<String, dynamic>.from(r as Map);
    if (m['pending'] case final Map p) {
      return CrewStatus(pendingCrew: p['crew_name'] as String?);
    }
    return CrewStatus(crew: Crew.fromMap(m));
  }
}

/// Your crew and this week's board.
class Crew {
  const Crew({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.isOwner,
    required this.resetsAt,
    required this.members,
    this.requests = const [],
  });

  final String id;
  final String name;
  final String inviteCode;
  final bool isOwner;
  final DateTime resetsAt;
  final List<CrewMember> members;

  /// People asking to join. Only the owner gets these.
  final List<CrewMember> requests;

  CrewMember? get me => members.where((m) => m.isMe).firstOrNull;
  List<CrewMember> get board => members.where((m) => m.ranked).toList();
  List<CrewMember> get notYet => members.where((m) => !m.ranked).toList();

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
    requests: [
      for (final x in (m['requests'] as List? ?? const []))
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

  /// Null until they have a scored trip this week.
  final int? rank;
  bool get ranked => rank != null;

  /// Won last week.
  final bool crowned;

  factory CrewMember.fromMap(Map<String, dynamic> m) => CrewMember(
    userId: m['user_id'] as String,
    username: m['username'] as String? ?? 'Driver',
    avatar: m['avatar'] as String?,
    isOwner: m['role'] == 'owner',
    isMe: m['is_me'] == true,
    trips: (m['trips'] as num?)?.toInt() ?? 0,
    score: (m['score'] as num?)?.toDouble(),
    rank: (m['rank'] as num?)?.toInt(),
    crowned: m['crowned'] == true,
  );
}
