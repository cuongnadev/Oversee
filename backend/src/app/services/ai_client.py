import json
import re
from typing import Any

import httpx

from app.core.config import Settings


class AiProviderError(Exception):
    """Raised when the upstream OpenAI-compatible LLM provider fails or returns invalid data."""


class OpenAICompatibleClient:
    """Thin HTTP client for OpenAI-compatible chat completions (Ollama, Groq, Gemini, OpenRouter)."""

    def __init__(self, settings: Settings) -> None:
        self._base_url = settings.ai_base_url.rstrip("/")
        self._model = settings.ai_model
        self._api_key = (settings.ai_api_key or "").strip()
        self._timeout = settings.ai_timeout_seconds

    def _headers(self) -> dict[str, str]:
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json",
        }
        if self._api_key:
            headers["Authorization"] = f"Bearer {self._api_key}"
        return headers

    def is_reachable(self, timeout_seconds: float = 2.0) -> bool:
        """Lightweight connectivity probe against /models."""
        try:
            with httpx.Client(timeout=timeout_seconds) as client:
                response = client.get(f"{self._base_url}/models", headers=self._headers())
            return response.status_code < 500
        except httpx.HTTPError:
            return False

    def chat(
        self,
        messages: list[dict[str, str]],
        *,
        temperature: float = 0.2,
    ) -> tuple[str, str]:
        """Execute a chat completion request and return (reply_text, model_name)."""
        payload: dict[str, Any] = {
            "model": self._model,
            "messages": messages,
            "temperature": temperature,
            "stream": False,
        }
        try:
            with httpx.Client(timeout=self._timeout) as client:
                response = client.post(
                    f"{self._base_url}/chat/completions",
                    headers=self._headers(),
                    json=payload,
                )
            response.raise_for_status()
            data = response.json()
        except (httpx.HTTPError, ValueError) as exc:
            raise AiProviderError(f"LLM request failed: {exc}") from exc

        choices = data.get("choices")
        if not isinstance(choices, list) or not choices:
            raise AiProviderError("LLM returned no choices")

        message = choices[0].get("message") if isinstance(choices[0], dict) else None
        content = message.get("content") if isinstance(message, dict) else None
        if not isinstance(content, str) or not content.strip():
            raise AiProviderError("LLM returned empty content")

        model_used = str(data.get("model") or self._model)
        return content.strip(), model_used


_FENCED_JSON_RE = re.compile(r"```(?:json)?\s*([\s\S]*?)```", re.IGNORECASE)


def extract_json_object(raw: str) -> dict[str, Any]:
    """Parse a JSON object from raw LLM output, handling markdown code fences and surrounding prose."""
    text = raw.strip()
    candidates: list[str] = [text]

    for match in _FENCED_JSON_RE.finditer(text):
        candidates.insert(0, match.group(1).strip())

    start = text.find("{")
    end = text.rfind("}")
    if start != -1 and end > start:
        candidates.append(text[start : end + 1])

    for candidate in candidates:
        try:
            parsed = json.loads(candidate)
            if isinstance(parsed, dict):
                return parsed
        except ValueError:
            continue

    raise AiProviderError("LLM response did not contain a valid JSON object")
