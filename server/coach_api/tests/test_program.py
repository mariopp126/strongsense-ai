"""Program proposal endpoint: validation, clamping and failure behaviour."""

from __future__ import annotations

import json
from typing import Any

import httpx
import pytest
from app.program_catalog import CATALOG_VERSION, EXERCISES, available_for
from app.prompt import build_program_messages
from app.schemas import ProgramRequest, ProgramResponse
from fastapi.testclient import TestClient

from conftest import (
    error_response,
    load_contract_json,
    openai_response,
    program_proposal_from_example,
)

PROGRAM_URL = "/v1/coach/program"


def _post(client: TestClient, payload: dict[str, Any]) -> Any:
    return client.post(PROGRAM_URL, json=payload)


def _proposal(program_response_example: dict[str, Any]) -> dict[str, Any]:
    return program_proposal_from_example(program_response_example)


def test_program_examples_validate(
    program_request_example: dict[str, Any],
    program_response_example: dict[str, Any],
) -> None:
    request = ProgramRequest.model_validate(program_request_example)
    assert request.contractVersion == 1
    assert request.catalogVersion == CATALOG_VERSION
    assert request.profile.daysPerWeek == 4

    response = ProgramResponse.model_validate(program_response_example)
    assert response.contractVersion == 1
    assert response.source.value == "llm"
    assert len(response.program.days) == 4
    assert response.meta.model == "test-model"


def test_valid_proposal_is_returned(
    llm_client: TestClient,
    openai_route: Any,
    program_payload: dict[str, Any],
    program_response_example: dict[str, Any],
) -> None:
    openai_route.mock(
        return_value=openai_response(_proposal(program_response_example))
    )
    response = _post(llm_client, program_payload)

    assert response.status_code == 200, response.text
    body = response.json()
    assert body["contractVersion"] == 1
    assert body["source"] == "llm"
    assert len(body["program"]["days"]) == 4
    assert body["meta"]["model"] == "test-model"
    assert body["meta"]["clamped"] is False


def test_load_above_profile_max_is_clamped(
    llm_client: TestClient,
    openai_route: Any,
    program_payload: dict[str, Any],
    program_response_example: dict[str, Any],
) -> None:
    proposal = _proposal(program_response_example)
    proposal["days"][0]["exercises"][0]["setTargets"][0]["loadKg"] = 200.0
    openai_route.mock(return_value=openai_response(proposal))

    response = _post(llm_client, program_payload)

    assert response.status_code == 200, response.text
    body = response.json()
    assert body["meta"]["clamped"] is True
    squat = body["program"]["days"][0]["exercises"][0]
    assert squat["id"] == "ex-squat"
    assert squat["setTargets"][0]["loadKg"] == 140.0


def test_unknown_exercise_id_is_rejected(
    llm_client: TestClient,
    openai_route: Any,
    program_payload: dict[str, Any],
    program_response_example: dict[str, Any],
) -> None:
    proposal = _proposal(program_response_example)
    proposal["days"][0]["exercises"][0]["id"] = "ex-invented-lift"
    openai_route.mock(return_value=openai_response(proposal))

    response = _post(llm_client, program_payload)

    assert response.status_code == 503
    assert response.json()["detail"]["code"] == "llm_unavailable"


def test_equipment_mismatch_is_rejected(
    llm_client: TestClient,
    openai_route: Any,
    program_payload: dict[str, Any],
    program_response_example: dict[str, Any],
) -> None:
    payload = json.loads(json.dumps(program_payload))
    payload["profile"]["equipment"] = "home_basics"
    proposal = _proposal(program_response_example)
    openai_route.mock(return_value=openai_response(proposal))

    response = _post(llm_client, payload)

    assert response.status_code == 503


@pytest.mark.parametrize(
    "mutation",
    [
        lambda proposal: proposal["days"].append(proposal["days"][0].copy()),
        lambda proposal: proposal["days"][0]["exercises"].extend(
            [proposal["days"][0]["exercises"][0].copy() for _ in range(8)]
        ),
        lambda proposal: proposal["days"][0]["exercises"][0]["setTargets"][
            0
        ].update({"loadKg": 1500.0}),
        lambda proposal: proposal["days"][0]["exercises"][0]["setTargets"][
            0
        ].update({"reps": 0}),
        lambda proposal: proposal["days"][0]["exercises"][0]["setTargets"][
            0
        ].update({"reps": 10, "repsMax": 5}),
        lambda proposal: [
            exercise.update({"role": "accessory"})
            for day in proposal["days"]
            for exercise in day["exercises"]
        ],
    ],
)
def test_invalid_proposals_are_rejected(
    llm_client: TestClient,
    openai_route: Any,
    program_payload: dict[str, Any],
    program_response_example: dict[str, Any],
    mutation: Any,
) -> None:
    proposal = _proposal(program_response_example)
    mutation(proposal)
    openai_route.mock(return_value=openai_response(proposal))

    response = _post(llm_client, program_payload)

    assert response.status_code == 503, response.text
    assert response.json()["detail"]["code"] == "llm_unavailable"


def test_provider_failure_returns_503(
    llm_client: TestClient,
    openai_route: Any,
    program_payload: dict[str, Any],
) -> None:
    openai_route.mock(return_value=error_response(500))

    response = _post(llm_client, program_payload)

    assert response.status_code == 503
    assert response.json()["detail"]["code"] == "llm_unavailable"


def test_malformed_json_returns_503(
    llm_client: TestClient,
    openai_route: Any,
    program_payload: dict[str, Any],
) -> None:
    openai_route.mock(return_value=openai_response("not a program"))

    response = _post(llm_client, program_payload)

    assert response.status_code == 503
    assert response.json()["detail"]["code"] == "llm_unavailable"


def test_timeout_returns_503(
    llm_client: TestClient,
    openai_route: Any,
    program_payload: dict[str, Any],
) -> None:
    openai_route.mock(side_effect=httpx.ReadTimeout("timeout"))

    response = _post(llm_client, program_payload)

    assert response.status_code == 503


def test_unconfigured_coach_returns_503(
    client: TestClient,
    program_payload: dict[str, Any],
) -> None:
    response = _post(client, program_payload)
    assert response.status_code == 503
    assert response.json()["detail"]["code"] == "llm_not_configured"


def test_program_requires_the_configured_bearer_token(
    make_client: Any,
    program_payload: dict[str, Any],
) -> None:
    with make_client(coach_api_token="secret-token") as guarded:
        response = _post(guarded, program_payload)
        assert response.status_code == 401
        assert response.json()["detail"]["code"] == "unauthorized"


def test_unsupported_contract_version_returns_409(
    client: TestClient,
    program_payload: dict[str, Any],
) -> None:
    payload = json.loads(json.dumps(program_payload))
    payload["contractVersion"] = 2
    response = _post(client, payload)
    assert response.status_code == 409
    assert response.json()["detail"]["code"] == "contract_version_unsupported"


def test_unsupported_catalog_version_returns_409(
    client: TestClient,
    program_payload: dict[str, Any],
) -> None:
    payload = json.loads(json.dumps(program_payload))
    payload["catalogVersion"] = 99
    response = _post(client, payload)
    assert response.status_code == 409
    assert response.json()["detail"]["code"] == "catalog_version_unsupported"


@pytest.mark.parametrize(
    "mutation",
    [
        lambda payload: payload["profile"].update({"daysPerWeek": 8}),
        lambda payload: payload["profile"].update({"sessionMinutes": 50}),
        lambda payload: payload["profile"].update({"equipment": "cables"}),
        lambda payload: payload["profile"].update({"goal": "fat_loss"}),
        lambda payload: payload["profile"].update({"priorityMuscles": ["chest"] * 5}),
        lambda payload: payload.pop("profile"),
        lambda payload: payload.update({"extra": True}),
    ],
)
def test_invalid_requests_return_400(
    client: TestClient,
    program_payload: dict[str, Any],
    mutation: Any,
) -> None:
    payload = json.loads(json.dumps(program_payload))
    mutation(payload)
    response = _post(client, payload)
    assert response.status_code == 400, response.text
    assert response.json()["detail"]["code"] == "invalid_request"


def test_body_composition_requires_direction(
    client: TestClient,
    program_payload: dict[str, Any],
) -> None:
    payload = json.loads(json.dumps(program_payload))
    payload["profile"]["goal"] = "body_composition"
    payload["profile"]["bodyCompositionDirection"] = None
    response = _post(client, payload)
    assert response.status_code == 400


def test_program_prompt_contains_catalog_and_day_count(
    program_payload: dict[str, Any],
) -> None:
    request = ProgramRequest.model_validate(program_payload)
    messages = build_program_messages(request)
    system = messages[0]["content"]
    user = messages[1]["content"]

    assert "ALLOWED EXERCISES" in system
    assert "ex-squat" in system
    assert "ex-leg-press" in system
    assert "catalog id" in system.lower()
    assert '"daysPerWeek":4' in user
    assert "exactly 4 training days" in system.lower()
    assert "JSON object" in system


def test_catalog_fixture_matches_server_catalog() -> None:
    fixture = load_contract_json("program-catalog.json")
    assert fixture["version"] == CATALOG_VERSION
    fixture_ids = [exercise["id"] for exercise in fixture["exercises"]]
    assert fixture_ids == list(EXERCISES.keys())
    for exercise in fixture["exercises"]:
        server = EXERCISES[exercise["id"]]
        assert set(exercise["equipment"]) == set(server.equipment)
        assert exercise["isBodyweight"] == server.is_bodyweight
    assert available_for("home_basics") == frozenset(
        exercise_id
        for exercise_id, exercise in EXERCISES.items()
        if "home_basics" in exercise.equipment
    )
