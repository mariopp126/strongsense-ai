import 'dart:convert';
import 'dart:io';

import 'package:strongsense_core/strongsense_core.dart';
import 'package:test/test.dart';

Map<String, dynamic> _fixture(String name) {
  final file = File('../../docs/contract/$name');
  expect(file.existsSync(), isTrue, reason: 'missing $name');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

void main() {
  group('Program contract fixtures', () {
    test('request example round-trips through the request codec', () {
      final requestJson = _fixture('program-request.example.json');
      final profile = OnboardingProfile.fromJson(
        Map<String, dynamic>.from(requestJson['profile'] as Map),
      );
      final request = CoachProgramRequest(
        profile: profile,
        locale: requestJson['locale'] as String,
      );

      final profileJson = request.toJson()['profile']! as Map<String, dynamic>;
      expect(profileJson['goal'], 'strength');
      expect(profileJson['daysPerWeek'], 4);
      expect(profileJson['liftMaxKg'], <String, dynamic>{
        'squatKg': 140.0,
        'benchKg': 100.0,
        'deadliftKg': 180.0,
      });
      expect(profileJson['priorityMuscles'], isEmpty);
      expect(profileJson['weakestLift'], 'bench');
      expect(request.toJson()['catalogVersion'], ExerciseCatalog.version);
    });

    test('response example passes the app proposal validator', () {
      final requestJson = _fixture('program-request.example.json');
      final profile = OnboardingProfile.fromJson(
        Map<String, dynamic>.from(requestJson['profile'] as Map),
      );
      final response = CoachProgramResponse.fromJson(
        _fixture('program-response.example.json'),
      );

      final result = ProgramProposalValidator.validate(
        response.program,
        profile: profile,
        programId: 'program-ai-test',
      );

      expect(result.issues, isEmpty);
      expect(result.isValid, isTrue);
      final program = result.program!;
      expect(program.id, 'program-ai-test');
      expect(program.days, hasLength(4));
      expect(program.days.every((day) => day.mainExercises.isNotEmpty), isTrue);
      expect(response.source, 'llm');
      expect(response.meta.model, 'test-model');
    });

    test('the app clamps a proposal load above the profile max', () {
      final requestJson = _fixture('program-request.example.json');
      final profile = OnboardingProfile.fromJson(
        Map<String, dynamic>.from(requestJson['profile'] as Map),
      );
      final responseJson = _fixture('program-response.example.json');
      final programJson = Map<String, dynamic>.from(
        responseJson['program'] as Map,
      );
      final days = List<dynamic>.from(programJson['days'] as List);
      final firstDay = Map<String, dynamic>.from(days.first as Map);
      final exercises = List<dynamic>.from(firstDay['exercises'] as List);
      final squat = Map<String, dynamic>.from(exercises.first as Map);
      final sets = List<dynamic>.from(squat['setTargets'] as List);
      final firstSet = Map<String, dynamic>.from(sets.first as Map);
      firstSet['loadKg'] = 300.0;
      sets[0] = firstSet;
      squat['setTargets'] = sets;
      exercises[0] = squat;
      firstDay['exercises'] = exercises;
      days[0] = firstDay;
      programJson['days'] = days;

      final result = ProgramProposalValidator.validate(
        programJson,
        profile: profile,
      );

      expect(result.isValid, isTrue);
      expect(
        result.program!.days.first.exercises.first.setTargets.first.loadKg,
        140,
      );
    });

    test('rejects an unknown envelope version or source', () {
      final json = _fixture('program-response.example.json');
      final wrongVersion = Map<String, dynamic>.from(json)
        ..['contractVersion'] = 2;
      expect(
        () => CoachProgramResponse.fromJson(wrongVersion),
        throwsA(isA<FormatException>()),
      );
      final wrongSource = Map<String, dynamic>.from(json)..['source'] = 'rules';
      expect(
        () => CoachProgramResponse.fromJson(wrongSource),
        throwsA(isA<FormatException>()),
      );
    });

    test('canonicalizes proposal exercise names to the requested locale', () {
      final requestJson = _fixture('program-request.example.json');
      final profile = OnboardingProfile.fromJson(
        Map<String, dynamic>.from(requestJson['profile'] as Map),
      );
      final response = CoachProgramResponse.fromJson(
        _fixture('program-response.example.json'),
      );
      final proposal = Map<String, dynamic>.from(response.program);
      final days = List<dynamic>.from(proposal['days'] as List);
      final firstDay = Map<String, dynamic>.from(days.first as Map);
      final exercises = List<dynamic>.from(firstDay['exercises'] as List);
      final squat = Map<String, dynamic>.from(exercises.first as Map)
        ..['name'] = 'Totally Invented Name';
      exercises[0] = squat;
      firstDay['exercises'] = exercises;
      days[0] = firstDay;
      proposal['days'] = days;

      final result = ProgramProposalValidator.validate(
        proposal,
        profile: profile,
        locale: 'es',
      );

      expect(result.isValid, isTrue);
      expect(result.program!.days.first.exercises.first.name, 'Sentadilla');
    });

    test('rejects a strength proposal with no main lift', () {
      final requestJson = _fixture('program-request.example.json');
      final profile = OnboardingProfile.fromJson(
        Map<String, dynamic>.from(requestJson['profile'] as Map),
      );
      final response = CoachProgramResponse.fromJson(
        _fixture('program-response.example.json'),
      );
      final programJson = Map<String, dynamic>.from(response.program);
      final days = List<dynamic>.from(programJson['days'] as List);
      for (var dayIndex = 0; dayIndex < days.length; dayIndex++) {
        final day = Map<String, dynamic>.from(days[dayIndex] as Map);
        final exercises = List<dynamic>.from(day['exercises'] as List);
        for (
          var exerciseIndex = 0;
          exerciseIndex < exercises.length;
          exerciseIndex++
        ) {
          final exercise = Map<String, dynamic>.from(
            exercises[exerciseIndex] as Map,
          )..['role'] = 'accessory';
          exercises[exerciseIndex] = exercise;
        }
        day['exercises'] = exercises;
        days[dayIndex] = day;
      }
      programJson['days'] = days;

      final result = ProgramProposalValidator.validate(
        programJson,
        profile: profile,
      );

      expect(result.isValid, isFalse);
      expect(result.issues.join(' '), contains('main lift'));
    });
  });
}
