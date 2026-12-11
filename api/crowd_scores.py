"""Resolve crowd-sourced score submissions into a single accepted score."""

from __future__ import annotations

from collections import Counter
from dataclasses import dataclass
from typing import Literal

CrowdState = Literal["none", "pending", "accepted", "conflict"]


@dataclass(frozen=True)
class CrowdResolution:
    state: CrowdState
    away_score: int | None
    home_score: int | None
    submission_count: int
    agreement_count: int


def resolve_crowd_scores(away_home_pairs: list[tuple[int, int]]) -> CrowdResolution:
    """Pick a crowd score when reporters agree, or when only one reporter has weighed in.

    - One submission → accepted
    - Two or more identical submissions → accepted
    - Two or more different scores with no pair matching → conflict (no score applied)
  """
    n = len(away_home_pairs)
    if n == 0:
        return CrowdResolution("none", None, None, 0, 0)

    counts = Counter(away_home_pairs)
    away, home = away_home_pairs[0]
    agreement = counts[(away, home)]

    if n == 1:
        return CrowdResolution("accepted", away, home, 1, 1)

    if len(counts) == 1:
        return CrowdResolution("accepted", away, home, n, n)

    top_score, top_count = counts.most_common(1)[0]
    if top_count >= 2:
        a, h = top_score
        return CrowdResolution("accepted", a, h, n, top_count)

    return CrowdResolution("conflict", None, None, n, top_count)


def winners_from_scores(away_score: int, home_score: int) -> tuple[bool, bool]:
    if away_score > home_score:
        return True, False
    if home_score > away_score:
        return False, True
    return False, False