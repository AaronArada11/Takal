from __future__ import annotations

import ipaddress
import socket
from dataclasses import dataclass
from typing import Annotated
from urllib.parse import urlparse

import jwt
from fastapi import Depends, Header
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.errors import AppError
from app.db.models import User, UserProfile
from app.db.session import get_db

BLOCKED_HOSTNAMES = {
    "localhost",
    "localhost.localdomain",
    "metadata.google.internal",
    "metadata",
    "instance-data",
}

BLOCKED_NETWORKS = [
    ipaddress.ip_network("0.0.0.0/8"),
    ipaddress.ip_network("10.0.0.0/8"),
    ipaddress.ip_network("100.64.0.0/10"),
    ipaddress.ip_network("127.0.0.0/8"),
    ipaddress.ip_network("169.254.0.0/16"),
    ipaddress.ip_network("172.16.0.0/12"),
    ipaddress.ip_network("192.168.0.0/16"),
    ipaddress.ip_network("224.0.0.0/4"),
    ipaddress.ip_network("240.0.0.0/4"),
    ipaddress.ip_network("::1/128"),
    ipaddress.ip_network("fc00::/7"),
    ipaddress.ip_network("fe80::/10"),
    ipaddress.ip_network("ff00::/8"),
]


@dataclass(frozen=True)
class AuthenticatedUser:
    user_id: str
    email: str


def _is_blocked_ip(ip_str: str) -> bool:
    try:
        ip_obj = ipaddress.ip_address(ip_str)
    except ValueError:
        return True
    if ip_obj.is_private or ip_obj.is_loopback or ip_obj.is_link_local or ip_obj.is_multicast:
        return True
    if ip_obj.is_reserved or ip_obj.is_unspecified:
        return True
    return any(ip_obj in net for net in BLOCKED_NETWORKS)


def validate_external_url(url: str, resolve_dns: bool = True) -> str:
    """Validate an untrusted external URL against SSRF attacks."""
    cleaned = url.strip()
    parsed = urlparse(cleaned)

    if parsed.scheme not in ("http", "https"):
        raise AppError(
            "ssrf_blocked_scheme",
            "Only http and https URLs are permitted.",
            status_code=400,
            details={"scheme": parsed.scheme},
        )

    if not parsed.hostname:
        raise AppError(
            "invalid_url",
            "URL must include a valid hostname.",
            status_code=400,
        )

    if parsed.username or parsed.password:
        raise AppError(
            "ssrf_blocked_credentials",
            "URLs with embedded credentials are not permitted.",
            status_code=400,
        )

    hostname = parsed.hostname.lower().rstrip(".")
    if hostname in BLOCKED_HOSTNAMES or hostname.endswith(".local") or hostname.endswith(".internal"):
        raise AppError(
            "ssrf_blocked_host",
            "Access to local or internal hostnames is blocked.",
            status_code=400,
            details={"hostname": hostname},
        )

    # Check if hostname is an IP literal directly
    try:
        ip_obj = ipaddress.ip_address(hostname)
    except ValueError:
        ip_obj = None

    if ip_obj is not None:
        if _is_blocked_ip(str(ip_obj)):
            raise AppError(
                "ssrf_blocked_ip",
                "Access to private, loopback, or link-local IP addresses is blocked.",
                status_code=400,
                details={"ip": str(ip_obj)},
            )
    elif resolve_dns:
        try:
            infos = socket.getaddrinfo(hostname, parsed.port or (443 if parsed.scheme == "https" else 80))
        except socket.gaierror as exc:
            raise AppError(
                "url_resolution_failed",
                f"Could not resolve hostname '{hostname}'.",
                status_code=400,
            ) from exc

        for info in infos:
            sockaddr = info[4]
            resolved_ip = sockaddr[0]
            if _is_blocked_ip(resolved_ip):
                raise AppError(
                    "ssrf_blocked_resolved_ip",
                    "Resolved IP address is private or restricted.",
                    status_code=400,
                    details={"hostname": hostname, "ip": resolved_ip},
                )

    return cleaned


def decode_supabase_jwt(token: str, settings: Settings) -> AuthenticatedUser:
    try:
        payload = jwt.decode(
            token,
            settings.supabase_jwt_secret,
            algorithms=["HS256"],
            audience=settings.supabase_jwt_audience,
            options={"verify_aud": bool(settings.supabase_jwt_audience)},
        )
    except jwt.PyJWTError as exc:
        raise AppError(
            "invalid_token",
            "Authentication token is invalid or expired.",
            status_code=401,
        ) from exc

    sub = payload.get("sub")
    if not sub:
        raise AppError(
            "invalid_token",
            "Authentication token missing subject.",
            status_code=401,
        )
    email = str(payload.get("email") or f"{sub}@takal.ph")
    return AuthenticatedUser(user_id=str(sub), email=email)


def ensure_user_exists(db: Session, auth_user: AuthenticatedUser) -> User:
    user = db.get(User, auth_user.user_id)
    if user is None:
        user = User(id=auth_user.user_id, email=auth_user.email)
        db.add(user)
        db.flush()
        profile = UserProfile(user_id=user.id)
        db.add(profile)
        db.commit()
        db.refresh(user)
    return user


def get_current_user(
    authorization: Annotated[str | None, Header()] = None,
    x_dev_user_id: Annotated[str | None, Header(alias="X-Dev-User-Id")] = None,
    x_dev_user_email: Annotated[str | None, Header(alias="X-Dev-User-Email")] = None,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> User:
    if authorization and authorization.lower().startswith("bearer "):
        token = authorization.split(" ", 1)[1].strip()
        auth_user = decode_supabase_jwt(token, settings)
        return ensure_user_exists(db, auth_user)

    if settings.dev_auth_bypass:
        uid = x_dev_user_id or settings.dev_default_user_id
        email = x_dev_user_email or (
            settings.dev_default_user_email if not x_dev_user_id else f"{uid}@takal.ph"
        )
        return ensure_user_exists(db, AuthenticatedUser(user_id=uid, email=email))

    raise AppError(
        "unauthorized",
        "Missing or invalid Authorization header.",
        status_code=401,
    )


def assert_owner(owner_user_id: str | None, current_user_id: str, resource: str = "resource") -> None:
    if owner_user_id != current_user_id:
        raise AppError(
            "forbidden",
            f"You do not have permission to access this {resource}.",
            status_code=403,
        )
