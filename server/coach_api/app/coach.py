"""Coach orchestration: request -> LLM -> validation -> safety clamp -> response.

The service enriches the app's deterministic baseline with an LLM plan, clamps it,
and falls back to the baseline when the provider is unavailable. It never invents
training rules. An optional PostgreSQL plan cache (enabled via `DATABASE_URL`) may
store coaching responses; the cache is disabled by default.
"""

from __future__ import annotations

import time
from typing import Any

from app.config import Settings
from app.llm import (
    LlmClient,
    LlmFailureCategory,
    LlmNotConfiguredError,
    LlmUnavailableError,
)
from app.safety import clamp_plan
from app.schemas import (
    CONTRACT_VERSION,
    DISCLAIMER,
    CoachPlan,
    CoachRequest,
    CoachResponse,
    Meta,
    PlanSource,
    ProgramMeta,
    ProgramRequest,
    ProgramResponse,
    ProgramSource,
    ProgramValidationError,
    clamp_and_validate_program,
)

LLM_NOT_CONFIGURED_MESSAGE = "The AI coach is not configured on this server."
LLM_UNAVAILABLE_MESSAGE = "The AI coach is temporarily unavailable."

#: Safe, user-facing messages per failure category. Provider details and keys are
#: never included; the full reason stays in the request log as ``llmError``.
LLM_FAILURE_MESSAGES: dict[LlmFailureCategory, str] = {
    LlmFailureCategory.AUTH: "The AI provider rejected the configured API key.",
    LlmFailureCategory.MODEL_NOT_FOUND: "The configured AI model was not found.",
    LlmFailureCategory.RATE_LIMITED: "The AI provider is rate limiting requests.",
    LlmFailureCategory.QUOTA_EXCEEDED: "The AI provider quota is exhausted.",
    LlmFailureCategory.TIMEOUT: "The AI provider timed out.",
    LlmFailureCategory.NETWORK: "The AI provider could not be reached.",
    LlmFailureCategory.TRUNCATED: "The AI provider returned a truncated response.",
    LlmFailureCategory.INVALID_RESPONSE: "The AI provider returned an invalid response.",
    LlmFailureCategory.INVALID_JSON: "The AI provider returned an invalid plan.",
}


class CoachError(Exception):
    """An error that maps directly onto the contract error table."""

    def __init__(self, status_code: int, code: str, message: str) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.code = code
        self.message = message


async def generate_plan(
    request: CoachRequest,
    settings: Settings,
    diagnostics: dict[str, Any] | None = None,
) -> CoachResponse:
    """Produce the coach response for one request.

    ``diagnostics`` is an optional out-dict the HTTP layer uses for structured
    logging (provider/model/token usage). It never contains request data or keys.
    """
    baseline = request.baselinePlan

    if request.forceRules:
        if baseline is None:
            raise CoachError(
                status_code=400,
                code="invalid_request",
                message="forceRules requires a baselinePlan in the request body.",
            )
        plan = _with_source(baseline, PlanSource.RULES)
        _set_diagnostics(diagnostics, provider="rules", model="rules", source=PlanSource.RULES)
        return CoachResponse(
            contractVersion=CONTRACT_VERSION,
            source=PlanSource.RULES,
            plan=plan,
            meta=Meta(
                provider="rules",
                model="rules",
                latencyMs=0,
                clamped=False,
                droppedAdjustments=0,
            ),
        )

    if not settings.llm_configured:
        raise CoachError(
            status_code=503,
            code="llm_not_configured",
            message=LLM_NOT_CONFIGURED_MESSAGE,
        )

    started = time.perf_counter()
    try:
        result = await LlmClient(settings).generate(request)
    except LlmNotConfiguredError as exc:  # defensive: settings said configured
        raise CoachError(
            status_code=503,
            code="llm_not_configured",
            message=LLM_NOT_CONFIGURED_MESSAGE,
        ) from exc
    except LlmUnavailableError as exc:
        provider = exc.last_provider or "unknown"
        model = exc.last_model or "unknown"
        latency_ms = int((time.perf_counter() - started) * 1000)
        _set_diagnostics(
            diagnostics,
            provider=provider,
            model=model,
            source=PlanSource.RULES_FALLBACK,
            llmError=_error_reason(exc),
            llmErrorCategory=exc.last_category.value,
        )
        if baseline is None:
            raise CoachError(
                status_code=503,
                code="llm_unavailable",
                message=_failure_message(exc),
            ) from exc
        plan = _with_source(baseline, PlanSource.RULES_FALLBACK)
        return CoachResponse(
            contractVersion=CONTRACT_VERSION,
            source=PlanSource.RULES_FALLBACK,
            plan=plan,
            meta=Meta(
                provider=provider,
                model=model,
                latencyMs=latency_ms,
                clamped=False,
                droppedAdjustments=0,
            ),
        )

    plan, report = clamp_plan(result.plan, request.context)
    plan = _with_source(plan, PlanSource.LLM)
    latency_ms = result.latency_ms
    if latency_ms <= 0:
        latency_ms = int((time.perf_counter() - started) * 1000)
    _set_diagnostics(
        diagnostics,
        provider=result.provider,
        model=result.model,
        promptTokens=result.usage.prompt_tokens,
        completionTokens=result.usage.completion_tokens,
        totalTokens=result.usage.total_tokens,
        source=PlanSource.LLM,
        clamped=report.clamped,
        droppedAdjustments=report.dropped_adjustments,
    )
    return CoachResponse(
        contractVersion=CONTRACT_VERSION,
        source=PlanSource.LLM,
        plan=plan,
        meta=Meta(
            provider=result.provider,
            model=result.model,
            latencyMs=latency_ms,
            clamped=report.clamped,
            droppedAdjustments=report.dropped_adjustments,
        ),
    )


async def generate_program(
    request: ProgramRequest,
    settings: Settings,
    diagnostics: dict[str, Any] | None = None,
) -> ProgramResponse:
    """Produce a validated program proposal for one Smart Start profile.

    There is deliberately no server-side deterministic fallback here: the app
    owns the deterministic generator and falls back silently on every failure.
    """
    if not settings.llm_configured:
        raise CoachError(
            status_code=503,
            code="llm_not_configured",
            message=LLM_NOT_CONFIGURED_MESSAGE,
        )

    started = time.perf_counter()
    try:
        result = await LlmClient(settings).generate_program(request)
    except LlmNotConfiguredError as exc:  # defensive: settings said configured
        raise CoachError(
            status_code=503,
            code="llm_not_configured",
            message=LLM_NOT_CONFIGURED_MESSAGE,
        ) from exc
    except LlmUnavailableError as exc:
        provider = exc.last_provider or "unknown"
        model = exc.last_model or "unknown"
        latency_ms = int((time.perf_counter() - started) * 1000)
        _set_diagnostics(
            diagnostics,
            provider=provider,
            model=model,
            source=ProgramSource.LLM,
            llmError=_error_reason(exc),
            llmErrorCategory=exc.last_category.value,
        )
        raise CoachError(
            status_code=503,
            code="llm_unavailable",
            message=_failure_message(exc),
        ) from exc

    try:
        program, clamped = clamp_and_validate_program(
            result.program, request.profile
        )
    except ProgramValidationError as exc:
        _set_diagnostics(
            diagnostics,
            provider=result.provider,
            model=result.model,
            source=ProgramSource.LLM,
            llmError=str(exc),
            llmErrorCategory="invalid_program",
        )
        raise CoachError(
            status_code=503,
            code="llm_unavailable",
            message="The AI coach returned an invalid program.",
        ) from exc

    latency_ms = result.latency_ms
    if latency_ms <= 0:
        latency_ms = int((time.perf_counter() - started) * 1000)
    _set_diagnostics(
        diagnostics,
        provider=result.provider,
        model=result.model,
        promptTokens=result.usage.prompt_tokens,
        completionTokens=result.usage.completion_tokens,
        totalTokens=result.usage.total_tokens,
        source=ProgramSource.LLM,
        clamped=clamped,
    )
    return ProgramResponse(
        contractVersion=CONTRACT_VERSION,
        source=ProgramSource.LLM,
        program=program,
        meta=ProgramMeta(
            provider=result.provider,
            model=result.model,
            latencyMs=latency_ms,
            clamped=clamped,
            droppedExercises=0,
        ),
    )


def _with_source(plan: CoachPlan, source: PlanSource) -> CoachPlan:
    """Return a copy of ``plan`` with the requested source and server disclaimer.

    ``disclaimer`` is always server-owned, even for baseline plans coming back from
    the client. ``model_copy`` is used so that unrelated payload fields survive.
    """
    return plan.model_copy(update={"source": source, "disclaimer": DISCLAIMER})


def _set_diagnostics(diagnostics: dict[str, Any] | None, **values: Any) -> None:
    if diagnostics is not None:
        diagnostics.update({key: value for key, value in values.items() if value is not None})


def _error_reason(error: LlmUnavailableError) -> str:
    """Return a short, single-line provider reason for the request log.

    The reason never contains request data or API keys: it is either a server-owned
    message or the provider's own error message, truncated by ``llm``.
    """
    if not error.errors:
        return "no provider attempt succeeded"
    reason = " ".join(str(error.errors[-1].reason).split())
    return reason[:240]


def _failure_message(error: LlmUnavailableError) -> str:
    """Return the safe 503 message for the last provider failure category."""
    return LLM_FAILURE_MESSAGES.get(error.last_category, LLM_UNAVAILABLE_MESSAGE)


__all__ = [
    "CoachError",
    "LLM_NOT_CONFIGURED_MESSAGE",
    "LLM_UNAVAILABLE_MESSAGE",
    "generate_plan",
    "generate_program",
]
