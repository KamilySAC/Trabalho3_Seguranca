#!/usr/bin/env python3
"""Generate and verify HMAC-SHA256 tags for message integrity (Module 3).

The secret key is read from the LAB_HMAC_KEY environment variable, so it never
shows up in the command line or in the output.

Usage:
    hmac_demo.py generate <message>
    hmac_demo.py verify <message> <tag>

Exit status: 0 on success, 1 if verification fails, 2 on usage errors.
"""

import argparse
import hashlib
import hmac
import os
import sys

KEY_VARIABLE = "LAB_HMAC_KEY"


def generate_tag(key: bytes, message: bytes) -> str:
    """Return the hexadecimal HMAC-SHA256 tag of a message."""
    return hmac.new(key, message, hashlib.sha256).hexdigest()


def verify_tag(key: bytes, message: bytes, tag: str) -> bool:
    """Check a tag against a message using a constant-time comparison."""
    expected = generate_tag(key, message)
    return hmac.compare_digest(expected.encode(), tag.encode())


def parse_args() -> argparse.Namespace:
    """Parse the command line."""
    parser = argparse.ArgumentParser(description="HMAC-SHA256 integrity demo")
    commands = parser.add_subparsers(dest="command", required=True)

    generate = commands.add_parser(
        "generate", help="print the tag of a message")
    generate.add_argument("message")

    verify = commands.add_parser(
        "verify", help="check a message against a tag")
    verify.add_argument("message")
    verify.add_argument("tag")

    return parser.parse_args()


def main() -> int:
    """Run the requested operation and return the exit status."""
    args = parse_args()

    key = os.environ.get(KEY_VARIABLE, "").encode()
    if not key:
        print(
            f"error: set the {KEY_VARIABLE} environment variable", file=sys.stderr)
        return 2

    message = args.message.encode()

    if args.command == "generate":
        print(generate_tag(key, message))
        return 0

    if verify_tag(key, message, args.tag):
        print("OK: message is authentic and unchanged")
        return 0

    print("FAIL: message or tag does not match")
    return 1


if __name__ == "__main__":
    sys.exit(main())
