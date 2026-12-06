"""Running on the Linux server: secret store without the Keychain, Claude for letters under the caps."""

from __future__ import annotations

import os
import stat
from types import SimpleNamespace

import pytest

from summer_hunter.apply import workday
from summer_hunter.integrations.anthropic_client import LLMError, LLMResponse, strict_schema
from summer_hunter.web import letter


@pytest.fixture
def file_store(tmp_path, monkeypatch):  # noqa: ANN001, ANN201
    path = tmp_path / "secrets" / "workday.json"
    monkeypatch.setenv("SH_SECRET_BACKEND", "file")
    monkeypatch.setenv("SH_SECRETS_FILE", str(path))
    return path


def test_file_store_roundtrip_and_permissions(file_store) -> None:  # noqa: ANN001
    assert workday.keychain_get("a:x@y.z") is None
    workday.keychain_set("a:x@y.z", "Secret-123!")
    assert workday.keychain_get("a:x@y.z") == "Secret-123!"
    assert stat.S_IMODE(os.stat(file_store).st_mode) == 0o600
    assert stat.S_IMODE(os.stat(file_store.parent).st_mode) == 0o700
    workday.keychain_set("a:x@y.z", "Other-456?")
    assert workday.keychain_get("a:x@y.z") == "Other-456?"
    workday.keychain_delete("a:x@y.z")
    assert workday.keychain_get("a:x@y.z") is None


def test_file_store_never_runs_security(file_store, monkeypatch) -> None:  # noqa: ANN001
    monkeypatch.setattr(workday.subprocess, "run", lambda *a, **k: pytest.fail("no macOS security tool on the server"))
    workday.keychain_set(workday.DEFAULT_ACCOUNT, "Abc-12345!")
    assert workday.keychain_get(workday.DEFAULT_ACCOUNT) == "Abc-12345!"


def test_strict_schema_closes_every_object() -> None:
    schema = {"type": "object", "properties": {"properties": {"type": "string"},
                                               "items": {"type": "array", "items": {"type": "object", "properties": {"a": {"type": "string"}}}}}}
    out = strict_schema(schema)
    assert out["additionalProperties"] is False
    assert out["properties"]["items"]["items"]["additionalProperties"] is False
    assert "additionalProperties" not in out["properties"]["properties"]    # a field named "properties" is not a schema map
    assert "additionalProperties" not in schema                              # the input is not modified


def test_letters_on_claude_need_the_key() -> None:
    cfg = {"letters": {"provider": "anthropic"}}
    with pytest.raises(LLMError):
        letter.build_provider(cfg, SimpleNamespace(anthropic_api_key=None, database_url="sqlite://"))
    with pytest.raises(LLMError):
        letter.build_provider(cfg)


def test_letters_on_claude_are_budgeted_and_recorded(tmp_path, monkeypatch) -> None:  # noqa: ANN001
    from sqlalchemy import select

    from summer_hunter.database.models import LLMUsage
    from summer_hunter.integrations import anthropic_client

    class Fake(anthropic_client.LLMProvider):
        name, model = "anthropic", "claude-opus-5-5"

        def __init__(self, *a, **k) -> None:  # noqa: ANN002, ANN003
            pass

        def complete_json(self, system, user, schema, max_tokens):  # noqa: ANN001, ANN201
            return LLMResponse(data={"ok": True}, input_tokens=1000, output_tokens=500, model=self.model)

    monkeypatch.setattr(anthropic_client, "AnthropicProvider", Fake)
    url = f"sqlite:///{tmp_path / 'b.db'}"
    cfg = {"letters": {"provider": "anthropic"}, "daily_budget_usd": 0.5, "monthly_budget_usd": 25,
           "pricing": {"claude-opus-5-5": {"input": 4.0, "output": 20.0}}}
    p = letter.build_provider(cfg, SimpleNamespace(anthropic_api_key="k", database_url=url), "cover_letter")
    assert p.complete_json("s", "u", {"type": "object"}, 100).data == {"ok": True}
    with letter._sessions_for(url)() as s:
        rows = s.execute(select(LLMUsage)).scalars().all()
    assert [(r.purpose, round(r.cost_usd, 4)) for r in rows] == [("cover_letter", 0.014)]
    cfg["daily_budget_usd"] = 0.01
    with pytest.raises(LLMError):
        p.complete_json("s", "u", {"type": "object"}, 100)
