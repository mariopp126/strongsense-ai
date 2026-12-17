"""Server-side mirror of the shared program exercise catalog.

The Dart generator and this service both reference these stable ids. The fixture
``docs/contract/program-catalog.json`` is the source of truth; a test compares the
two so the server can never accept an id the app cannot generate or train.
"""

from __future__ import annotations

from dataclasses import dataclass

CATALOG_VERSION = 1

FULL_GYM = "full_gym"
HOME_BASICS = "home_basics"
BARBELL_ONLY = "barbell_only"


@dataclass(frozen=True)
class CatalogExercise:
    """One canonical exercise: equipment modes and whether it is bodyweight."""

    id: str
    equipment: frozenset[str]
    is_bodyweight: bool = False


def _entry(
    exercise_id: str,
    equipment: tuple[str, ...],
    *,
    bodyweight: bool = False,
) -> tuple[str, CatalogExercise]:
    return exercise_id, CatalogExercise(
        id=exercise_id,
        equipment=frozenset(equipment),
        is_bodyweight=bodyweight,
    )


_EXERCISES: dict[str, CatalogExercise] = dict(
    [
        _entry("ex-squat", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-bench", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-deadlift", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-ohp", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-front-squat", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-rdl", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-close-grip-bench", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-barbell-row", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-good-morning", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-barbell-curl", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-pause-squat", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-spoto", (FULL_GYM, BARBELL_ONLY)),
        _entry("ex-db-bench-press", (FULL_GYM, HOME_BASICS)),
        _entry("ex-incline-db-press", (FULL_GYM, HOME_BASICS)),
        _entry("ex-db-shoulder-press", (FULL_GYM, HOME_BASICS)),
        _entry("ex-db-lateral-raise", (FULL_GYM, HOME_BASICS)),
        _entry("ex-db-row", (FULL_GYM, HOME_BASICS)),
        _entry("ex-db-curl", (FULL_GYM, HOME_BASICS)),
        _entry("ex-db-rdl", (FULL_GYM, HOME_BASICS)),
        _entry("ex-goblet-squat", (FULL_GYM, HOME_BASICS)),
        _entry("ex-bulgarian-split-squat", (FULL_GYM, HOME_BASICS)),
        _entry("ex-farmers-carry", (FULL_GYM, HOME_BASICS)),
        _entry("ex-push-up", (FULL_GYM, HOME_BASICS), bodyweight=True),
        _entry("ex-inverted-row", (FULL_GYM, HOME_BASICS), bodyweight=True),
        _entry("ex-pull-up", (FULL_GYM, HOME_BASICS), bodyweight=True),
        _entry("ex-glute-bridge", (FULL_GYM, HOME_BASICS), bodyweight=True),
        _entry("ex-plank", (FULL_GYM, HOME_BASICS), bodyweight=True),
        _entry("ex-hanging-leg-raise", (FULL_GYM, HOME_BASICS), bodyweight=True),
        _entry("ex-back-extension", (FULL_GYM, HOME_BASICS), bodyweight=True),
        _entry("ex-leg-press", (FULL_GYM,)),
        _entry("ex-leg-extension", (FULL_GYM,)),
        _entry("ex-hamstring-curl", (FULL_GYM,)),
        _entry("ex-calf-raise", (FULL_GYM,)),
        _entry("ex-lat-pulldown", (FULL_GYM,)),
        _entry("ex-chest-supported-row", (FULL_GYM,)),
        _entry("ex-cable-lateral-raise", (FULL_GYM,)),
        _entry("ex-triceps-pushdown", (FULL_GYM,)),
        _entry("ex-face-pull", (FULL_GYM,)),
        _entry("ex-ab-wheel", (FULL_GYM,), bodyweight=True),
    ]
)

EXERCISES: dict[str, CatalogExercise] = _EXERCISES

#: Catalog ids whose load is capped by the matching profile one-rep max.
MAIN_LIFT_MAX_KEYS: dict[str, str] = {
    "ex-squat": "squatKg",
    "ex-bench": "benchKg",
    "ex-deadlift": "deadliftKg",
}


def by_id(exercise_id: str) -> CatalogExercise | None:
    """Return the catalog entry or None for an unknown id (never guess)."""
    return EXERCISES.get(exercise_id)


def available_for(equipment: str) -> frozenset[str]:
    """Return the ids an equipment mode can train."""
    return frozenset(
        exercise_id
        for exercise_id, exercise in EXERCISES.items()
        if equipment in exercise.equipment
    )


def is_known(exercise_id: str) -> bool:
    return exercise_id in EXERCISES


__all__ = [
    "CATALOG_VERSION",
    "EXERCISES",
    "MAIN_LIFT_MAX_KEYS",
    "CatalogExercise",
    "available_for",
    "by_id",
    "is_known",
]
