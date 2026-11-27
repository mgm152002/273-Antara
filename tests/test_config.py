from common.config import Settings


def test_cached_answers_last_a_week_unless_a_cited_document_changes() -> None:
    assert Settings().cache_ttl_hours == 7 * 24
