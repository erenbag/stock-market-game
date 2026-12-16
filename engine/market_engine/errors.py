"""Errors shared between the command line and the modules it calls."""


class UsageError(Exception):
    """Bad arguments or environment (exit 2)."""
