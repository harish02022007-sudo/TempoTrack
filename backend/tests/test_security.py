import uuid

from app.core.security import (
    create_access_token,
    create_csrf_token,
    decode_access_token,
    generate_otp,
    hash_otp,
    hash_password,
    verify_csrf_token,
    verify_otp_hash,
    verify_password,
)


def test_argon2_password_hash_and_verify():
    hashed = hash_password("StrongTempo#2026")
    assert hashed.startswith("$argon2")
    assert verify_password("StrongTempo#2026", hashed) is True
    assert verify_password("WrongPassword", hashed) is False


def test_otp_hmac_bound_to_user_and_purpose():
    u1 = uuid.uuid4()
    u2 = uuid.uuid4()
    otp = generate_otp()
    assert len(otp) == 6 and otp.isdigit()

    h = hash_otp(u1, "verify_email", otp)
    assert verify_otp_hash(u1, "verify_email", otp, h) is True
    assert verify_otp_hash(u2, "verify_email", otp, h) is False
    assert verify_otp_hash(u1, "reset_password", otp, h) is False


def test_jwt_access_token_contains_role_and_token_version():
    uid = uuid.uuid4()
    tok = create_access_token(uid, "driver", token_version=3)
    payload = decode_access_token(tok)
    assert payload["sub"] == str(uid)
    assert payload["role"] == "driver"
    assert payload["tv"] == 3
    assert payload["type"] == "access"


def test_csrf_token_is_session_bound():
    fam1 = uuid.uuid4()
    fam2 = uuid.uuid4()
    csrf = create_csrf_token(fam1)
    assert verify_csrf_token(fam1, csrf, csrf) is True
    assert verify_csrf_token(fam2, csrf, csrf) is False
    assert verify_csrf_token(fam1, csrf, "tampered.token") is False
