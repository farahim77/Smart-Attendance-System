"""Create the first administrator account.

    .venv\\Scripts\\python.exe -m app.scripts.create_admin --email admin@college.edu --name "Your Name"

The password is typed interactively (not shown, never stored in a file).
For automation, `--password-stdin` reads it from standard input instead.
"""

import argparse
import getpass
import sys

from sqlalchemy import select

from app.core.security import hash_password, password_problem
from app.database.session import SessionLocal
from app.models import User, UserRole
from app.services import audit_service


def _read_password(from_stdin: bool) -> str:
    if from_stdin:
        return sys.stdin.readline().rstrip("\r\n")
    first = getpass.getpass("Password: ")
    second = getpass.getpass("Repeat password: ")
    if first != second:
        raise SystemExit("Passwords do not match.")
    return first


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Create an administrator account.")
    parser.add_argument("--email", required=True)
    parser.add_argument("--name", required=True)
    parser.add_argument("--password-stdin", action="store_true")
    args = parser.parse_args(argv)

    email = args.email.strip().lower()
    name = args.name.strip()
    if "@" not in email or not name:
        print("A valid email and name are required.", file=sys.stderr)
        return 2

    password = _read_password(args.password_stdin)
    problem = password_problem(password)
    if problem:
        print(f"Password rejected: {problem}", file=sys.stderr)
        return 2

    with SessionLocal() as db:
        if db.scalar(select(User).where(User.email == email)):
            print(f"A user with email {email} already exists.", file=sys.stderr)
            return 1
        user = User(
            email=email,
            full_name=name,
            password_hash=hash_password(password),
            role=UserRole.admin,
            must_change_password=False,
        )
        db.add(user)
        db.flush()
        audit_service.record(
            db, action="user.create", entity_type="user", entity_id=user.id,
            new_values={"email": email, "role": "admin", "via": "create_admin script"},
        )
        db.commit()
        print(f"Administrator {email} created.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
