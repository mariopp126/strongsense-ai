import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:strongsense/data/remote/coach_api_client.dart';
import 'package:strongsense/data/services/coach_service.dart';
import 'package:strongsense_core/strongsense_core.dart';

const OnboardingProfile _profile = OnboardingProfile(
  goal: TrainingGoal.hypertrophy,
  experience: ExperienceLevel.beginner,
  daysPerWeek: 2,
  sessionMinutes: 45,
  equipment: EquipmentAccess.fullGym,
);

Map<String, dynamic> _proposal({double benchLoad = 60}) => <String, dynamic>{
  'name': 'AI Hypertrophy 2-Day',
  'days': <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'day-1',
      'title': 'Upper',
      'focus': 'upper',
      'exercises': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'ex-bench',
          'name': 'Bench Press',
          'role': 'main',
          'setTargets': <Map<String, dynamic>>[
            <String, dynamic>{
              'reps': 8,
              'repsMax': null,
              'loadKg': benchLoad,
              'rpeCap': 8.0,
            },
          ],
        },
        <String, dynamic>{
          'id': 'ex-barbell-row',
          'name': 'Barbell Row',
          'role': 'accessory',
          'setTargets': <Map<String, dynamic>>[
            <String, dynamic>{
              'reps': 10,
              'repsMax': 12,
              'loadKg': 50,
              'rpeCap': null,
            },
          ],
        },
      ],
    },
    <String, dynamic>{
      'id': 'day-2',
      'title': 'Lower',
      'focus': 'lower',
      'exercises': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'ex-squat',
          'name': 'Squat',
          'role': 'main',
          'setTargets': <Map<String, dynamic>>[
            <String, dynamic>{
              'reps': 8,
              'repsMax': null,
              'loadKg': 70,
              'rpeCap': 8.0,
            },
          ],
        },
        <String, dynamic>{
          'id': 'ex-rdl',
          'name': 'Romanian Deadlift',
          'role': 'accessory',
          'setTargets': <Map<String, dynamic>>[
            <String, dynamic>{
              'reps': 10,
              'repsMax': 12,
              'loadKg': 60,
              'rpeCap': null,
            },
          ],
        },
      ],
    },
  ],
  'notes': 'Refined by the coach.',
};

CoachProgramResponse _response({double benchLoad = 60, String? unknownId}) {
  final proposal = _proposal(benchLoad: benchLoad);
  if (unknownId != null) {
    final days = proposal['days']! as List<Map<String, dynamic>>;
    final exercises = days.first['exercises']! as List<Map<String, dynamic>>;
    exercises.first['id'] = unknownId;
  }
  return CoachProgramResponse(
    source: 'llm',
    program: proposal,
    meta: const CoachProgramMeta(model: 'fake-model'),
  );
}

class _FakeCoachClient extends CoachApiClient {
  _FakeCoachClient({this.response, this.error}) : super(baseUrl: 'http://fake');

  final CoachProgramResponse? response;
  final Object? error;
  int calls = 0;

  @override
  Future<CoachProgramResponse> generateProgram(
    CoachProgramRequest request,
  ) async {
    calls += 1;
    if (error != null) {
      throw error!;
    }
    return response!;
  }
}

class _CapturingHttpClient extends http.BaseClient {
  http.Request? request;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    this.request = request as http.Request;
    final body = jsonEncode(<String, dynamic>{
      'contractVersion': 1,
      'source': 'llm',
      'program': _proposal(),
      'meta': <String, dynamic>{
        'provider': 'test',
        'model': 'test-model',
        'latencyMs': 12,
        'clamped': false,
        'droppedExercises': 0,
      },
    });
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(body)),
      200,
      request: request,
      headers: <String, String>{'content-type': 'application/json'},
    );
  }
}

void main() {
  test('coaching disabled keeps the deterministic program', () async {
    final client = _FakeCoachClient(response: _response());
    final service = CoachService(
      settings: const AppSettings(coachEnabled: false),
      client: client,
    );
    final fallback = ProgramGenerator.generate(
      profile: _profile,
      current: ProgramSeed.powerbuilding(),
      increments: const Increments(),
    );

    final result = await service.refineProgram(_profile, fallback);

    expect(client.calls, 0);
    expect(result.aiUsed, isFalse);
    expect(result.program.id, fallback.id);
  });

  test('applies a valid AI proposal', () async {
    final client = _FakeCoachClient(response: _response());
    final service = CoachService(
      settings: const AppSettings(
        coachEnabled: true,
        coachBaseUrl: 'http://fake',
      ),
      client: client,
    );
    final fallback = ProgramGenerator.generate(
      profile: _profile,
      current: ProgramSeed.powerbuilding(),
      increments: const Increments(),
    );

    final result = await service.refineProgram(_profile, fallback);

    expect(client.calls, 1);
    expect(result.aiUsed, isTrue);
    expect(result.program.name, 'AI Hypertrophy 2-Day');
    expect(result.program.days, hasLength(2));
    expect(result.program.id, 'program-ai-hypertrophy-2d-45m');
  });

  test('unknown exercise ids fall back to the deterministic program', () async {
    final client = _FakeCoachClient(
      response: _response(unknownId: 'ex-invented-lift'),
    );
    final service = CoachService(
      settings: const AppSettings(
        coachEnabled: true,
        coachBaseUrl: 'http://fake',
      ),
      client: client,
    );
    final fallback = ProgramGenerator.generate(
      profile: _profile,
      current: ProgramSeed.powerbuilding(),
      increments: const Increments(),
    );

    final result = await service.refineProgram(_profile, fallback);

    expect(result.aiUsed, isFalse);
    expect(result.fallbackUsed, isTrue);
    expect(result.program.id, fallback.id);
    expect(result.aiError, contains('ex-invented-lift'));
  });

  test('network errors fall back silently', () async {
    final client = _FakeCoachClient(
      error: const CoachApiException(code: 'timeout', message: 'timeout'),
    );
    final service = CoachService(
      settings: const AppSettings(
        coachEnabled: true,
        coachBaseUrl: 'http://fake',
      ),
      client: client,
    );
    final fallback = ProgramGenerator.generate(
      profile: _profile,
      current: ProgramSeed.powerbuilding(),
      increments: const Increments(),
    );

    final result = await service.refineProgram(_profile, fallback);

    expect(result.aiUsed, isFalse);
    expect(result.program.id, fallback.id);
  });

  test('clamps AI loads to the profile max', () async {
    const profile = OnboardingProfile(
      goal: TrainingGoal.hypertrophy,
      experience: ExperienceLevel.beginner,
      daysPerWeek: 2,
      sessionMinutes: 45,
      equipment: EquipmentAccess.fullGym,
      liftMaxKg: LiftMaxes(benchKg: 80),
    );
    final client = _FakeCoachClient(response: _response(benchLoad: 200));
    final service = CoachService(
      settings: const AppSettings(
        coachEnabled: true,
        coachBaseUrl: 'http://fake',
      ),
      client: client,
    );
    final fallback = ProgramGenerator.generate(
      profile: profile,
      current: ProgramSeed.powerbuilding(),
      increments: const Increments(),
    );

    final result = await service.refineProgram(profile, fallback);

    expect(result.aiUsed, isTrue);
    final bench = result.program.days.first.exerciseById('ex-bench')!;
    expect(bench.setTargets.first.loadKg, 80);
  });

  test(
    'client posts the program contract with auth and a 20s timeout',
    () async {
      final httpClient = _CapturingHttpClient();
      final client = CoachApiClient(
        baseUrl: 'http://fake',
        coachToken: 'secret-token',
        client: httpClient,
      );
      const request = CoachProgramRequest(profile: _profile, locale: 'es');

      final response = await client.generateProgram(request);

      expect(response.source, 'llm');
      expect(response.meta.model, 'test-model');
      final captured = httpClient.request!;
      expect(captured.url.path, '/v1/coach/program');
      expect(captured.headers['Authorization'], 'Bearer secret-token');
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['contractVersion'], 1);
      expect(body['catalogVersion'], ExerciseCatalog.version);
      final profile = body['profile'] as Map<String, dynamic>;
      expect(profile['goal'], 'hypertrophy');
      expect(profile['daysPerWeek'], 2);
      expect(CoachApiClient.programTimeout, const Duration(seconds: 20));
    },
  );
}
