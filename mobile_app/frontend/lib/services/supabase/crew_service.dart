import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vehnway/models/crew_model.dart';
import 'package:vehnway/services/supabase/supabase_core_service.dart';
import 'package:vehnway/utils/app_logger.dart';

class CrewException implements Exception {
  const CrewException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Calls the crew functions in the database. The tables themselves are
/// closed to the app.
class CrewService {
  static final CrewService _instance = CrewService._();
  factory CrewService() => _instance;
  CrewService._();

  final _core = SupabaseCoreService();

  /// The last status loaded, for the Home card. Null: not loaded yet.
  final ValueNotifier<CrewStatus?> current = ValueNotifier(null);

  Future<CrewStatus> myCrew() async {
    final status = CrewStatus.fromResult(await _call('my_crew'));
    current.value = status;
    return status;
  }

  Future<void> create(String name) => _call('create_crew', {'p_name': name});

  /// Sends a request; the owner lets you in.
  Future<void> join(String code) => _call('join_crew', {'p_code': code});
  Future<void> cancelRequest() => _call('cancel_crew_request');
  Future<void> answer(String userId, {required bool accept}) =>
      _call('answer_crew_request', {'p_user': userId, 'p_accept': accept});

  /// Owner: invite by username. Returns the username as saved.
  Future<String> invite(String username) async {
    final r = await _call('invite_to_crew', {'p_username': username});
    return (r as Map?)?['username'] as String? ?? username;
  }

  Future<void> cancelInvite(String userId) =>
      _call('cancel_crew_invite', {'p_user': userId});
  Future<void> answerInvite(String crewId, {required bool accept}) =>
      _call('answer_crew_invite', {'p_crew': crewId, 'p_accept': accept});

  /// Any week's board and the crew's numbers. [day]: any day of that week.
  Future<CrewWeek> week(DateTime day) async {
    final d =
        '${day.year}-${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final r = await _call('crew_week', {'p_week': d});
    return CrewWeek.fromMap(Map<String, dynamic>.from(r as Map));
  }

  Future<void> leave() => _call('leave_crew');
  Future<void> remove(String userId) =>
      _call('remove_from_crew', {'p_user': userId});
  Future<void> rename(String name) => _call('rename_crew', {'p_name': name});
  Future<void> newCode() => _call('new_invite_code');

  Future<dynamic> _call(String fn, [Map<String, dynamic>? params]) async {
    try {
      final client = await _core.getAuthenticatedClient();
      return await client.rpc(fn, params: params);
    } on PostgrestException catch (e, stack) {
      AppLogger.error('Crew $fn refused: ${e.message}', e, stack);
      throw CrewException(switch (e.message) {
        'ALREADY_IN_CREW' => "You're already in a crew. Leave it first.",
        'NO_SUCH_CODE' => 'No crew has that code. Check the letters.',
        'CREW_FULL' => 'That crew is full (8 people).',
        'BAD_NAME' => 'Give the crew a name of up to 30 letters.',
        'NOT_OWNER' => 'Only the crew owner can do that.',
        'NO_SUCH_REQUEST' => 'That request was already answered or cancelled.',
        'NO_SUCH_USER' => 'Nobody has that username. Check the spelling.',
        'ALREADY_MEMBER' => "They're already in your crew.",
        'NO_SUCH_INVITE' => 'That invite was cancelled.',
        'NOT_IN_CREW' => "You're not in this crew any more.",
        'NO_PROFILE' => 'Finish your profile first.',
        'NOT_AUTHENTICATED' => 'Please sign in again.',
        _ when e.code == 'PGRST202' => 'Crews are not switched on yet.',
        _ => "That didn't work. Please try again.",
      });
    } catch (e, stack) {
      AppLogger.error('Crew $fn failed', e, stack);
      throw const CrewException("Couldn't reach vehnWay. Check your internet.");
    }
  }
}
