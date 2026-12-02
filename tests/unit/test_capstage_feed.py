"""CapStage feed: offers become leads with a country from the flag and a thin, honest description."""

from __future__ import annotations

import asyncio

from summer_hunter.collectors.capstage import CapStageCollector, describe, flag_to_iso
from summer_hunter.collectors.base import CollectContext


class _Http:
    def __init__(self, data):  # noqa: ANN001
        self.data = data

    async def get_json(self, url, **_):  # noqa: ANN001
        return self.data


class _Rules:
    def worth_collecting(self, title: str) -> bool:
        return "intern" in title.lower() or "stage" in title.lower()


def test_flag_to_iso():
    assert flag_to_iso("🇸🇬") == "SG" and flag_to_iso("🇨🇭") == "CH" and flag_to_iso("") is None


def test_feed_items_become_raw_opportunities():
    feed = [{"id": "sr-bosch-1", "titre": "Robotics Intern", "entreprise": "Bosch Group", "ville": "Singapore",
             "pays": "Singapour", "drapeau": "🇸🇬", "domaine": "Ingénierie", "duree": "6 mois", "visaFacilite": True,
             "url": "https://jobs.smartrecruiters.com/BoschGroup/1"},
            {"id": "x", "titre": "Senior Engineer", "entreprise": "Acme", "url": "https://acme.example/1"},
            {"id": "y", "titre": "Intern", "entreprise": "Acme", "url": "http://insecure.example/1"}]
    ctx = CollectContext(http=_Http(feed), title_rules=_Rules())
    res = asyncio.run(CapStageCollector().collect(ctx))
    assert [r.source_id for r in res.records] == ["sr-bosch-1"]
    r = res.records[0]
    assert r.country_hint == "SG" and r.source == "capstage" and "visa sponsorship" in r.description_text
    assert "summary only" in describe(feed[0])
