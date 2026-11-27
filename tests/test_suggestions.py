import html
import re
from pathlib import Path

import pytest

from agent.triage import classify_by_rules, needs_model
from common.models import Intent

PAGE = (Path(__file__).parents[1] / "api" / "static" / "index.html").read_text()
CHIPS = [html.unescape(q) for q in re.findall(r'class="sample"[^>]*data-q="([^"]+)"', PAGE)]
BROWSE = re.search(r'<dialog id="browse"[^>]*>(.*?)</dialog>', PAGE, re.S).group(1)
GROUPS = {
    html.unescape(label): [html.unescape(q) for q in re.findall(r'class="browse-q"[^>]*>([^<]+)</button>', body)]
    for label, body in re.findall(r'<section class="browse-group">\s*<h3>([^<]+)</h3>(.*?)</section>', BROWSE, re.S)
}
QUESTIONS = CHIPS + [q for label, qs in GROUPS.items() if label != "Requests & incidents" for q in qs]


@pytest.mark.parametrize("question", QUESTIONS)
def test_a_suggested_question_is_answered_without_filing_anything(question: str) -> None:
    assert classify_by_rules(question) == Intent.QUESTION
    assert not needs_model(question, Intent.QUESTION)


def test_the_request_suggestions_take_their_action_paths() -> None:
    requests = GROUPS["Requests & incidents"]
    assert [classify_by_rules(q) for q in requests] == [Intent.ACTION, Intent.ACTION, Intent.INCIDENT, Intent.INCIDENT]


def test_there_are_fifteen_suggestions_and_twenty_one_browse_questions() -> None:
    assert len(CHIPS) == 15
    assert sum(len(qs) for qs in GROUPS.values()) == 21


def test_browse_questions_open_in_a_panel_instead_of_a_dropdown() -> None:
    assert '<select id="helpdesk-samples"' not in PAGE
    assert 'id="browse-open"' in PAGE
    assert list(GROUPS) == ["IT support", "Security & compliance", "Engineering & operations", "Requests & incidents"]
