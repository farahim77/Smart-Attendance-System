import logging
import smtplib
import ssl
from email.message import EmailMessage

from app.core.config import get_settings

logger = logging.getLogger("app.email")


class EmailNotConfigured(Exception):
    pass


class EmailSendFailed(Exception):
    pass


def send_email(to: str, subject: str, body: str) -> None:
    settings = get_settings()
    if not settings.email_enabled:
        raise EmailNotConfigured()

    msg = EmailMessage()
    msg["From"] = settings.smtp_from
    msg["To"] = to
    msg["Subject"] = subject
    msg.set_content(body)

    try:
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=15) as smtp:
            if settings.smtp_starttls:
                smtp.starttls(context=ssl.create_default_context())
            if settings.smtp_username and settings.smtp_password:
                smtp.login(settings.smtp_username, settings.smtp_password.get_secret_value())
            smtp.send_message(msg)
    except (smtplib.SMTPException, OSError) as exc:
        logger.error("Sending email failed: %s", type(exc).__name__)
        raise EmailSendFailed() from exc
