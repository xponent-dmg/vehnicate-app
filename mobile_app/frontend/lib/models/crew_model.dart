/// What `my_crew()` says: your crew, a request still waiting, or neither.
class CrewStatus {
  const CrewStatus({this.crew, this.pendingCrew});
  final Crew? crew;

  /// Name of the crew you asked to join, while the owner hasn't answered.
  final String? pendingCrew;

  static CrewStatus fromResult(Object? r) {
    if (r == null) return const CrewStatus();
    final m = Map<String, dynamic>.from(r as Map);
    if (!m.containsKey('id')) {
      return CrewStatus(
        pendingCrew: (m['pending'] as Map?)?['crew_name'] as String?,
      );
    }
    return CrewStatus(crew: Crew.fromMap(m));
  }
}

/// One week of a crew: the board, and what everyone drove together.
class CrewWeek {
  const CrewWeek({
    required this.weekStart,
    required this.firstWeek,
    required this.thisWeek,
    required this.members,
    required this.km,
    required this.trips,
    required this.avgScore,
    required this.allTimeKm,
    required this.allTimeTrips,
  });

  /// Mondays, India time.
  final DateTime weekStart;
  final DateTime firstWeek;
  final DateTime thisWeek;
  final List<CrewMember> members;

  /// Together, that week.
  final double km;
  final int trips;
  final double? avgScore;

  /// Together, every trip the members have ever driven.
  final double allTimeKm;
  final int allTimeTrips;

  List<CrewMember> get board => members.where((m) => m.ranked).toList();
  List<CrewMember> get notYet => members.where((m) => !m.ranked).toList();
  bool get isThisWeek => weekStart == thisWeek;

  factory CrewWeek.fromMap(Map<String, dynamic> m) {
    final t = Map<String, dynamic>.from(m['totals'] as Map? ?? const {});
    final a = Map<String, dynamic>.from(m['all_time'] as Map? ?? const {});
    return CrewWeek(
      weekStart: DateTime.parse(m['week_start'] as String),
      firstWeek: DateTime.parse(m['created_week'] as String),
      thisWeek: DateTime.parse(m['this_week'] as String),
      members: [
        for (final x in (m['members'] as List? ?? const []))
          CrewMember.fromMap(Map<String, dynamic>.from(x as Map)),
      ],
      km: (t['km'] as num?)?.toDouble() ?? 0,
      trips: (t['trips'] as num?)?.toInt() ?? 0,
      avgScore: (t['avg_score'] as num?)?.toDouble(),
      allTimeKm: (a['km'] as num?)?.toDouble() ?? 0,
      allTimeTrips: (a['trips'] as num?)?.toInt() ?? 0,
    );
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
    required this.weekStart,
    required this.firstWeek,
    this.requests = const [],
  });

  final String id;
  final String name;

  /// Only the owner gets it: only they invite people.
  final String? inviteCode;
  final bool isOwner;
  final DateTime resetsAt;
  final List<CrewMember> members;

  /// This week's Monday, and the Monday of the week the crew began.
  final DateTime weekStart;
  final DateTime firstWeek;

  /// People asking to join. Only the owner gets these.
  final List<CrewMember> requests;

  CrewMember? get me => members.where((m) => m.isMe).firstOrNull;
  List<CrewMember> get board => members.where((m) => m.ranked).toList();
  List<CrewMember> get notYet => members.where((m) => !m.ranked).toList();

  factory Crew.fromMap(Map<String, dynamic> m) => Crew(
    id: m['id'] as String,
    name: m['name'] as String,
    inviteCode: m['invite_code'] as String?,
    isOwner: m['my_role'] == 'owner',
    resetsAt: DateTime.parse(m['resets_at'] as String),
    weekStart: DateTime.parse(m['week_start'] as String),
    firstWeek: DateTime.parse((m['created_week'] ?? m['week_start']) as String),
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
    this.km = 0,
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

  /// Km driven that week (only from crew_week).
  final double km;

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
    km: (m['km'] as num?)?.toDouble() ?? 0,
  );
}
