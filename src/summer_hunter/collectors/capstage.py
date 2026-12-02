"""CapStage feed: a public, daily-updated list of internships abroad (github.com/atiamine17-cloud/capstage).

Its robot polls Greenhouse, Lever, Ashby and SmartRecruiters boards and publishes `offres.json`. We read that file
(raw.githubusercontent.com, no robots restriction) and keep each internship as a lead. Offers from boards we
already poll ourselves are deduplicated downstream; the feed mainly adds SmartRecruiters companies (Bosch, Canva,
Grab, Visa...), whose API we do not call because api.smartrecruiters.com disallows crawlers in robots.txt.
Descriptions are thin (title, place, field, duration, pay, badges): the offer page stays the reference.
"""

from __future__ import annotations

import logging
from typing import Any

from summer_hunter.collectors.base import Collector, CollectContext
from summer_hunter.models.opportunity import RawOpportunity
from summer_hunter.utils.http import HttpError, RobotsDisallowed

log = logging.getLogger(__name__)
FEED_URL = "https://raw.githubusercontent.com/atiamine17-cloud/capstage/main/offres.json"


def flag_to_iso(flag: str) -> str | None:
    """'🇸🇬' -> 'SG' (two regional indicator symbols)."""
    chars = [c for c in (flag or "") if 0x1F1E6 <= ord(c) <= 0x1F1FF]
    if len(chars) != 2:
        return None
    return "".join(chr(ord(c) - 0x1F1E6 + ord("A")) for c in chars)


def describe(o: dict[str, Any]) -> str:
    lines = [f"Internship at {o.get('entreprise')} in {o.get('ville') or '?'}, {o.get('pays') or '?'}."]
    for label, key in (("Field", "domaine"), ("Duration", "duree"), ("Pay", "remuneration")):
        if o.get(key):
            lines.append(f"{label}: {o[key]}")
    if o.get("visaFacilite"):
        lines.append("The listing mentions visa sponsorship or relocation support.")
    if o.get("conventionFr"):
        lines.append("A French internship agreement (convention de stage) is accepted.")
    if o.get("teletravailPartiel"):
        lines.append("Hybrid or partly remote.")
    lines.append("Source: CapStage feed (summary only; read the offer page).")
    return "\n".join(lines)


class CapStageCollector(Collector):
    def __init__(self, url: str = FEED_URL) -> None:
        self.url = url
        self.name = "capstage"

    async def collect(self, ctx: CollectContext):
        try:
            data = await ctx.http.get_json(self.url)
        except (HttpError, RobotsDisallowed, ValueError) as exc:
            return self.result(status="failed", errors=[f"feed: {exc}"])
        items = data if isinstance(data, list) else []
        records = []
        for o in items:
            if not isinstance(o, dict):
                continue
            title, company, url = str(o.get("titre") or "").strip(), str(o.get("entreprise") or "").strip(), \
                str(o.get("url") or "").strip()
            if not (title and company and url.startswith("https://")):
                continue
            if not ctx.title_rules.worth_collecting(title):
                continue
            place = ", ".join(x for x in (o.get("ville"), o.get("pays")) if x)
            records.append(RawOpportunity(
                source=self.name, source_id=str(o.get("id") or url)[:200], url=url, apply_url=url, title=title,
                company=company, location_text=place or None, country_hint=flag_to_iso(str(o.get("drapeau") or "")),
                description_text=describe(o), employment_type_hint="internship",
                remote_hint=True if o.get("teletravailPartiel") else None,
                extra={"capstage": {k: o.get(k) for k in ("domaine", "duree", "remuneration", "visaFacilite",
                                                          "conventionFr", "region")}},
            ))
        return self.result(records=records, scanned=len(items), status="ok" if items else "failed",
                           seen_ids=[r.source_id for r in records], listing_complete=bool(items))
