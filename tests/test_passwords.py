from common.passwords import hash_password, verify_password


def test_a_hash_verifies_only_its_own_password() -> None:
    encoded = hash_password("correct horse", salt=b"0123456789abcdef", iterations=1000)
    assert encoded.startswith("pbkdf2_sha256$1000$")
    assert verify_password("correct horse", encoded)
    assert not verify_password("wrong horse", encoded)


def test_the_same_password_hashes_differently_with_a_new_salt() -> None:
    assert hash_password("secret", iterations=1000) != hash_password("secret", iterations=1000)


def test_malformed_hashes_never_verify() -> None:
    for encoded in ("", "plain-text", "md5$1$aa$bb", "pbkdf2_sha256$x$aa$bb", "pbkdf2_sha256$1000$zz$bb"):
        assert not verify_password("secret", encoded)
