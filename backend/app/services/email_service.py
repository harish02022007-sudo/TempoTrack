import html as html_lib
import logging
import smtplib
from email.message import EmailMessage

import httpx

from app.core.config import get_settings

logger = logging.getLogger("tempotrack.email")


class EmailDeliveryError(RuntimeError):
    pass


def send_otp_email(*, to_email: str, full_name: str, otp: str, purpose: str) -> None:
    """Sends a 6-digit OTP email via SMTP. Never logs the OTP or SMTP password."""
    settings = get_settings()
    subject = (
        "TempoTrack — Verify Your Email"
        if purpose == "verify_email"
        else "TempoTrack — Password Reset Code"
    )
    heading = "Verify your email address" if purpose == "verify_email" else "Reset your password"
    safe_name = full_name.strip() or "User"
    escaped_name = html_lib.escape(safe_name, quote=True)
    escaped_heading = html_lib.escape(heading, quote=True)

    plain = (
        f"Hello {safe_name},\n\n"
        f"Your TempoTrack verification code is: {otp}\n"
        f"This code expires in {settings.otp_expire_minutes} minutes.\n"
        "If you did not request this, you can safely ignore this email.\n"
    )
    html = f"""
    <div style="font-family:Segoe UI,Arial,sans-serif;max-width:480px;margin:auto;padding:24px;border:1px solid #e2e8f0;border-radius:12px;">
      <h2 style="margin:0 0 8px;color:#0b1220;">TempoTrack</h2>
      <p style="color:#475569;margin:0 0 16px;">{escaped_heading}</p>
      <p>Hello <strong>{escaped_name}</strong>,</p>
      <div style="font-size:32px;letter-spacing:8px;font-weight:800;color:#2563eb;padding:16px;background:#f1f5f9;border-radius:10px;text-align:center;margin:20px 0;">
        {otp}
      </div>
      <p style="color:#64748b;font-size:13px;">This code expires in {settings.otp_expire_minutes} minutes. Never share this code with anyone.</p>
    </div>
    """

    # Prefer Brevo HTTPS API (port 443) when configured — Render Free blocks SMTP ports 25/465/587.
    if settings.brevo_api_key.strip():
        try:
            resp = httpx.post(
                "https://api.brevo.com/v3/smtp/email",
                headers={
                    "api-key": settings.brevo_api_key.strip(),
                    "content-type": "application/json",
                    "accept": "application/json",
                },
                json={
                    "sender": {
                        "name": settings.smtp_sender_name,
                        "email": settings.smtp_sender_email,
                    },
                    "to": [{"email": to_email, "name": safe_name}],
                    "subject": subject,
                    "htmlContent": html,
                    "textContent": plain,
                },
                timeout=settings.smtp_timeout_seconds,
            )
            if resp.status_code >= 300:
                logger.error(
                    "Brevo API send failed for purpose=%s status=%s body=%s",
                    purpose,
                    resp.status_code,
                    resp.text[:250],
                )
                raise EmailDeliveryError("Unable to send verification email right now.")
            return
        except EmailDeliveryError:
            raise
        except Exception as exc:
            logger.error("Brevo API send failed for purpose=%s (%s)", purpose, type(exc).__name__)
            raise EmailDeliveryError("Unable to send verification email right now.") from exc

    msg = EmailMessage()
    msg["Subject"] = subject
    msg["From"] = f"{settings.smtp_sender_name} <{settings.smtp_sender_email}>"
    msg["To"] = to_email
    msg.set_content(plain)
    msg.add_alternative(html, subtype="html")

    try:
        with smtplib.SMTP(
            settings.smtp_host,
            settings.smtp_port,
            timeout=settings.smtp_timeout_seconds,
        ) as smtp:
            if settings.smtp_use_tls:
                smtp.starttls()
            if settings.smtp_username and settings.smtp_password:
                smtp.login(settings.smtp_username, settings.smtp_password)
            smtp.send_message(msg)
    except Exception as exc:
        logger.error("SMTP send failed for purpose=%s (%s)", purpose, type(exc).__name__)
        raise EmailDeliveryError("Unable to send verification email right now.") from exc
