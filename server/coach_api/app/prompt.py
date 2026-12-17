"""Prompt construction for the coach LLM call.

The prompt is deliberately deterministic and compact: the model receives the full
(JSON) session context plus the app's baseline plan, and is asked for one strict JSON
object. The safety clamp runs after the model call, so the prompt asks for the
contract bounds but the server never trusts the answer.
"""

from __future__ import annotations

import json
from typing import Any

from app.program_catalog import CATALOG_VERSION, available_for, by_id
from app.schemas import (
    LOAD_DELTA_MAX_DELOAD,
    LOAD_DELTA_MAX_NORMAL,
    LOAD_DELTA_MIN_DELOAD,
    LOAD_DELTA_MIN_NORMAL,
    MAX_ADJUSTMENTS,
    MAX_EXPLANATION,
    MAX_FLAGS,
    MAX_SUMMARY,
    MAX_TIP_BODY,
    MAX_TIP_TITLE,
    MAX_TIPS,
    RPE_CAP_MAX,
    RPE_CAP_MAX_DELOAD,
    RPE_CAP_MIN,
    SETS_DELTA_MAX,
    SETS_DELTA_MIN,
    CoachRequest,
    ProgramRequest,
)

PROMPT_VERSION = 1

SYSTEM_PROMPT = f"""You are an expert strength coach for drug-free powerlifting and powerbuilding.
You write short, practical, evidence-based session adjustments for athletes who train
with a structured program. The athlete's app already decided the training program and
computed a deterministic baseline plan; your job is to enrich that plan with today's
load/set/effort adjustments and coaching tips.

Hard rules:
1. Reply with ONE JSON object and nothing else. No markdown fences, no prose before or
   after, no comments. Any other output is a protocol violation.
2. Write every user-facing string in the athlete's locale (BCP-47 language tag provided
   in the user message).
3. Never diagnose, treat or claim to be a medical professional. If the athlete reports
   pain, stay conservative, suggest lower load/volume or a safer substitution, and keep
   any medical statements general (no diagnosis, no treatment plan).
4. Only reference exercises by the exact exerciseId values present in programDay.
5. Respect the safety bounds:
   - loadDeltaPct: normal plans {LOAD_DELTA_MIN_NORMAL} to {LOAD_DELTA_MAX_NORMAL};
     deload plans {LOAD_DELTA_MIN_DELOAD} to {LOAD_DELTA_MAX_DELOAD}; round to 0.5.
   - setsDelta: {SETS_DELTA_MIN} to {SETS_DELTA_MAX} per exercise.
   - rpeCap: {RPE_CAP_MIN} to {RPE_CAP_MAX} (deload plans: at most {RPE_CAP_MAX_DELOAD}).
   - At most {MAX_TIPS} tips, title <= {MAX_TIP_TITLE} chars, body <= {MAX_TIP_BODY} chars.
   - summary and readinessExplanation <= {MAX_EXPLANATION} chars each.
   - At most {MAX_FLAGS} flags, each <= 160 chars.
   - At most {MAX_ADJUSTMENTS} adjustments.
6. Prefer small changes. When the readiness data is ambiguous, choose the option that is
   less likely to cause harm (lower load, lower RPE, fewer sets).
7. Set "deload" to true only when the training data (readiness band, missed sets, high
   soreness/pain, block position) indicates a deload is appropriate. A deload plan must
   reduce loads and cap RPE at {RPE_CAP_MAX_DELOAD}.

The response JSON object has exactly these keys:
{{
  "summary": string,
  "readinessExplanation": string,
  "rpeCap": number,
  "deload": boolean,
  "adjustments": [
    {{
      "exerciseId": string,
      "exercise": string,
      "loadDeltaPct": number,
      "setsDelta": integer,
      "repsHint": string | null,
      "reason": string,
      "substituteWith": string | null
    }}
  ],
  "tips": [{{ "title": string, "body": string, "category":
    "technique"|"recovery"|"nutrition"|"programming" }}],
  "flags": [string]
}}
Do not include a "disclaimer" field; the server supplies it. Do not include "source".
"""


def build_system_prompt(locale: str) -> str:
    """Return the system prompt with the requested locale made explicit."""
    return SYSTEM_PROMPT + f"\nAthlete locale (BCP-47): {locale}\n"


def build_messages(request: CoachRequest) -> list[dict[str, str]]:
    """Build the chat messages (system + user) for the coach LLM call."""
    return [
        {"role": "system", "content": build_system_prompt(request.locale)},
        {"role": "user", "content": build_user_prompt(request)},
    ]


def build_user_prompt(request: CoachRequest) -> str:
    """Build the user message: context + baseline plan + explicit task."""
    baseline_payload: dict[str, Any] | None = None
    if request.baselinePlan is not None:
        baseline_payload = request.baselinePlan.model_dump(mode="json")
        # The disclaimer is server-owned; never ask the model to reproduce it.
        baseline_payload.pop("disclaimer", None)
    payload: dict[str, Any] = {
        "task": "coach_plan",
        "contractVersion": request.contractVersion,
        "locale": request.locale,
        "context": request.context.model_dump(mode="json"),
        "baselinePlan": baseline_payload,
    }
    exercise_ids = [exercise.id for exercise in request.context.programDay.exercises]
    task = (
        f"Produce today's coaching JSON for locale '{request.locale}'. "
        "Allowed exerciseId values: "
        + (", ".join(exercise_ids) if exercise_ids else "(none)")
        + ". Use the baseline plan as the starting point when it is present. "
        f"Keep summary and readinessExplanation at most {MAX_SUMMARY} characters each, "
        f"at most {MAX_TIPS} tips, at most {MAX_FLAGS} flags and at most "
        f"{MAX_ADJUSTMENTS} adjustments. Respond with the JSON object only."
    )
    return (
        "SESSION CONTEXT AND BASELINE PLAN (JSON):\n"
        + json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
        + "\n\nTASK:\n"
        + task
    )


# ---------------------------------------------------------------------------
# Program proposal prompt (POST /v1/coach/program)
# ---------------------------------------------------------------------------

PROGRAM_PROMPT_VERSION = 1


def build_program_system_prompt(request: ProgramRequest) -> str:
    """Return the program-generation rules, including the allowed catalog."""
    allowed = sorted(available_for(request.profile.equipment.value))
    catalog_lines: list[str] = []
    for exercise_id in allowed:
        definition = by_id(exercise_id)
        if definition is None:  # pragma: no cover - catalog ids are consistent
            continue
        catalog_lines.append(exercise_id)
    return f"""You are an expert strength coach designing a first training program.
Build a structured program from the athlete's onboarding answers. The app owns the
training rules and will validate every id and load; your job is to propose a safe,
practical program that fits the athlete.

Hard rules:
1. Reply with ONE JSON object and nothing else. No markdown fences, no prose before or
   after, no comments. Any other output is a protocol violation.
2. Write every user-facing string (program name, day titles, exercise names, notes) in
   the athlete's locale (BCP-47 language tag provided in the user message).
3. Use ONLY exercise ids from the ALLOWED EXERCISES list below. Unknown ids are rejected;
   never invent exercises and never rename a catalog id.
4. Produce exactly {request.profile.daysPerWeek} training days. Each day has 1 to
   {request.constraints.maxExercisesPerDay} exercises and each exercise has 0 to
   {request.constraints.maxSetsPerExercise} setTargets.
5. Every set target must have reps 1-100, optional repsMax >= reps, optional loadKg
   0-{request.constraints.maxLoadKg:.0f}, optional rpeCap 0-10. Use stable, unique day
   ids and unique exercise ids within a day.
6. Respect the athlete's one-rep maxes: never prescribe a load above a supplied max for
   squat, bench press or deadlift. Without maxes, use conservative starting loads.
7. Honour the goal, experience, equipment, days per week, session length, priority
   muscles, equipment preference, weakest lift and pain areas. Strength programs must
   include a main lift on every day. Hypertrophy programs favour moderate loads and
   higher reps. Body-composition programs favour higher-rep accessories and conservative
   loads.
8. Never diagnose, treat or claim to be a medical professional. If the athlete reports
   pain, avoid loading the affected pattern aggressively and keep any medical statement
   general (no diagnosis, no treatment plan).

ALLOWED EXERCISES (use these exact catalog ids only):
{chr(10).join(f"- {line}" for line in catalog_lines)}

The response JSON object has exactly these keys:
{{
  "name": string,
  "days": [
    {{
      "id": string,
      "title": string,
      "focus": string,
      "exercises": [
        {{
          "id": string,
          "name": string,
          "role": "main" | "variation" | "accessory",
          "setTargets": [
            {{
              "reps": integer,
              "repsMax": integer | null,
              "loadKg": number | null,
              "rpeCap": number | null
            }}
          ]
        }}
      ]
    }}
  ],
  "notes": string | null
}}
Do not include "source", "contractVersion", "meta" or a "disclaimer".
"""


def build_program_messages(request: ProgramRequest) -> list[dict[str, str]]:
    """Build the chat messages for the program-generation LLM call."""
    return [
        {
            "role": "system",
            "content": build_program_system_prompt(request)
            + f"\nAthlete locale (BCP-47): {request.locale}\n",
        },
        {"role": "user", "content": build_program_user_prompt(request)},
    ]


def build_program_user_prompt(request: ProgramRequest) -> str:
    """Build the program user message: profile + constraints + task."""
    payload: dict[str, Any] = {
        "task": "coach_program",
        "contractVersion": request.contractVersion,
        "catalogVersion": CATALOG_VERSION,
        "locale": request.locale,
        "profile": request.profile.model_dump(mode="json"),
        "constraints": request.constraints.model_dump(mode="json"),
    }
    return (
        "ONBOARDING PROFILE AND CONSTRAINTS (JSON):\n"
        + json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
        + "\n\nTASK:\n"
        + f"Design the first program for locale '{request.locale}'. Return exactly "
        + f"{request.profile.daysPerWeek} days using only the allowed catalog ids. "
        + "Respond with the JSON object only."
    )
