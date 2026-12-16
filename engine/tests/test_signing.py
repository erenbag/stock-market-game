import base64

import pytest

from market_engine.errors import UsageError
from market_engine.signing import (
    IntegrityError,
    key_from_text,
    public_key_text,
    sign,
    verify,
)

# Throwaway TEST keys, never real ones.
TEST_PRIVATE = base64.b64encode(bytes(range(32))).decode()
OTHER_TEST_PRIVATE = base64.b64encode(bytes(range(1, 33))).decode()


def test_sign_and_verify_roundtrip():
    key = key_from_text(TEST_PRIVATE)
    sig = sign(b"hello", key)
    assert len(sig) == 64
    verify(b"hello", sig, public_key_text(key))


def test_signature_is_deterministic():
    key = key_from_text(TEST_PRIVATE)
    assert sign(b"hello", key) == sign(b"hello", key)


def test_public_key_text_is_base64_of_32_bytes():
    pub = public_key_text(key_from_text(TEST_PRIVATE))
    assert len(base64.b64decode(pub, validate=True)) == 32


def test_one_changed_byte_in_data_is_rejected():
    key = key_from_text(TEST_PRIVATE)
    sig = sign(b"hello", key)
    with pytest.raises(IntegrityError):
        verify(b"hellp", sig, public_key_text(key))


def test_one_changed_byte_in_signature_is_rejected():
    key = key_from_text(TEST_PRIVATE)
    sig = bytearray(sign(b"hello", key))
    sig[0] ^= 1
    with pytest.raises(IntegrityError):
        verify(b"hello", bytes(sig), public_key_text(key))


def test_wrong_public_key_is_rejected():
    sig = sign(b"hello", key_from_text(TEST_PRIVATE))
    other = public_key_text(key_from_text(OTHER_TEST_PRIVATE))
    with pytest.raises(IntegrityError):
        verify(b"hello", sig, other)


@pytest.mark.parametrize("bad", ["", "not-base64!", base64.b64encode(b"\x01" * 31).decode()])
def test_bad_private_key_text_is_a_usage_error_without_the_value(bad):
    with pytest.raises(UsageError) as exc:
        key_from_text(bad)
    assert not bad or bad not in str(exc.value)


@pytest.mark.parametrize("bad", ["", "x", base64.b64encode(b"\x01" * 31).decode()])
def test_bad_public_key_or_signature_is_an_integrity_error(bad):
    with pytest.raises(IntegrityError):
        verify(b"hello", b"\x00" * 64, bad)
    good_pub = public_key_text(key_from_text(TEST_PRIVATE))
    with pytest.raises(IntegrityError):
        verify(b"hello", b"short", good_pub)
